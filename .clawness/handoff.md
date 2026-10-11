# Handoff TokenGraph (branch dev)

Plano obrigatorio `docs/PLANO_ARQUITETURA.md` (banco e a verdade; usuario vai apagar as fontes). 0.194.0 instalada. Commits 9a831f2 e e8ec48f em GitHub/GitLab? so 9a831f2; 1e3aef1 (Codex 0.194.0) e o de docs ainda SEM push (limite de 1 push por hora; liberar depois das 02:36).

Feito nesta rodada: Codex sem a copia do historico do pai (105,7 B -> 26,6 B, `codex-replay`) e sem a chamada dobrada apos compactacao (26,6 B -> 25,08 B); Devin incremental; rotulos do eixo X das barras verticais. Auditados e legitimos: Cursor (eventos grandes vem do CSV oficial do Cursor, `Total Tokens` do proprio export) e Hermes (um evento por sessao com contadores acumulados da sessao; data = fim da sessao, nao distribui no tempo). Sem picos suspeitos por dia nas demais ferramentas (`.build/picos.sql`); so Codex tem eventos iguais na mesma data (164 pares, 22 M).

- Push feito: 93a4d3a igual em GitHub e GitLab.
- Auditoria por invariante (fonte x banco) concluida e correta: Zcode (ledger 3.847 M = banco; mensagens antigas 6.650+115 eventos = 6.763 mensagens), Claude (3.854 chamadas, 1.418.034.701 = fonte ate 05:07 UTC), Pi (1.730, exato), OMP (diferenca de 32 eventos e so porque a fonte as vezes nao traz `totalTokens`; banco soma input+output). Scripts em `.build/` (zcode_*.sql, claude_fonte.sh, pi_fonte.sh, omp_arquivos.sh). Restam sem auditoria por invariante: Cursor, Hermes (ja vistos como legitimos), opencode, mimo, grok.
- Proxima acao: passo 3 do plano para Zcode 5,8 s, Cursor 4,3 s, Claude 2 s. Detalhe: passo 3 do plano para Zcode 5,8 s, Cursor 4,3 s, Claude 2 s (reaproveitar por arquivo/linha como o Devin: `DevinLoader.loadIncremental`, `devinRows` no `UsageSnapshot`). Depois passos 4 e 5.
- Devin ainda grava os 20 k eventos a cada recarga (eventos com `supersededSourceEventIDs` nao entram em `reuseArchivedSpans`).
- Validacao de cada passo: suite, `.build/revalida.sh` + `.build/evidencia.sql` contra `.build/backup/2026-10-09T110500-usage-backup-sem-claude.sqlite3`, medicao no app, `erros.json` sem erro novo.

Open questions: none.

**Autostart:** no
