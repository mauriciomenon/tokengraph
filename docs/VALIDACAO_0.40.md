# Validacao 0.40

Rodada de 2026-09-24. Correcao do posicionamento do valor no painel Barras
verticais por modelo, apos reclamacao do usuario: com annotation overlay o
numero descia para o topo da barra e, em barras baixas, colidia com os
rotulos do eixo X.

## Mudanca

- O valor passou para ANTES do topo da barra (annotation position .top,
  centralizado), dentro de um chip na cor do modelo com texto branco:
  legivel fora da barra em qualquer tema e sem encostar no eixo quando a
  barra e baixa.

## Evidencias

- Suite: 298 testes em 21 suites passando; SwiftLint limpo nos arquivos
  tocados.
- Validacao visual com os dados reais e o layout do usuario: captura
  conferiu os valores em chips coloridos acima do topo das barras, sem
  sobreposicao com os nomes do eixo X nas barras mais baixas.
- Empacotamento apos o commit final; release publicada e app reinstalado.

## Limites

- GitLab segue sem release por token sem escopo api (pendencia anterior).
