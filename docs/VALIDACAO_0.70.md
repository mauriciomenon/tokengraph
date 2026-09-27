# Validacao 0.70.0 (build 66)

Acabamento da composicao do PNG exportado do mapa de calor (sequencia da 0.69: a grade passou a sair, mas ficava pequena a esquerda com o cartao "Mais usados" flutuando no vazio a direita).

## O que mudou

- No export, a grade e o cartao "Mais usados" ficam lado a lado (HStack alinhado ao topo), ocupando o vazio; na tela segue o overlay sobreposto a area do grafico (estilo slopmeter, inalterado).
- A largura efetiva do export e fixa (1160 pt do corpo do PNG): no ImageRenderer o GeometryReader/onAppear nao alimenta o @State de largura, entao o valor default era usado sem relacao com o canvas.
- O quadrado continua fixo em 24 pt tambem no export (regra do produto preservada); a grade nao estica para preencher a largura.

## Verificacao

- PNG real exportado pelo menu do app 0.70 (arquivo em ~/Downloads) inspecionado: grade completa (27 colunas de dia x 12 faixas), cartao de modelos ao lado da grade, titulo e linha de Periodo centrados, sem vazio a direita.
- 326 testes (23 suites) passando; SwiftLint sem violacao nova em relacao ao baseline.
- Empacotamento com smoke test de abertura e instalacao em /Applications.

## Correcoes b67/b68

- b67: titulo removido por um build (o macOS 26 da capsula a qualquer item customizado de toolbar).
- b68: a pedido, "TokenGraph" volta como titulo de janela via navigationTitle — texto simples na esquerda, sem capsula (o navigationTitle nativo nunca ganha bolha). Verificado por captura na janela real.
