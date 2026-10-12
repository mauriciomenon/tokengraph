# Handoff TokenGraph (branch dev)

Plano obrigatorio `docs/PLANO_ARQUITETURA.md` (banco e a verdade; usuario vai apagar as fontes). Ultima release publicada (push): 0.203.0. 0.204.0 (build 256) instalada em /Applications (assinatura e hash conferidos contra o pacote), commit d67acc9, tag `v0.204.0` so local, SEM push. Backup do app antigo: `.build/backup/2026-10-12T143000-TokenGraph-0.203.0.app`. Testada no app real (dois ciclos): Claude 1,7 s na recarga, Codex 25.086.980.619 tokens (184.469 eventos), sem salto novo. Os 2 avisos novos no `erros.json` sao o alerta de 11/10 20:02 do Codex (revert da 0.202) repetido a cada recarga ate 12/10 ~20:02; nao e contagem nova.

Feito em 2026-10-12:
- Tags anotadas `v0.159.0` a `v0.202.0` (ultimo commit de cada versao em `version.env`), publicadas em GitHub e GitLab. `0.158.0` nao existe em `version.env`, ficou sem tag. `v0.76` local difere da remota; nao tocar sem pedido.
- Zip das fontes do Claude: `.build/backup/2026-10-12T132500-claude-projects.zip` (405 arquivos, conferido contra a pasta).
- Claude 2,6 s -> 1,7 s por recarga: leitura em paralelo (`ParallelSlices`), mesma ordem e mesmo total (5.734 eventos). O arquivo de 54 MB limita o ganho.
- Barra lateral, Adicionar: Skills por chamada e Skills por ferramenta (`ChartKind.sidebarAddOrder`, 12 botoes). Skills por modelo so no menu do app.
- Docs corrigidos: HANDOFF, PLANO, CHANGELOG. Suite: 1.026 testes verdes.

Pendente:
- Conferencia visual do eixo X do grafico por modelo com colunas estreitas (so no app aberto; PNG nao reproduz).
- Janela de 1 s do Codex: sem sinal de erro (184.392 eventos, 25.082.304.769 tokens, igual ao documentado); so uma comparacao com as fontes prova os limites.
- SwiftLint estrito tem 87 avisos antigos (o handoff dizia zerado, estava errado). Arquivos novos limpos.
- Acumulado por modelo (novo `ChartKind`): por ultimo, combinado com o usuario.
- Proximas acoes do plano: passo 4 (reconciliacao so com colunas e janelas necessarias) e passo 5 (graficos por SQL agregado, memoria).
- Push: GitHub e GitLab por SSH, 1 por hora; conferir hash nos dois.

Validacao: suite, `.build/revalida.sh` + `.build/evidencia.sql`, `.build/claude_fonte.sh`, `erros.json` sem erro novo. Medicao: `.build/dois_ciclos.sh`, `TG_CLAUDE_PROBE=1 TG_CLAUDE_ROUNDS=3 swift test -c release --filter realClaudeLoadProbe`.

Open questions: none.

**Autostart:** no
