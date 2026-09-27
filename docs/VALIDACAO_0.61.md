# Validacao 0.61.0 (build 56)

Pedido do usuario: remover "Personalizada" das opcoes de ordenacao das ferramentas.

## O que mudou

- O seletor "Ordenar" das ferramentas na barra lateral passou a oferecer apenas "Total" e "Alfabetico", igual ao de Modelos.
- As Configuracoes (Ordem das ferramentas) oferecem os mesmos dois modos e perderam o bloco de ordem manual com setas, que so servia a opcao removida.
- Preferencias gravadas com "Personalizada" migram para "Total" na leitura das configuracoes.
- O caso .custom permanece no nucleo (ToolSortMode/ToolOrder e customToolOrder persistido) sem entrada na interface: a porta fica aberta caso a opcao volte.

## Verificacao

- 322 testes (23 suites) passando, com teste novo: settings gravados com "custom" decodificam como "usage".
- SwiftLint sem violacao nova em relacao ao baseline.
- Empacotamento com smoke test de abertura e instalacao em /Applications.
