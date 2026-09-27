# Validacao 0.74.0 (build 75)

Pedido do usuario: opcao em Edit para exportar graficos em lote, no estilo da janela de origens das ferramentas.

## O que foi implementado

- Menu Edit > "Exportar graficos..." abre janela propria com linhas configuraveis: checkbox de inclusao, seletor do grafico com NOME POR EXTENSO (Mapa de calor, Tokens por modelo...), seletor de periodo (presets, sem personalizado), seletor de saida (Arquivo ou Grupo) e campo do nome do grupo.
- Grupos: linhas com o mesmo nome de grupo saem numa UNICA imagem vertical, um grafico abaixo do outro (o conceito pedido: "tokens por modelo mensal com outro grafico logo abaixo").
- Persistencia: as linhas ficam gravadas nas preferencias (AppSettings.exportRows); a lista nasce com 6 linhas padroes uteis e ha botao marcar/desmarcar todos. A janela e compacta (mesmo padrao da janela Ferramentas) e rola quando a lista cresce; da para adicionar e remover linhas.
- Exportacao: escolhe-se a pasta uma vez (NSOpenPanel) e todos os arquivos sao gravados; nome curto seguindo as regras do export (ASCII, sem espacos, carimbo ISO): arquivo individual usa o tipo do grafico (ex.: TokenGraph-stackedModels-...png) e grupo usa o nome saneado (ex.: TokenGraph-mensal-...png).
- Renderizacao reusa as variantes de export (sem ScrollView/material) do export de painel; o switch de grafico foi unificado em PanelChartBody (PanelCard e o lote compartilham).

## Verificacao

- 337 testes (25 suites) passando; novos: seis linhas por padrao + persistencia da edicao; regras do nome de saida (sem espacos, prefixo/sufixo, saneacao).
- Janela verificada ao vivo: aberta pelo menu Edit, seis linhas padrao, colunas corretas, marcar todos.
- SwiftLint sem violacao nova; empacotamento com smoke test e instalacao em /Applications.

## Pendentes de refinamento futuro (aceitos pelo usuario)

- Preview da imagem, reordenacao de linhas/grupos, outros formatos de saida.
