# Handoff TokenGraph (branch dev)

Plano obrigatorio `docs/PLANO_ARQUITETURA.md` (banco e a verdade; usuario vai apagar as fontes). 0.196.0 instalada e em GitHub/GitLab (`1c28f22`).

Feito nesta rodada: auditoria fonte x banco por invariante (Zcode, Claude, Pi, OMP, opencode corretos); chave de ordem por ferramenta; abertura com telas em ~2 s; carga do snapshot 10 s -> 4,6 s; recarga 12 s -> 5,4 s; MiniMax deixou de reler a cada recarga; reaproveitamento de eventos de substituicao com verificacao em SQL. Detalhe no plano (passos 2b e 2c).

- Proxima acao 1: memoria (~0,9 GB). Dois conjuntos de eventos (cache da recarga e telas), cada evento com caixa de metadata de ~430 B (`UsageMetadata`, 26 campos opcionais). Opcoes: eventos de tela sem caixa (`effectiveModel`/`timePrecision` direto no `TokenEvent`), internar strings repetidas na leitura, ou o passo 5 do plano (graficos por SQL agregado).
- Proxima acao 2: Claude 2,2 s por recarga (`ClaudeLoader`, `.build/perfil_claude.sh`). Reaproveitar por arquivo exige reler arquivos que compartilham `message.id` (310 ids em varios arquivos).
- Proxima acao 3: passo 4 do plano (reconciliacao lendo so colunas e janelas necessarias).
- Medicao: `.build/dois_ciclos.sh` (abre duas vezes e mostra as fases), logs `fases:` e `Gravacao fases`. Validacao: suite, `.build/revalida.sh` + `.build/evidencia.sql`, `.build/claude_fonte.sh` (ajustar o corte de data), `erros.json` sem erro novo.
- Push: 1 por hora; ultimo 1c28f22.

Open questions: none.

**Autostart:** no
