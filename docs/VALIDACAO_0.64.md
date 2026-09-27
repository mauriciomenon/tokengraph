# Validacao 0.64.0 (build 59)

Ajuste visual pedido pelo usuario: a legenda dos graficos de serie comecava colada no canto esquerdo do quadro (embaixo da calha de valores do eixo Y) e deve comecar abaixo do zero.

## O que mudou

- ChartZeroLegend (ChartSupport.swift): legenda inferior com chips (circulo + nome) indentada 48 pt a partir do quadro, colocando o primeiro item alinhado com o zero do eixo Y.
- Aplicada aos quatro graficos com legenda automatica: Linha por ferramenta, Barras por ferramenta, Empilhado por ferramenta (SeriesChart/StackedToolChart), Linhas por modelo e Tokens por modelo. Os verticais mantem as legendas manuais que ja tinham.

## Verificacao

- 324 testes (23 suites) passando; SwiftLint sem violacao nova em relacao ao baseline.
- Validacao ao vivo na janela real do app 0.64 por captura: a legenda comeca sob o zero do eixo Y e nao mais no canto esquerdo.
- Empacotamento com smoke test de abertura e instalacao em /Applications.
