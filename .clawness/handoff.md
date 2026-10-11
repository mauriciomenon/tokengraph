# Handoff TokenGraph (branch dev)

Plano obrigatorio `docs/PLANO_ARQUITETURA.md` (banco e a verdade; usuario vai apagar as fontes). 0.193.0 instalada, commit 9a831f2 em GitHub e GitLab. Feito: passos 1 e 2, Devin incremental (21,8 s -> 1,9 s), Codex sem a copia do historico do pai (105,7 B -> 26,6 B, 53.494 linhas `codex-replay`), rotulos do eixo X das barras verticais.

- Proxima acao 1 (dados suspeitos, prioridade do usuario): auditar eventos gigantes das outras ferramentas, como foi o Codex. `select tool,count(*),max(total_tokens)/1e6 from usage_events where superseded_by is null group by tool`: Cursor tem 141 eventos acima de 3 M (maior 29 M) e Hermes 8 (maior 10 M). Ver se e consumo real (export por pedido com varias chamadas) ou acumulado/copia; pedir ao usuario so se a fonte for ambigua. Mesma sondagem: `.build/codex_big.sql` mostra como inspecionar raw e fonte.
- Proxima acao 2: passo 3 do plano para Zcode 5,8 s, Cursor 4,3 s, Claude 2 s (reaproveitar por arquivo/linha como o Devin: `DevinLoader.loadIncremental`, `devinRows` no `UsageSnapshot`). Depois passos 4 e 5.
- Lembrar: Devin ainda grava os 20 k eventos todos a cada recarga (eventos com `supersededSourceEventIDs` nao entram em `reuseArchivedSpans`); melhoria futura no writer.
- Validacao de cada passo: suite, `.build/revalida.sh` + `.build/evidencia.sql` contra `.build/backup/2026-10-09T110500-usage-backup-sem-claude.sqlite3`, medicao no app, `erros.json` sem erro novo.
- Push: no maximo 1x por hora, GitHub e GitLab, hash conferido.

Open questions: none.

**Autostart:** no
