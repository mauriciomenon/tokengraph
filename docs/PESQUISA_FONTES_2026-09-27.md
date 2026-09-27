# Pesquisa de fontes de uso — inventario do disco (2026-09-27)

Fonte da verdade desta tabela: verificacao direta no disco desta maquina (nomes, tipos e, onde marcado, conteudo conferido). A pesquisa web exaustiva de documentacao das ferramentas ficou PENDENTE: o agente responsavel caiu por limite de 5 h (reset 2026-09-28 01:36). Completar a coluna "documento" na proxima janela e promover achados a loaders.

## Ferramentas do catalogo com dado confirmado no disco

| Ferramenta | Caminho | Arquivo de uso | Situacao no TokenGraph |
|---|---|---|---|
| MiMoCode / Xiaomi MiMo AI | ~/.local/share/mimocode | mimocode.db (part/step-finish) | Loader dedicado (0.71) |
| Devin | ~/.local/share/devin/cli | sessions.db | Loader dedicado |
| Qwen CLI | ~/.qwen | usage/token-usage-*.jsonl, usage_record.jsonl, projects/*/chats | Loader dedicado (record na 0.72) |
| Grok | ~/.grok/sessions | updates.jsonl, session_search.sqlite | Loader dedicado |
| OpenCode | ~/.local/share/opencode | opencode*.db, storage/message | Loader dedicado |
| Zcode | ~/.zcode | db.sqlite, model_usage, transcripts | Loader dedicado |
| Hermes | ~/.hermes | state.db | Loader dedicado |
| Cursor | App Support/Cursor | state.vscdb (uso via API remota) | Loader remoto |
| Claude/Codex/Pi/OMP/AGY | ~/.claude, ~/.codex, ~/.pi, ~/.omp, ~/.agy | jsonl de sessao | Loaders dedicados |
| dsh | ~/.dsh/dsh-usage | usage-ledger.json (JSON objeto, days vazio) | Deteccao OK; ledger sem uso ainda — ATENCAO: quando populado, e JSON multi-linha (nao JSONL): pode exigir loader dedicado |

## Achados no disco FORA do catalogo (candidatos a futuras rodadas)

| Pasta | Arquivo de uso encontrado | Observacao |
|---|---|---|
| ~/.bitowingman | data/bito-wingman.db | Bito Wingman; copia de outra maquina (ha .backup.* tambem) |
| ~/.codmate | sessionIndex-v4.db | CodMate (ha CodMate.app no App Support) |
| ~/.opencodex | spend-ledger-owner.sqlite | Ledger de gasto; nome sugere consumo por request |
| ~/.ccassist | .search-index/usage.db | usage.db dedicado |
| ~/.grok | worktrees.db + sessions/session_search.sqlite | session_search ja e do Grok; worktrees e outro contexto |
| ~/.dsh-tui | effect-ledger.jsonl | Variante TUI do dsh |
| ~/.kimi + ~/.kimi-code + ~/.kimi-cu + ~/.kimi-work | user-history/*.jsonl (no .kimi) | Variantes do Kimi; conferir se as outras gravam historico |
| ~/.minimax, ~/.minimax-agent, ~/.minimax-code | (probe raso sem db) | Conferir conteudo |
| ~/.qoder, ~/.qoder-cli, ~/.qoder-cn, ~/.qodersec, ~/.lingma | (probe raso sem db) | Familia Qoder/Lingma |
| ~/.gemini/antigravity | conversation_summaries.db | Antigravity; conferir se ha tokens |
| ~/.copilot | data.db | Copilot CLI |
| ~/.codewhale | telemetry/buffer.jsonl | Telemetry com usage? |
| ~/.forge, ~/.nao, ~/.omo, ~/.ona, ~/.jules, ~/.junie, ~/.roo, ~/.rovodev, ~/.kilocode, ~/.codeant, ~/.codeartsdoer, ~/.codeblend, ~/.codebuddy, ~/.codellm, ~/.codemaker, ~/.codestudio, ~/.commandcode, ~/.iflow, ~/.jazz, ~/.aider-desk, ~/.impeccable, ~/.inferencesh, ~/.dotagents | (probe raso sem arquivo de uso evidente) | Priorizar por uso real antes de criar loaders |
| App Support: Claude, Codex, Kimi, MiniMax Agent, Qwen, Qoder, Grok Bot, Devin x2, Hermes, ZCode, Zed, cloud-code, captain, auto-claude-ui, OpenUsage | variados | App Support dos GUIs; OpenUsage guarda so chaves de API |

## Pendencias

- Completar a pesquisa WEB (docs oficiais/repos) para: Claude Code, Codex, Gemini CLI, Kimi, MiniMax, Amp, Crush, Goose, Aider, Cline, Roo, Kilo, Continue, Cursor Agent, Windsurf, Copilot CLI, Qoder, Antigravity, Factory, Kiro, Zed, Warp, Junie, Jules, OpenClaw, claude-code-router, Bito, CodeAnt, Lingma.
- Decidir politica para variantes de pasta (kimi*, qoder*, minimax*): somar na ferramenta principal quando o formato for o mesmo.
- Loader dsh quando o ledger popular (JSON objeto multi-linha).
- Promover candidatos com dado real (bitowingman, codmate, opencodex, ccaassist) a ToolID + loader em rodadas futuras.


## Segunda passada (2026-09-27, completa: dotdirs + XDG + App Support)

Sonda refeita em Python cobrindo TODOS os dotdirs, ~/.local/share, ~/.config e Application Support (profundidade 3/2/2; padroes usage/token/ledger/spend/cost/stats/session/history/telemetry). 74 secoes com achados. Novidades em relacao a primeira passada:

### Achados com dado real de tokens (candidatos a loader)

| Fonte | Arquivo | Formato | Observacao |
|---|---|---|---|
| OpenCodex (~/.opencodex) | usage.jsonl (1,9 MB) | 1 registro por request: model, usage{input, output, cachedInput, reasoningOutput}, totalTokens, timestamp ms | FORMATO PRONTO; tambem spend-ledger.jsonl e routing-history.sqlite |
| CCAssist (~/.ccassist) | .search-index/usage.db | tabelas api_usage_snapshots + cumulative_usage_stats | Snapshots de uso; conferir granularidade |
| Bito Wingman (~/.bitowingman) | data/bito-wingman.db | tabelas llm_request_tracking + request_tracking | Copia de outra maquina; conferir tokens por request |
| dsh desktop (App Support/open-deepseek-harness-desktop/dsh-home) | storages/usage-stats-cache.json + .dshw-usage.json | JSON v5 com pricing/routes | O desktop mantem HOME PROPRIO (~/.dsh espelhado); adicionar como raiz do dsh |

### Achados que NAO sao fonte (evitar dupla contagem ou irrelevantes)

| Fonte | Motivo |
|---|---|
| Orca (App Support/orca/orca-codex-usage.json, 59 MB) | AGREGADOR do historico do Codex (processa os mesmos arquivos que o CodexLoader ja le); importar duplicaria tudo. Sessions com 135M+ tokens sao codex |
| OMP (~/.omp/agent/history.db, 967 KB) | Chat/fts + session_recaps, sem contadores |
| CodMate (~/.codmate/sessionIndex-v4.db) | Indice de sessoes/projects, sem tokens |
| Grok chat_history.jsonl | Sem campos de usage (uso real continua em updates.jsonl) |
| Qoder desktop (com.qoder.app.stable) | Buffers de payload/migracao, sem tokens claros |
| goose (.local/share/goose/sessions.db) | Goose e agente sem integracao (lista unsupported); conferir depois |
| Codex thread_history_1.sqlite (948 MB) | Tabelas ilegiveis/no modo readonly vazio; historico ja coberto pelos jsonl de sessao |
| osaurus / hindsight / .config/* | Historicos minimos ou sem tokens |
| Browsers/updaters (Edge/Google/TextMate/iTerm/iStat/rtk/atuin) | Historicos de UI, nao de LLM |

### Decisoes pendentes

1. Loader OpenCodex (usage.jsonl): proximo alvo mais facil e valioso (registros por request com modelo).
2. CCAssist e Bito Wingman: inspecionar granularidade antes de virar loader.
3. dsh: registrar raiz extra AppSupport/open-deepseek-harness-desktop/dsh-home (home do desktop).
4. Orca: NAO importar (agregado do codex); se um dia o codex deixar de ser legivel, revisitar.
