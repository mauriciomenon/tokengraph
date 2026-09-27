# Validacao 0.50.0 (build 45)

Rodada de duas correcoes reportadas pelo usuario no app 0.49: o periodo voltava ao padrao quando os dados eram atualizados e o slop de IA colado no titulo do primeiro grafico continuava exibido.

## Periodo escolhido persiste

- Causa raiz: o preset global era reiniciado para "Ultimos 7 dias" em toda abertura (`UsageStore.init` fixava `preset = .last7d`) e nunca foi gravado nas preferencias. O botao "Atualizar dados" em si nao muda preset nem tipo; o flip diario (24 colunas de 1 h) para semanal (7 dias, 6 faixas de 4 h) do mapa de calor vinha da reabertura/reinicio com o preset padrao. O layout por painel ja era persistido; faltava exatamente o periodo global.
- Correcao: `AppSettings` grava `periodPreset`, `customPeriodFrom` e `customPeriodTo` (decodificacao tolerante a settings antigos). `applyPreset`, as datas do periodo personalizado (novos setters `setCustomPeriodFrom/To` usados pela sidebar) e o undo do periodo chamam `persistPeriod()`. No init, o preset restaurado e reancorado no instante atual: correntes (Hoje, Mes atual, Ano atual) reancoram pelo getter existente e janelas moveis continuam deslizando a cada recarga, conforme o contrato da 0.36. Personalizado restaura as datas exatas gravadas.
- O que persiste e a escolha do usuario (preset e datas custom), nao o instante da janela movel; nenhuma regra de deslize foi alterada.

## Titulo de painel nao retem colagem

- Causa raiz: o slop reportado estava gravado no `panelLayout` do `settings.json` real; a guarda da 0.49 sanitizava (truncava em 80 caracteres) e mantinha o texto, entao o titulo do primeiro grafico (mapa de calor) continuava sendo a frase colada.
- Correcao: `ChartPanel.acceptedTitle(_:kind:limit:)` define a politica: titulo de painel e um nome curto. Texto que enche o limite de 80 caracteres ou titulo vazio volta ao titulo padrao do tipo do grafico ("Mapa de calor", "Linha", ...). Vale na edicao (a colagem nao "pega" e o campo volta ao nome atual) e no carregamento do layout persistido, inclusive paineis fechados. A limpeza do layout ja gravado e escrita de volta nas preferencias na mesma abertura, entao o slop sai do disco na primeira execucao da 0.50.
- `sanitizedTitle` permanece como limpador interno (quebras, travessao, espacos) usado por `acceptedTitle`; nomes curtos escolhidos pelo usuario continuam valendo e persistindo.

## Verificacao

- 317 testes (22 suites) passando; novos testes em `TituloEPeriodoTests`:
  - `colagemAcidentalNaoViraTituloDePainel`: a colagem real reportada na edicao vira "Mapa de calor"; renomear com nome curto ("API") continua valendo; o slop persistido no formato exato da 0.49 (80 caracteres com reticencias) volta ao nome do tipo no carregamento, em abertos e fechados, e o layout limpo e gravado de volta nas preferencias.
  - `periodoEscolhidoSobreviveAAtualizacaoDeDadosEReabertura`: `applyPreset(.today)` grava o preset e uma store reaberta com as mesmas preferencias reancora a janela no dia atual (formato diario preservado); periodo personalizado restaura as datas gravadas.
  - `undoDoPeriodoTambemGravaEscolha`: desfazer o periodo restaura e grava a escolha revertida.
- SwiftLint: nenhuma violacao nova em relacao ao baseline anterior (os dois metodos de restauracao do init foram extraidos para manter a complexidade do init; o switch de rampas do heatmap passou a computed property exaustiva, preservando a garantia da 0.49 de que tema novo sem rampa nao compila, com as mesmas cores).
- Empacotamento com smoke test de abertura e instalacao em /Applications.

## Fora de escopo nesta rodada

- Violacoes de lint pre-existentes ao baseline (arquivos e testes anteriores) ficaram intocadas.
- Campos de texto de baixo risco (caminho em Ferramentas, nome de colecao e HEX em Settings) seguem a decisao de escopo da 0.49.
