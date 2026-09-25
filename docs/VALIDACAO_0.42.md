# Validacao 0.42

Data: 2026-09-24. Build 0.42.0 (34).

## O que foi verificado

- 306 testes em 21 suites (Swift Testing, DEVELOPER_DIR do Xcode-beta): suite
  completa passando, incluindo os novos testes de desempate de cores por modelo
  e por ferramenta, Log default no painel vertical e movimentacao de painel.
- App executado com os dados reais do usuario (build de debug sobre o cache
  real) e capturas analisadas ponto a ponto:
  - Barras verticais por modelo: colunas vizinhas com cores distintas (sem
    pares vermelho/laranja ou azul/violeta quase iguais), Log marcado apos a
    migracao e chip de valor com respiro claro em relacao aos seletores.
  - Barras por ferramenta: o par azul/violeta quase igual passou a exibir um
    tom claramente mais claro, mantendo o matiz configurado.
  - Barras por modelo (horizontal): valores em linha unica e espacamento
    uniforme entre as linhas do bloco.
  - Cabecalho: seta para cima a esquerda do X em todos os paineis, apagada
    apenas no primeiro.
- Migracao unica do Log: primeiro carregamento com layout persistido marca
  Log nos paineis verticais existentes e grava a flag; releitura com o toggle
  desligado pelo usuario preserva a escolha (teste dedicado).

## Limites

- A variante de luminosidade nas cores por ferramenta vale para os graficos de
  serie (Linha, Barras, Barras por ferramenta) e para o cartao de hover; os
  chips da barra lateral seguem a cor configurada original.
- Release no GitLab segue pendente de token com escopo api.
