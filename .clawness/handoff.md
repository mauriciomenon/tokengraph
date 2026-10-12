# Handoff TokenGraph (branch dev)

Plano obrigatorio `docs/PLANO_ARQUITETURA.md` (banco e a verdade; usuario vai apagar as fontes). 0.202.0 instalada e publicada.

Feito nesta rodada: auditoria fonte x banco por invariante (Zcode, Claude, Pi, OMP, opencode corretos); chave de ordem por ferramenta; abertura com telas em ~2 s; carga do snapshot 10 s -> 4,6 s; recarga 12 s -> 5,4 s; MiniMax deixou de reler a cada recarga; reaproveitamento de eventos de substituicao com verificacao em SQL. Detalhe no plano (passos 2b e 2c).

- Memoria ja caiu de 860 MB para 685 MB (0.197.0: eventos das telas compactos, textos internados). Proxima opcao: o passo 5 do plano (graficos por SQL agregado).
- Proxima acao 2: Claude 2,2 s por recarga (`ClaudeLoader`, `.build/perfil_claude.sh`). Reaproveitar por arquivo exige reler arquivos que compartilham `message.id` (310 ids em varios arquivos).
- Proxima acao 3: passo 4 do plano (reconciliacao lendo so colunas e janelas necessarias).
- Medicao: `.build/dois_ciclos.sh` (abre duas vezes e mostra as fases), logs `fases:` e `Gravacao fases`. Validacao: suite, `.build/revalida.sh` + `.build/evidencia.sql`, `.build/claude_fonte.sh` (ajustar o corte de data), `erros.json` sem erro novo.
- Push: 1 por hora; ultimo bfe0788 as 17:56.

Limitacoes conhecidas: o descarte da copia do pai do Codex e por janela de 1 s (testado nos limites; usar o arquivo do pai como prova inflou o Codex em 21 B e foi revertido, ver CHANGELOG 0.202). Backup: 8 copias semanais e 4 antes-perda comprimidas, as mais antigas sao removidas pelo app. 0.203.0: dedupe de `sourceUsageJSON == rawUsageJSON` FEITO (codec em `UsageMetadata`, migracao unica `dedupeSourceEvidence`, colunas derivadas leem `COALESCE(source, raw)`); banco real conferido linha a linha com o backup `.build/backup/2026-10-11T233000-usage-antes-dedupe-fonte.sqlite3` (0 diferencas), VACUUM manual 1,39 GB -> 892 MB. `usage_removed_keys` tem 0 linhas (sem poda). Eixo X das barras por ferramenta conferido no app; o do grafico por modelo com colunas estreitas nao.

Open questions: none.

**Autostart:** no
