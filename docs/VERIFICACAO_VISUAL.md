# Verificacao visual dos graficos

Instrucao para um agente de IA conferir os graficos exportados. As regras que
cabem em teste (contagem de colunas, intervalo automatico, limites) ja estao nos
testes; aqui fica o que so se ve na imagem.

## Gerar as imagens

1. Feche o TokenGraph instalado (`pkill -x TokenGraph`): duas instancias nao
   podem abrir o mesmo banco.
2. Empacote (`SMOKE_TEST=0 Scripts/package_app.sh`) e rode o build com a pasta
   de saida:
   - todos os periodos, com e sem tema:
     `TG_VARREDURA_EXPORT=<pasta> TokenGraph.app/Contents/MacOS/TokenGraph`
   - todos os temas no periodo atual: acrescente `TG_VARREDURA_TEMAS=1`.
3. Espere o arquivo `<pasta>/.pronto`, feche o build e reabra o app instalado.

Cada subpasta e um periodo (`today`, `last24h`, `currentWeek`, `last7d`, `weeks2`,
`currentMonth`, `last30d`, `threeMonths`, `sixMonths`, `currentYear`, `last365d`)
com `com-tema/` e `sem-tema/`, um PNG por painel aberto, na ordem da tela.

## Como conferir

Divida entre agentes (2 ou 3 periodos cada), para as imagens nao lotarem um
contexto so. Cada agente le as imagens, nao altera arquivos e devolve so a lista
`periodo/arquivo: problema (gravidade)` e os arquivos OK. Duvida vira "duvidoso",
nunca afirmacao.

Em toda imagem:
- Titulo e "Periodo: inicio -> fim" no topo, sem nada por cima. O periodo bate
  com a pasta (hoje desde 00h; semana atual desde segunda 00h; mes atual desde o
  dia 1; ano atual desde 1/1; os demais terminam agora).
- Nada cortado nas bordas (eixos, nomes, valores, legenda), nada sobreposto,
  nenhuma area vazia grande sem motivo.
- PNG sem tema: fundo transparente em tudo, inclusive no cartao do mapa de calor.

Por painel:
- Mapa de calor: 1 dia = 24 colunas de 1 h numa linha; varios dias nunca viram
  uma linha so; datas logo acima da grade; cartao "Mais usados" ao lado ou abaixo,
  nunca espremido; 3 meses leva o cartao para baixo.
- Modelos mais utilizados (automatico): 4 h em hoje e 24 h; 1 dia em 7 dias e
  semana atual; 1 semana em mes atual e 30 dias; 2 semanas em 3 meses; 4 semanas
  em 6 meses, ano e 365 dias. Nome do modelo legivel acima de cada barra.
- Skills: no maximo o numero do "Visivel"; nomes de ferramenta como no app
  (Claude Code, Codex); com item escolhido no seletor, ele aparece no titulo.
- Barras por modelo: os N maiores mais os fixados do painel (fixado pequeno pode
  aparecer e um modelo maior nao fixado ficar de fora: e a regra, nao defeito).

## O que ja foi decidido (nao reportar como defeito)

- Mapa por hora em varios dias: colunas contadas a partir do minuto de inicio do
  periodo (a semana tem 42 colunas de 4 h); as colunas nao comecam na hora cheia.
- Barras por bloco: cada bloco fica na posicao do calendario; o primeiro bloco
  pode comecar antes do periodo e o eixo se estende ate ele.
