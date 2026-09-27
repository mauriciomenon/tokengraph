# Validacao 0.57.0 (build 52)

Pedido do usuario: inserir, do lado direito, a opcao de selecionar o numero exibido de 0 ao total nos DOIS seletores da barra lateral (Ferramentas e Modelos).

## O que mudou

- A linha do botao "Mais N com consumo" / "Recolher" ganhou, a direita, um seletor numerico da quantidade de linhas exibidas, de 0 ate o total da lista.
- Escolher um numero volta ao modo compacto exibindo exatamente aquela quantidade (0 esconde a lista; o botao "Mais N com consumo" mostra quanto falta e expande tudo; "Recolher" volta a quantidade escolhida).
- O valor inicia em 6 (padrao anterior) e vale por sessao; sem persistencia (nao foi pedida).
- Estrutura: Ferramentas e Modelos (e o rodape compartilhado SidebarListFooter) sairam de SidebarView.swift para SidebarSections.swift, mantendo o limite de 400 linhas por arquivo.

## Verificacao

- 320 testes (23 suites) passando; SwiftLint sem violacao nova em relacao ao baseline.
- Validacao ao vivo na janela real do app 0.57 por arvore de acessibilidade: rodape com "Mais N com consumo" a esquerda e o seletor numerico a direita nas duas secoes; escolher 2 exibe duas linhas, escolher o total exibe todas.
- Empacotamento com smoke test de abertura e instalacao em /Applications.
