# Handoff TokenGraph (branch dev)

Plano obrigatorio `docs/PLANO_ARQUITETURA.md` (banco e a verdade; usuario vai apagar as fontes). 0.194.0 instalada. Commits 9a831f2 e e8ec48f em GitHub/GitLab? so 9a831f2; 1e3aef1 (Codex 0.194.0) e o de docs ainda SEM push (limite de 1 push por hora; liberar depois das 02:36).

Feito nesta rodada: Codex sem a copia do historico do pai (105,7 B -> 26,6 B, `codex-replay`) e sem a chamada dobrada apos compactacao (26,6 B -> 25,08 B); Devin incremental; rotulos do eixo X das barras verticais. Auditados e legitimos: Cursor (eventos grandes vem do CSV oficial do Cursor, `Total Tokens` do proprio export) e Hermes (um evento por sessao com contadores acumulados da sessao; data = fim da sessao, nao distribui no tempo). Sem picos suspeitos por dia nas demais ferramentas (`.build/picos.sql`); so Codex tem eventos iguais na mesma data (164 pares, 22 M).

- Proxima acao 1: push (`git push github dev` e `git push gitlab dev`, hash conferido) depois das 02:36.
- Proxima acao 2: auditoria por invariante nas outras ferramentas, como `.build/codex_last.sql` fez no Codex (soma dos eventos contra o uso reportado pela fonte por arquivo). Candidatos: Claude (subagentes), Zcode, Pi/OMP.
- Proxima acao 3: passo 3 do plano para Zcode 5,8 s, Cursor 4,3 s, Claude 2 s (reaproveitar por arquivo/linha como o Devin: `DevinLoader.loadIncremental`, `devinRows` no `UsageSnapshot`). Depois passos 4 e 5.
- Devin ainda grava os 20 k eventos a cada recarga (eventos com `supersededSourceEventIDs` nao entram em `reuseArchivedSpans`).
- Validacao de cada passo: suite, `.build/revalida.sh` + `.build/evidencia.sql` contra `.build/backup/2026-10-09T110500-usage-backup-sem-claude.sqlite3`, medicao no app, `erros.json` sem erro novo.

Open questions: none.

**Autostart:** no
