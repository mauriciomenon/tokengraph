# Validacao 0.38

Rodada de 2026-09-24, a pedido do usuario apos usar a 0.37: os rotulos do
eixo X do painel Barras verticais por modelo encolhiam demais (fonte
forcada em caption2) e as barras usavam uma unica cor de destaque.

## Mudanca

- Rotulo do eixo X na fonte padrao dos demais graficos (o modificador de
  fonte foi removido).
- Cor por barra com foregroundStyle(by: Modelo), a mesma mecanica de Linhas
  por modelo e Tokens por modelo.

## Evidencias

- Suite: 296 testes em 20 suites passando; SwiftLint sem avisos novos.
- Validacao visual com os dados reais e o layout do usuario (que ja continha
  o painel): captura conferiu rotulos glm-5.3-flash, gpt-6-luna, glm-5.3 e
  gpt-6-astra em tamanho normal e legivel, cada barra com uma cor diferente
  da paleta categorica usada nos outros graficos de modelo.
- Empacotamento apos o commit final; app reinstalado em /Applications.

## Limites

- Nenhum novo.
