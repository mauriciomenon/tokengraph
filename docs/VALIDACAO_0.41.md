# Validacao 0.41

Rodada de 2026-09-24, ajustes de escala e degradê a pedido do usuario apos
usar a 0.40.

## Mudanca

- Barras verticais por modelo: o plot passa a ocupar toda a altura
  disponivel do painel (antes tinha altura fixa de 260 pt, e a maior barra
  preenchia menos da metade da area visivel em painel alto).
- Barras por modelo (horizontal): a capsula passa a ser relativa ao MAIOR
  modelo do periodo, nao ao TOTAL (o maior preenche a largura; o percentual
  do texto continua relativo ao TOTAL do periodo).
- Degrade da capsula horizontal invertido: tom escuro no zero (inicio) e cor
  pura na ponta do valor, demarcando a transicao; o esquema de cores por
  modelo e o degradê do vertical (puro no topo do valor, escuro no zero)
  permanecem.

## Evidencias

- Suite: 298 testes em 21 suites; SwiftLint limpo nos arquivos tocados.
- Validacao visual com os dados reais e o layout do usuario: barra vertical
  maxima em mais de 80% da altura com respiro so para o chip, capsula
  horizontal da primeira linha quase cheia e degradê horizontal com inicio
  escuro e ponta pura.
- Empacotamento apos o commit final; release publicada e app reinstalado.

## Limites

- GitLab segue sem release por token sem escopo api (pendencia anterior).
