# Validacao 0.66.0 (build 62)

Ajustes no cartao "Mais usados" do heatmap e correcao do titulo centralizado da barra.

## O que mudou

- Cartao "Mais usados" (heatmap): sem largura fixa — acompanha o conteudo; o valor fica colado ao nome (espaço de 6 pt, sem espaçador), e o cartao desceu 20 pt, deixando de cobrir os cabecalhos de dia (dd/MM).
- Titulo "TokenGraph": centralizado na barra como texto puro, sem capsula e sem duplicar (o navigationTitle da coluna de detalhe foi removido). O macOS 26 desenha uma capsula de vidro em volta de qualquer item da barra de ferramentas; o texto centralizado e renderizado como conteudo plain para ficar sem a capsula.

## Verificacao

- 324 testes (23 suites) passando; SwiftLint sem violacao nova em relacao ao baseline.
- Validacao ao vivo por captura da janela real: cartao compacto com valores colados aos nomes e deslocado para baixo; barra com um unico "TokenGraph" centralizado, sem bolha.
- Empacotamento com smoke test de abertura e instalacao em /Applications.
