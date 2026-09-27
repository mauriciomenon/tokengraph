# Validacao 0.52.0 (build 47)

Rodada de layout pedida pelo usuario para as linhas de ferramenta da barra lateral (Ferramentas neste Mac).

## O que mudou

- Cada linha passou de tres faixas para duas: nome da ferramenta e TOTAL na faixa de cima (como ja era); na faixa de baixo, o numero de eventos fica encostado a esquerda e IN/OUT colados a direita, na mesma linha.
- Nenhuma outra alteracao: fontes (subheadline/caption), monospacedDigit, cores, espacamentos, opacidade e tooltips permanecem identicos ao pedido.
- O espaco ganho foi convertido em mais ferramentas visiveis: o estado compacto mostra seis linhas antes do botao "Mais N com consumo" (eram quatro; quatro linhas de tres faixas ocupam o mesmo que seis de duas), e o contador do botao passou a subtrair seis.

## Verificacao

- 316 testes (22 suites) passando; mudanca exclusivamente de layout SwiftUI, sem alteracao de agregacao, ordenacao ou persistencia.
- Validacao ao vivo na janela real do app 0.52 via arvore de acessibilidade: linha com nome/TOTAL na primeira faixa e "eventos" a esquerda com IN/OUT a direita na segunda, seis ferramentas visiveis e botao "Mais N com consumo" consistente com a lista do periodo.
- SwiftLint sem violacao nova em relacao ao baseline. Empacotamento com smoke test e instalacao em /Applications.
