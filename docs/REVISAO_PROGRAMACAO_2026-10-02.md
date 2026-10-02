# Revisao de programacao 2026-10-02

Varredura adversarial em quatro lentes (agregacao/estado, carregadores/validacao,
UI/tema/export, consistencia e contradicoes), com medicao nos bancos reais e
prova por mutacao do que foi corrigido. Este documento e a lista de trabalho:
o que ja foi corrigido e o que fica aberto.

## Corrigido nesta rodada (0.114)

1. Nome da skill do Codex vinha de VARREDURA DE TEXTO do `item_json`, com a acao
   de leitura usada apenas como portao: um `ls` que lista varias skills contava a
   PRIMEIRA do texto (medido no banco real: `i-have-adhd` +1, `coderabbit-review`
   -1) e a leitura verdadeira era descartada quando o primeiro caminho citado era
   invalido (`codex-review` desaparecia). Agora o nome sai da acao tipada como
   leitura. Irm[a]o direto do bug do `<nome>`.
2. Hermes contava a MESMA chamada duas vezes (o banco guarda copias com
   `active=0/compacted=1`): 27 linhas contra 25 chamadas reais. Dedupe por
   `created_at` + `payload`.
3. `statsByModel` criava barra SEM NOME para evento sem modelo, ao contrario de
   toda agregacao de modelo do app. Modelo vazio nao entra.
4. Grade diaria do heatmap perdia dia depois da virada de horario de verao a
   meia-noite (Santiago, Havana, Cairo, Beirute, Acores): somar um dia a partir
   da meia-noite devolve 01:00 e o cursor ficava em 01:00 para sempre, entao
   todos os dias seguintes deixavam de casar com a chave do dia (medido: 980 de
   1830 tokens desenhados). Corrigido no cursor da grade, em `mondayStart`, em
   `SampleInterval.next` (dias e semanas) e na sequencia de dias (era instantaneo,
   virou comparacao de dia).
5. Bloco de 6 h e 12 h usava horas DECORRIDAS em vez de hora de relogio: no dia
   da virada as duas diferem e a barra ia para a hora errada.
6. `HeatmapView` no modo de cor PADRAO (`brand`) usava a rampa CRUA do tema e, em
   10 temas escuros, o primeiro degrau e exatamente a cor do cartao: "pouco uso"
   ficava identico a "nenhum uso" e a grade parecia sem quadrados. Toda rampa
   passa agora pelo afastamento do painel (`Palette.heatmapDisplaySteps`), com
   teste por tema (os dois ramos do modo brand) e guarda de politica.
7. Export do painel ainda usava o codigo antigo: moldura propria de 1200 (o
   conteudo era desenhado para 1352 e passava da moldura), fundo do tema
   incondicional (o modo "sem o tema, transparente" saia com bloco opaco) e
   esquema fixado na preferencia da view, que o renderizador ignora. O corpo do
   painel ficou sem moldura/fundo/esquema; quem decide e o `ChartExport`.
8. A janela "Exportar graficos" nao fixava o esquema (tema claro com macOS escuro
   = texto branco sobre fundo claro).
9. Rampa do heatmap no export era ancorada no cartao, mas o PNG pinta o fundo do
   tema (nao ha cartao no arquivo): a garantia de contraste valia para outra
   superficie. `heatmapPalette`/`heatmapDisplaySteps` aceitam a superficie.
10. Contador de skills nao tinha teto na LEITURA do arquivo (so no init), entao
    `9999` editado a mao inundava lista e seletor.

## Corrigido tambem na 0.115

- "Skills por ferramenta" usava a paleta de MODELO para nome de ferramenta (ignorava a colecao) — passou a usar a paleta de ferramentas.
- Evento de skill sem data valida virava "agora" — agora e ignorado com log, como no loader de token.
- Rodape da sidebar comparava o total com o valor CRU do ajuste (escondia "Mais N") — compara com o numero desenhado.
- As duas contradicoes de doc: celula do heatmap (altura fixa, largura esticada ate 2x) e denominador do percentual dos modelos (total do periodo; `modelGrandTotal` nao e denominador e nao tem consumidor).

## Aberto (achado, ainda nao corrigido)

P1/P2:
- Fonte customizada que e PAI de uma raiz canonica (ex.: `~/.omp`): a validacao
  aceita e o dedupe descarta a origem inteira, entao o conteudo fora da canonica
  fica invisivel. A correcao e ler a pasta PULANDO as subarvores canonicas, o que
  exige que leitura e carimbo usem o mesmo conjunto (foi mexendo nisso que a
  contagem dupla apareceu na 0.110) — por isso nao foi feita com pressa.
- Cor da bolinha no cartao de hover do heatmap e recalculada sobre o subconjunto
  da celula, entao pode diferir da serie no grafico.
- Fonte de skill JSONL (`jsonlSources()` devolve vazio) e codigo MORTO; a 0.113
  atribuiu a ela a porta do `<nome>`, o que e falso (claim corrigido no CHANGELOG).

P3:
- `cardOffsetY` pode estourar o Canvas quando o cartao e mais alto que a grade.
- `ChartZeroLegend` usa recuo fixo de 48 pt para alinhar com o zero do eixo
  (numero magico; deveria medir a calha).
- `ChartInlineLegend.textOutline` usa `theme.colorScheme`, que e nil em `.system`
  (contorno branco sempre).
- Swatch "Cor por ferramenta" no Settings mostra o hex base, nao a cor desenhada.
- Limites duplicados: `8` do hover (4 lugares), `12` do modelo, `pageSize` do
  comentario (diz 15, codigo 12), `regra` do cache no comentario (lista ate 5),
  caminho do Cursor `state.vscdb` em 3 arquivos, caminho do cache de skills fora
  do `AppPaths`.
- Codigo morto: `emptyCellColor`, `topModel(in:)`, `cumulative(from:)` (so teste),
  `showingSettings`, `isRedrawing`, ramo `.custom` do `sortCaption`,
  `availableHeight` ignorado em `HeatmapLayout.cell`.
- `snapshot currentVersion = 10` sem registro na doc; `HANDOFF` sem secao 0.113
  (bullet estava sob o cabecalho 0.112).
- `ExportModeTests.larguraDoExportEUmaSo` nao confere quem usa a largura: a
  guarda de politica do export cobre isso (endurecida).

## Metodo

Quatro agentes independentes com lentes distintas, todos instruidos a so reportar
defeito com caso concreto; as correcoes foram provadas por mutacao (reintroduzir
o defeito reprova o teste) e por medicao nos bancos reais quando aplicavel.
