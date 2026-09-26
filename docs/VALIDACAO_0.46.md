# Validacao 0.46

Data: 2026-09-25. Build 0.46.0 (38).

## O que foi verificado

- 308 testes em 21 suites (Swift Testing, DEVELOPER_DIR do Xcode-beta): suite
  completa passando.
- Escopo conferido contra o pedido: legendas em ordem de UTILIZACAO nos
  graficos com legenda automatica, identificados nos prints do usuario (legenda
  por ferramenta alfabetica: Claude Code, Codex, Cursor, Devin, Grok, Hermes,
  OMP, OpenCode, Pi, Zcode; e Linhas por modelo alfabetica). Barras por modelo
  e Barras verticais por modelo nao foram tocados (diff auditavel).
- SeriesChart e StackedToolChart: cores continuam calculadas com a entrada
  alfabetica (`Palette.distinctSeriesColors` inalterada) e apenas reordenadas
  por titulo no dominio/intervalo da escala; a cor de cada ferramenta e a
  mesma antes e depois, so a ordem dos itens da legenda muda. Ordem de desenho
  das series (ForEach alfabetico) e ToolHoverCard intocados.
- Linhas por modelo e Empilhado por modelo: escala explicita com dominio na
  ordem de `modelBars` (uso) e `Palette.distinctHexes` por nome; "Outros"
  fecha a fila no empilhado. Cor por modelo passa a ser deterministica e igual
  a dos paineis de barras (antes, cores automaticas do Charts).
- Empacotamento com smoke test de abertura e instalacao em /Applications
  concluidos.

## Inventario de ordenacoes atualizado (delta da 0.46)

- Legendas (Linha, Barras por ferramenta, Empilhado por ferramenta, Linhas por
  modelo, Empilhado por modelo): USO. Legenda manual do vertical: USO (ja era).
- Todo o resto inalterado: eixos de tempo cronologicos, listas de modelos por
  uso, series desenhadas em ordem alfabetica, cards de hover, sidebar.
