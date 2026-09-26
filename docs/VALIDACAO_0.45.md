# Validacao 0.45

Data: 2026-09-25. Build 0.45.0 (37).

## O que foi verificado

- 308 testes em 21 suites (Swift Testing, DEVELOPER_DIR do Xcode-beta): suite
  completa passando.
- Painel horizontal (Tokens por modelo) e menus de modelo confirmados por
  codigo e por print do usuario em ordem de UTILIZACAO (tokens decrescente):
  gpt-6-sol 400,8M > deepseek-v4-flash 238,0M > gemini-3-8-flash 192,5M >
  claude-opus-5-5 181,0M. Nenhum deles foi alterado nesta versao.
- O desordenado era o grafico VERTICAL: `BarMark` com eixo categorico sem
  dominio explicito, que o Swift Charts ordena alfabeticamente por padrao.
  Corrigido para ORDEM DE UTILIZACAO, a mesma dos dados de `modelBars`
  (tokens decrescente), com `chartXScale(domain: rows.map(\.name))`; a legenda
  manual segue a mesma ordem do eixo.
- Diferencial da versao contra a 0.44 auditado por `git diff --stat`: apenas
  ModelCharts.swift (eixo X do vertical), alem de docs e version.env. Nenhum
  outro criterio de ordenacao foi tocado. Uma tentativa intermediaria desta
  mesma rodada com ordem cronologica foi descartada por interpretacao errada
  do pedido e removida por completo (helper, cache e teste), sem vestigio no
  codigo final.
- Empacotamento com smoke test de abertura e instalacao em /Applications
  concluidos.

## Inventario de ordenacoes (apos 0.45)

- Eixos de tempo (Linha, Barras por ferramenta, Acumulado, Empilhados por
  ferramenta/modelo, Heatmap X): cronologico.
- Series por ferramenta (Linha, Barras, Acumulado, Empilhado) e cards de hover
  por ferramenta: alfabetica por titulo.
- Modelos em listas (Tokens por modelo horizontal, menu de fixar modelos,
  Mais usados/Uso recente do heatmap) e nas colunas do grafico vertical:
  utilizacao (tokens decrescente).
- Series por modelo no painel de Linhas por modelo: alfabetica (historico,
  inalterada).
- Sidebar e seletores de ferramenta: ordem configuravel (uso por padrao).
