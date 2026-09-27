# Validacao 0.55.0 (build 50)

Rodada de acabamento da barra de ferramentas, pedida pelo usuario: padronizar tamanhos, deixar mais discreto e redistribuir funcoes.

## O que mudou

- "Redesenhar" saiu da barra de ferramentas; segue disponivel no menu Grafico da barra do sistema (onde ja existia). O estado interno de redesenho foi preservado.
- "Atualizar dados" virou um simbolo de atualizacao (seta circular) com dica ao passar o mouse explicando o que faz; o clique direito "Reler todas as fontes" continuou no mesmo botao. Durante a leitura, o simbolo continua sendo substituido pelo progresso.
- O menu "Paineis" ficou com apenas duas opcoes: Recolher todos e Expandir todos.
- "Novo painel" virou o botao "+" da barra: o clique simples adiciona um painel novo e o clique e segure (ou a seta do menu) abre a lista de paineis fechados para reabrir, movida do menu "Paineis". A dica ao passar o mouse explica as duas acoes. O destaque azul em bold saiu, deixando a barra uniforme.

## Verificacao

- 320 testes (23 suites) passando; SwiftLint sem violacao nova em relacao ao baseline.
- Validacao ao vivo na janela real do app 0.55 por arvore de acessibilidade: barra com Desfazer, Atualizar dados (icone), Paineis (menu Recolher/Expandir) e Novo painel (+); sem botao Redesenhar.
- Empacotamento com smoke test de abertura e instalacao em /Applications.
