# DARK OMENS — GDD & Arquitetura Modular

## 1. Visão Geral
- **Título:** DARK OMENS
- **Gênero:** Roguelike de Cartas em Primeira Pessoa (Roblox)
- **Identidade:** Estética original de gravuras feitas à mão, madeira escura, papel envelhecido, velas e sombras profundas. O jogador está sentado diante de uma mesa física enfrentando entidades abstratas dos **Sete Pecados Capitais**.
- **Objetivo:** Percorrer 7 mapas ramificados (Preguiça, Gula, [Inveja/Avareza/Luxúria/Orgulho em ordem aleatória], Ira), construir e fortalecer o baralho e derrotar os 7 chefes em 4 níveis de dificuldade.

---

## 2. Arquitetura Técnica Modular

```text
ReplicatedStorage/
└── Shared/
    ├── Configs/
    │   ├── ThemeConfig.luau        # Paleta de cores (madeira, papel, pecados)
    │   ├── DifficultyConfig.luau   # 4 cartas de Tarô e modificadores reais
    │   ├── CardCatalog.luau        # (Etapa 2) Catálogo de cartas e espécies
    │   ├── SigilConfig.luau        # (Etapa 3) Regras de sigilos e compatibilidade
    │   ├── EventConfig.luau        # (Etapa 5) Eventos gerais e exclusivos
    │   └── BossConfig.luau         # (Etapa 6) Os 7 Pecados Capitais e 2 fases
    ├── Types/
    │   └── GameTypes.luau          # Tipos --!strict compartilhados
    ├── Remotes/
    │   └── RemoteRegistry.luau     # Criação/acesso centralizado de Remotes
    └── Utils/
        └── TableUtil.luau          # Helpers puros e determinísticos

ServerScriptService/
└── Services/
    ├── Bootstrap.server.luau       # Inicialização ordenada dos serviços
    ├── SaveService.luau            # DataStoreService (settings, stats, unlocks)
    ├── DifficultyService.luau      # Validação e estado da dificuldade da run
    ├── DeckService.luau            # (Etapa 2) Build inicial 10 pts + baralho
    ├── CombatService.luau          # (Etapa 3) Turnos, balança, recursos, IA
    ├── MapService.luau             # (Etapa 4) Geração procedural controlada
    ├── EventService.luau          # (Etapa 5) Fogueira, Loja, Sacrifício, Fusão
    └── BossService.luau            # (Etapa 6) Mecânicas dos 7 chefes e fases

StarterPlayer/StarterPlayerScripts/
└── Controllers/
    ├── ClientBootstrap.client.luau # Inicialização ordenada do cliente
    ├── MainController.luau         # Orquestração de telas/estados do cliente
    ├── CameraController.luau       # 1ª pessoa na mesa, parallax, shake sem drift
    ├── AudioController.luau        # SoundGroups (Geral, Música, SFX) + ambiente
    ├── VFXController.luau          # Velas dinâmicas, poeira, efeitos de cartas
    ├── MenuController.luau         # Menu Principal (Jogar, Config, Créditos)
    ├── SettingsController.luau     # UI e sincronização de configurações
    └── DifficultyController.luau   # Seleção das 4 cartas de Tarô animadas
```

---

## 3. Etapas Incrementais de Desenvolvimento

- [x] **Etapa 1 — Fundação** *(concluída e testada em Playtest)*
  - Inspeção do lugar (`InscrypBlox`, sem conflitos).
  - Ambiente 3D da sala escura, mesa de madeira, velas, partículas de poeira e `Lighting`.
  - `CameraController` em primeira pessoa com sensibilidade e tremor.
  - `SaveService` com `DataStoreService` validado no servidor.
  - Menu Principal (`Jogar`, `Configurações`, `Créditos`), `SettingsController` e `DifficultyController` (4 cartas de Tarô com animações exclusivas, incluindo `O Olho`).
- [x] **Etapa 2 — Cartas & Construção Inicial** *(concluída e testada em Playtest)*
  - Catálogo de cartas, espécies, hand-drawn card frame, distribuição dos 10 pontos (Ataque = 2, Vida = 1), seleção de ilustrações e baralho.
- [x] **Etapa 3 — Combate** *(concluída e testada em Playtest)*
  - Tabuleiro 4x2, balança central (±5), Sangue e Ossos, sacrifícios, 10 sigilos iniciais e IA tática.
- [x] **Etapa 4 — Mapas & Geração Procedural** *(concluída e testada em Playtest)*
  - Mapa físico na mesa, geração ramificada (8–11 nós) garantida até o chefe, navegação e transições físicas de mapa.
- [x] **Etapa 5 — Eventos** *(concluída e testada em Playtest)*
  - Fogueira (risco crescente 15%→90%), Vendedora de espólios, Sacrifício, Fusão, Troféu, Triturador, Perda de atributos, Sigilo negativo.
- [x] **Etapa 6 — Os 7 Mapas, 7 Chefes & Diálogos** *(concluída e testada em Playtest)*
  - Preguiça, Gula, Inveja, Avareza, Luxúria, Orgulho e Ira (silhuetas sombrias + 5 olhos flutuantes independentes + 2 fases + mecânicas exclusivas + diálogos cromáticos + 7 eventos exclusivos de mapa + diorama 3D da fogueira + morte queimada das cartas + câmera 1ª pessoa travada na mesa).
- [ ] **Etapa 7 — Polimento**
  - Refino de animações, VFX, áudio original e responsividade mobile/PC.
- [ ] **Etapa 8 — Testes & Balanceamento**
  - Testes automatizados (`TestService`), validação de runs completas em todas as 4 dificuldades e profiling.
