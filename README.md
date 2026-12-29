# scripyblox

Projeto Roblox modular desenvolvido de forma incremental com o **Antigravity** e sincronizado com o **Roblox Studio** (via MCP `Roblox_Studio`) e com o **GitHub** (`worldhello0192/scripyblox`).

## Estrutura Modular

```text
scripyblox/
├── GEMINI.md                     # Regra do workspace (modularização + commit/push automático)
├── docs/
│   ├── GDD.md                    # Design modular do jogo e fases incrementais (milestones)
│   └── CHANGELOG.md              # Histórico incremental das entregas
├── scripts/
│   └── sync_github.ps1           # Commit e push atômicos via GitHub CLI (gh)
└── src/
    ├── ReplicatedStorage/
    │   └── Shared/               # Módulos compartilhados (Configs, Types, Remotes, Utils)
    ├── ServerScriptService/
    │   └── Services/             # Lógica autoritativa do servidor (Data, Combat, Run, Cards)
    ├── ServerStorage/            # Templates, prefabs e módulos exclusivos do servidor
    ├── StarterGui/               # Interfaces (ScreenGui / módulos de UI)
    └── StarterPlayer/
        └── StarterPlayerScripts/
            └── Controllers/      # Controladores do cliente (UI, Camera, Audio, VFX, Input)
```

## Fluxo de Trabalho Incremental

1. Quebre o escopo do jogo em **módulos pequenos e independentes** registrados em `docs/GDD.md`.
2. Espelhe todos os scripts `.luau` em `src/` seguindo a hierarquia do Roblox Studio.
3. Aplique as alterações no Roblox Studio via MCP (`Roblox_Studio`).
4. Após cada alteração aplicada no Roblox Studio, execute automaticamente o commit e push:
   ```powershell
   Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass; & "C:\Users\AMD\.gemini\config\plugins\github\skills\github\scripts\gh.cmd" auth status | Out-Null; & "C:\Users\AMD\.gemini\antigravity\scratch\scripyblox\scripts\sync_github.ps1" -Message "feat(escopo): descrição da mudança"
   ```
