# Retirada dos avisos da interface - 0.177.0/build225

## Pedido e entrega

O usuario mandou retirar a faixa da imagem e rejeitou transferir avisos para os Indicadores. Entregue: retirada dos paineis, PNG individual, PNG em lote e bloco de avisos dos Indicadores. Nenhuma opcao, tooltip, dialogo ou destino alternativo adicionado.

5138f75 remove TemporalQualityCaption e seus tres usos.2c6b9e5 remove o bloco de avisos de IndicatorsView. Arquivos: PanelCard.swift, ChartExportBatch.swift, IndicatorsView.swift e version.env. Core, leitores, agregacoes, esquema SQLite e testes existentes sem alteracoes nesta rodada. Nao houve edicao manual de banco ou preferencias.

## Validacao focada

- swift test --build-system native --filter TemporalQualityTests:6 testes/1 suite PASS0.032s, apos retirada dos paineis. Sem repeticao apos ajuste exclusivamente visual dos Indicadores.
- swift build --build-system native: PASS3.30s apos retirada dos Indicadores.
- swiftlint lint --strict nos tres arquivos Swift alterados: zero violacoes; git diff --check PASS.
- SIGNING_MODE=adhoc SMOKE_TEST=0 ARCHES=arm64 bash Scripts/package_app.sh release: PASS build225,24.81s. Avisos existentes de depreciacao SwiftPM/hdiutil.
- App instalado em /Applications/TokenGraph.app, versao0.177.0/build225/GitCommit2c6b9e5, Mach-O arm64. codesign --verify --deep --strict PASS. Binario do pacote e da instalacao com mesmo SHA256:ef57d02b07a0916746819b7a242050a146c82e9e5daeff3eb2ec711d502c7f60.
- GUI225 aberta via exec e conferida por CUA. Indicadores mostra TOTAL969.0M sem bloco Avisos/Detalhes. Janela principal carregou consumo, TOTAL969.0M, sem faixa ou Aviso temporal; periodo e graficos presentes. Captura feita durante refresh em segundo plano, nao e certificacao da importacao completa.
- PNG do ChartExportItemView renderizado com evento sintetico timePrecision=session:1392x404, TOTAL1100, sem faixa. PNG individual teve retirada direta e compilacao; nao foi exportado banco pessoal para validar o caminho individual.

## Evidencias locais

/tmp/tg-177-focused.log, tg-177-build225-debug.log, tg-177-package225.log, tg-177-render.swift/log/export-sintetico.png, tg-177-indicadores225-private.ax/png e tg-177-main225-loaded-private.ax/png. Capturas pessoais ficam fora do Git. stderr app225 vazio na verificacao final.

A primeira compilacao revelou uso adicional em ChartExportBatch e foi corrigida antes do commit. Compilacao inicial do harness exigiu o include do modulo libzstd; tentativas com include errado falharam, render final passou. Timeouts CUA ao consultar binding da janela Indicadores ja fechada nao foram considerados PASS; nova selecao da janela principal retornou estado e captura normalmente.

## Limites e continuacao

A retirada visual nao prova correcao de horarios/modelos ou validacao integral do SQLite. Dados e pendencias anteriores permanecem no HANDOFF_CLAUDE_0.176.md, atualizado para225.113 era recorte dos paineis223;175 e conjunto historico Devin, sem equivalencia. Sem suite completa, novos testes, scanners pesados, revisao externa nova ou push. Metadados SQLite conservados.

Proxima atividade: Claude continuar os casos reproduziveis de confiabilidade dos dados registrados no handoff; nao recolocar avisos removidos por ordem explicita.
