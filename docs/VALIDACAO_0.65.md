# Validacao 0.65.0 (build 60)

Pedido do usuario: os graficos devem mostrar qual e o periodo — "senao exporta e vai saber como?". Avaliacao feita conforme a sugestao do usuario (no meio; fora do plot; export sempre).

## Avaliacao e decisao

- Export: o PNG passa a carregar o periodo SEMPRE, centralizado sob o titulo (titulo e periodo centrados, grafico abaixo). A imagem exportada se autodescreve.
- Tela: a linha "Período: X → Y" fica centralizada no RODAPE de cada painel, fora do plot — nao invade a area do grafico em nenhum tipo, entao nao houve caso que exigisse "somente no export". Painel recolhido nao mostra a linha.
- Formato: "Período: 01/09/26, 00:00 → 26/09/26, 22:29" (mesmo formato da sidebar), refletindo o resolvedRange do painel (respeita "Periodo proprio" e "Cortar inicio vazio").

## Verificacao

- 324 testes (23 suites) passando; SwiftLint sem violacao nova em relacao ao baseline.
- Validacao ao vivo na janela real do app 0.65: rodape centralizado com o periodo nos paineis, refletindo o preset escolhido.
- O corpo do export usa a mesma linha (titulo + periodo centrados + grafico). Empacotamento com smoke test de abertura e instalacao em /Applications.
