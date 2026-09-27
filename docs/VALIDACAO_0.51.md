# Validacao 0.51.0 (build 46)

Rodada de uma remocao pedida pelo usuario: a barra de chips de ferramentas que aparecia acima do primeiro grafico aberto saia do lugar quando os paineis eram recolhidos ou expandidos ("ia pulando de grafico para grafico") e duplicava a lista da barra lateral.

## O que saiu

- O seletor de ferramentas dentro do painel (ToolPicker): chips com toggle colorido, contadores IN/OUT e expansor "Mais N". Ele era exibido apenas no primeiro painel nao recolhido, entao mudava de grafico conforme a ordem e o estado de recolhimento dos paineis.
- Nas Configuracoes, o interruptor "Exibir seletor acima do primeiro grafico", que so controlava essa barra. "Exibir lista na barra lateral" permanece.
- Codigo sem uso a partir da remocao: ToolPicker.swift, `AppSettings.showPanelTools`, `UsageStore.selectableTools(range:)`, o agrupamento de undo exclusivo dos chips (`beginChipEdit`/`chipUndoOpen`) e o teste que cobria a API removida (`selecionaveisExigemConsumoNoPeriodo`). O enum `ToolExpansion`, usado pela expansao da lista da sidebar, migrou para SidebarView.

## Por que nao perde funcao

- Ligar e desligar ferramentas continua na barra lateral (Ferramentas neste Mac) e na janela Ferramentas, que lista tambem as sem programa instalado (acesso preservado por historico, contrato da 0.22).
- Os paineis continuam reagindo a selecao da sidebar: reabrir painel herda os filtros atuais e ferramenta nova descoberta entra nos paineis existentes (contratos da 0.19/0.36 intocados).

## Verificacao

- 316 testes (22 suites) passando; o unico teste removido cobria a API excluida. Lint sem violacao nova em relacao ao baseline.
- Empacotamento com smoke test de abertura e instalacao em /Applications.
