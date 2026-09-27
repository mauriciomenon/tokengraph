# Validacao 0.59.0 (build 54)

Reorganizacao da barra de ferramentas apontada pelo usuario: desfazer confundia com atualizar, o "+" inseria painel sem escolha e o par desfazer/refazer precisava morar na esquerda, ao lado do botao que recolhe a barra lateral.

## O que mudou

- Refazer implementado de fato na store (redoStack, canRedo, redo): o desfazer agora tem o par refazer; toda acao nova invalida o refazer, e desfazer/refazer compartilham a mesma restauracao de estado (paineis, ferramentas, modelos, periodo) com persistencia.
- Os botoes Desfazer (seta em U para tras) e Refazer (seta em U para frente) usam a linguagem visual padrao de desfazer/refazer, ficam na regiao esquerda da barra, imediatamente ao lado do botao que recolhe a barra lateral, e as dicas de mouse sao apenas "Desfazer" e "Refazer". Observacao de plataforma: o macOS fixa o botao de recolher a sidebar como primeiro item da barra e nao expoe ordem para inserir antes dele.
- "Atualizar dados" permanece na direita com o simbolo de duas setas em circulo (sync), claramente distinto do desfazer; dica simples "Atualizar dados"; o clique direito "Reler todas as fontes" segue no mesmo botao.
- O "+" nao executa mais acao ao ser clicado: abre o menu com os nove tipos de grafico (Mapa de calor, Linha, Barras, ...), e cada item cria o painel daquele tipo. O submenu "Reabrir" (paineis fechados) segue dentro do mesmo menu.
- As dicas de mouse ficaram simples em toda a barra; nada mais mudou (menu Grafico do sistema intacto, com Redesenhar).

## Verificacao

- 321 testes (23 suites) passando, incluindo desfazerERefazerComNovaAcaoInvalidaRefazer (desfazer restaura, refazer reaplica, nova acao limpa o refazer).
- SwiftLint sem violacao nova em relacao ao baseline.
- Validacao ao vivo na janela real do app 0.59 por arvore de acessibilidade e captura: ordem Desfazer, Refazer (desabilitados ate haver acao), Atualizar, Paineis e Novo painel (+); smoke test de empacotamento; instalacao em /Applications.
