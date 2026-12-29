param(
    [Parameter(Mandatory = $true)]
    [string]$Message,

    [string]$Repo = "worldhello0192/scripyblox",

    [string]$Branch = "main",

    [string]$RootDir = ""
)

$ErrorActionPreference = "Stop"

if ([string]::IsNullOrWhiteSpace($RootDir)) {
    $RootDir = Split-Path -Parent $PSScriptRoot
}
$RootDir = (Resolve-Path $RootDir).Path

$Gh = "C:\Users\AMD\.gemini\config\plugins\github\skills\github\scripts\gh.cmd"
if (-not (Test-Path $Gh)) {
    throw "GitHub plugin CLI not found at: $Gh"
}

$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$TempDir = Join-Path ([System.IO.Path]::GetTempPath()) ("scripyblox_sync_" + [Guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Path $TempDir -Force | Out-Null

function Invoke-GhApiJson {
    param(
        [string]$Method,
        [string]$Endpoint,
        [object]$Body = $null
    )

    if ($null -ne $Body) {
        $jsonPath = Join-Path $TempDir ("req_" + [Guid]::NewGuid().ToString("N") + ".json")
        $jsonText = $Body | ConvertTo-Json -Depth 10 -Compress
        [System.IO.File]::WriteAllText($jsonPath, $jsonText, $Utf8NoBom)
        $raw = & $Gh api -X $Method $Endpoint --input $jsonPath
    }
    else {
        $raw = & $Gh api -X $Method $Endpoint
    }

    if ($LASTEXITCODE -ne 0) {
        throw "gh api $Method $Endpoint failed (exit code $LASTEXITCODE): $raw"
    }

    if ([string]::IsNullOrWhiteSpace(($raw -join ""))) {
        return $null
    }
    return ($raw -join "`n") | ConvertFrom-Json
}

function Get-GitBlobSha {
    param([byte[]]$Bytes)
    $header = [System.Text.Encoding]::ASCII.GetBytes("blob $($Bytes.Length)`0")
    $combined = New-Object byte[] ($header.Length + $Bytes.Length)
    [System.Buffer]::BlockCopy($header, 0, $combined, 0, $header.Length)
    [System.Buffer]::BlockCopy($Bytes, 0, $combined, $header.Length, $Bytes.Length)
    $sha1 = [System.Security.Cryptography.SHA1]::Create()
    try {
        $hash = $sha1.ComputeHash($combined)
        return ([System.BitConverter]::ToString($hash) -replace "-", "").ToLowerInvariant()
    }
    finally {
        $sha1.Dispose()
    }
}

$IgnoreDirNames = @(".git", "node_modules", ".vscode")
$IgnoreFileNames = @(".sync_state.json", ".DS_Store", "Thumbs.db", "desktop.ini")
$IgnoreExtensions = @(".tmp", ".log", ".lock")

function Should-IgnoreRelativePath {
    param([string]$RelPath)
    $parts = $RelPath -split "/"
    foreach ($p in $parts) {
        if ($IgnoreDirNames -contains $p) { return $true }
    }
    $fileName = $parts[-1]
    if ($IgnoreFileNames -contains $fileName) { return $true }
    foreach ($ext in $IgnoreExtensions) {
        if ($fileName.EndsWith($ext, [System.StringComparison]::OrdinalIgnoreCase)) { return $true }
    }
    return $false
}

try {
    # 1. Fetch current remote HEAD and recursive tree
    $refObj = Invoke-GhApiJson -Method "GET" -Endpoint "repos/$Repo/git/ref/heads/$Branch"
    $parentSha = $refObj.object.sha

    $commitObj = Invoke-GhApiJson -Method "GET" -Endpoint "repos/$Repo/git/commits/$parentSha"
    $baseTreeSha = $commitObj.tree.sha

    $remoteTreeObj = Invoke-GhApiJson -Method "GET" -Endpoint "repos/$Repo/git/trees/${baseTreeSha}?recursive=1"
    $remoteBlobs = @{}
    if ($null -ne $remoteTreeObj.tree) {
        foreach ($entry in $remoteTreeObj.tree) {
            if ($entry.type -eq "blob") {
                $remoteBlobs[$entry.path] = $entry.sha
            }
        }
    }

    # 2. Scan local files
    $localFiles = @{}
    $allFiles = Get-ChildItem -Path $RootDir -Recurse -File -Force
    foreach ($file in $allFiles) {
        $rel = $file.FullName.Substring($RootDir.Length).TrimStart("\", "/").Replace("\", "/")
        if (Should-IgnoreRelativePath -RelPath $rel) { continue }
        $bytes = [System.IO.File]::ReadAllBytes($file.FullName)
        $sha = Get-GitBlobSha -Bytes $bytes
        $localFiles[$rel] = @{
            FullName = $file.FullName
            Bytes    = $bytes
            Sha      = $sha
        }
    }

    # 3. Compute diff (added, modified, deleted)
    $treeEntries = New-Object System.Collections.ArrayList
    $addedCount = 0
    $modifiedCount = 0
    $deletedCount = 0

    foreach ($rel in ($localFiles.Keys | Sort-Object)) {
        $info = $localFiles[$rel]
        $remoteSha = $remoteBlobs[$rel]
        if ($remoteSha -eq $info.Sha) {
            continue
        }

        $b64 = [System.Convert]::ToBase64String($info.Bytes)
        $blobResp = Invoke-GhApiJson -Method "POST" -Endpoint "repos/$Repo/git/blobs" -Body @{
            content  = $b64
            encoding = "base64"
        }

        [void]$treeEntries.Add(@{
            path = $rel
            mode = "100644"
            type = "blob"
            sha  = $blobResp.sha
        })

        if ($null -eq $remoteSha) {
            $addedCount++
            Write-Output "  + $rel"
        }
        else {
            $modifiedCount++
            Write-Output "  ~ $rel"
        }
    }

    foreach ($rel in ($remoteBlobs.Keys | Sort-Object)) {
        if (-not $localFiles.ContainsKey($rel)) {
            [void]$treeEntries.Add(@{
                path = $rel
                mode = "100644"
                type = "blob"
                sha  = $null
            })
            $deletedCount++
            Write-Output "  - $rel"
        }
    }

    if ($treeEntries.Count -eq 0) {
        Write-Output "No changes to commit on $Repo ($Branch)."
        exit 0
    }

    # 4. Create new tree, commit, and update branch ref
    $newTreeResp = Invoke-GhApiJson -Method "POST" -Endpoint "repos/$Repo/git/trees" -Body @{
        base_tree = $baseTreeSha
        tree      = @($treeEntries)
    }

    $newCommitResp = Invoke-GhApiJson -Method "POST" -Endpoint "repos/$Repo/git/commits" -Body @{
        message = $Message
        tree    = $newTreeResp.sha
        parents = @($parentSha)
    }

    [void](Invoke-GhApiJson -Method "PATCH" -Endpoint "repos/$Repo/git/refs/heads/$Branch" -Body @{
        sha = $newCommitResp.sha
    })

    $shortSha = $newCommitResp.sha.Substring(0, 7)
    Write-Output ""
    Write-Output "Committed & pushed [$shortSha] to $Repo ($Branch): $Message"
    Write-Output "Summary: +$addedCount added, ~$modifiedCount modified, -$deletedCount deleted"
    Write-Output "URL: https://github.com/$Repo/commit/$($newCommitResp.sha)"
}
finally {
    if (Test-Path $TempDir) {
        Remove-Item -Path $TempDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}
