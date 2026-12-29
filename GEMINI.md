---
description: Regra de desenvolvimento modular incremental no Roblox Studio com commit e push automáticos para worldhello0192/scripyblox.
---

# Regras do Projeto `scripyblox`

Este projeto é desenvolvido de forma **modular e incremental** no **Roblox Studio** (via MCP `Roblox_Studio`) e versionado continuamente no GitHub em **`worldhello0192/scripyblox`**.

## 1. Desenvolvimento Modular e Incremental

- **Nunca tente implementar um prompt gigante de uma única vez.** Quebre o escopo em módulos pequenos, coesos e testáveis (ex.: `CardConfig`, `DeckService`, `CombatService`, `MapGenerator`, `HUDController`) e documente o plano/progresso em `docs/GDD.md`.
- **Arquitetura autoritativa no servidor:** toda lógica de estado, economia, combate, validação de RemoteEvents e persistência fica em `src/ServerScriptService/Services/`. O cliente (`src/StarterPlayer/StarterPlayerScripts/Controllers/`) cuida apenas de apresentação, input, UI, áudio e VFX.
- **Espelhamento 1:1 com o Roblox Studio:** todo script criado ou editado no Roblox Studio via MCP (`multi_edit` / `execute_luau`) DEVE existir espelhado como arquivo `.luau` na pasta correspondente em `src/`:
  - `ServerScriptService/...` → `src/ServerScriptService/...`
  - `ReplicatedStorage/...` → `src/ReplicatedStorage/...`
  - `ServerStorage/...` → `src/ServerStorage/...`
  - `StarterPlayer/StarterPlayerScripts/...` → `src/StarterPlayer/StarterPlayerScripts/...`
  - `StarterGui/...` → `src/StarterGui/...`
  - Convenção de extensões: `.server.luau` (`Script`), `.client.luau` (`LocalScript`), `.luau` (`ModuleScript`).

## 2. Commit e Push Automáticos no GitHub (OBRIGATÓRIO)

**Sempre** que você alterar, criar ou remover qualquer script, módulo, cena/estrutura documentada ou configuração no **Roblox Studio**, siga este fluxo **automaticamente** ao concluir a alteração (sem precisar esperar o usuário pedir commit):

1. Salve/atualize os arquivos `.luau` (e `docs/` se aplicável) correspondentes neste workspace `scripyblox/`.
2. Execute o script de sincronização automática (incluindo `gh.cmd` no comando para ativar o proxy autenticado do plugin GitHub no sandbox) com uma mensagem no padrão **Conventional Commits** (`feat`, `fix`, `refactor`, `perf`, `docs`, `chore`):
   ```powershell
   Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass; & "C:\Users\AMD\.gemini\config\plugins\github\skills\github\scripts\gh.cmd" auth status | Out-Null; & "C:\Users\AMD\.gemini\antigravity\scratch\scripyblox\scripts\sync_github.ps1" -Message "<tipo>(<escopo>): <resumo conciso>"
   ```
3. Informe na resposta ao usuário o link do commit gerado no GitHub (`https://github.com/worldhello0192/scripyblox/commit/...`) junto com um resumo breve do que foi alterado no Studio.

## 3. Boas Práticas Obrigatórias

- Use `--!strict` e tipagem explícita em APIs públicas de Luau (seguindo as skills `luau-best-practices` e `luau-performance`).
- Sempre confira `list_roblox_studios` e `get_studio_state` antes de mutar qualquer coisa no Roblox Studio (seguindo `roblox-studio-mcp`).
- Mantenha cada commit atômico e revertível (um módulo ou correção por commit).
