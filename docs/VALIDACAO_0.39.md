# Validacao 0.39

Rodada de 2026-09-24, refinamento do painel Barras verticais por modelo a
pedido do usuario, estendido ao painel Barras por modelo horizontal.

## Mudanca

- Legenda manual de cores abaixo do grafico vertical, separada dos rotulos do
  eixo por linha extra de respiro (VStack spacing 14; legenda automatica do
  Charts desligada).
- Degrade em cada barra: tom base no topo e versao escurecida na base; na
  barra horizontal, do inicio para o fim da capsula.
- Valor do modelo em texto branco no topo de cada coluna (annotation overlay,
  formato compactado de tokens).
- Paleta deterministica por nome de modelo (hash estavel do nome em 12 cores;
  Palette.modelColor/modelGradient): o mesmo modelo tem a mesma cor em
  qualquer painel e sessao, e vertical e horizontal passam a respeitar as
  mesmas cores. O track da capsula horizontal usa a cor do modelo em 12%.

## Evidencias

- Suite: 298 testes em 21 suites passando; SwiftLint sem avisos nos arquivos
  tocados. Novos: PaletteModelTests (determinismo e distincao entre modelos).
- Validacao visual com os dados reais e o layout do usuario: captura conferiu
  a faixa de espaco entre eixo e legenda, o degrade vertical por barra, os
  valores compactados em branco no topo das colunas e a correspondencia
  um-a-um entre os circulos da legenda e as cores das barras.
- Empacotamento apos o commit final; app reinstalado em /Applications.

## Limites

- Os paineis de linha e empilhado por modelo seguem com a paleta automatica
  do Charts (por ordem de serie); unifica-los na paleta deterministica ficou
  como proximo passo natural, nao pedido nesta rodada.
