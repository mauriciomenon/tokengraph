# Validacao 0.58.0 (build 53)

Padronizacao dos seletores "Ordenar" da barra lateral e explicacao da opcao Personalizada, conforme pedido do usuario.

## O que mudou

- Nos DOIS seletores (Ferramentas e Modelos), as opcoes de ordenacao se chamam "Total" e "Alfabetico" (antes: "Total do periodo"/"Por uso no periodo" e "Alfabetica").
- "Personalizada" continua disponivel SOMENTE no seletor de Ferramentas (mantida a pedido, ate o usuario decidir); o seletor de Modelos segue com apenas Total e Alfabetico.
- A dica de mouse do Ordenar de Ferramentas explica as tres opcoes: Total (mais tokens primeiro no periodo), Alfabetico (de A a Z) e Personalizada (usa a ordem manual montada em Configuracoes > Ordem das ferramentas, com as setas para subir ou descer cada ferramenta). A dica de Modelos explica as duas.
- As Configuracoes (Ordem das ferramentas) continuam com os rotulos anteriores; se o usuario quiser, alinhamos depois.

## Verificacao

- 320 testes (23 suites) passando; SwiftLint sem violacao nova em relacao ao baseline.
- Validacao ao vivo na janela real do app 0.58 por arvore de acessibilidade: Ordenar de Ferramentas com Total/Alfabetico/Personalizada (Personalizada selecionavel e explicada no help) e Ordenar de Modelos com Total/Alfabetico.
- Empacotamento com smoke test de abertura e instalacao em /Applications.
