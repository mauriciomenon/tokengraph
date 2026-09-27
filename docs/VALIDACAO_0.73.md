# Validacao 0.73.0 (build 74)

Correcao do algoritmo de cores por modelo, apos novo print do usuario com duas cores iguais lado a lado.

## Causa

- O resolvedor antigo usava tabela de 12 tons, conferia apenas os 3 vizinhos anteriores e o desempate por sal voltava sempre as mesmas 12 cores. Com 30+ modelos no catalogo do usuario, a repeticao era matematicamente garantida (pombal), e qualquer modelo que saida da janela de 3 podia repetir uma cor anterior (o caso do claude-opus-5-5).

## Correcao

- Atribuicao global: cada cor nova e escolhida maximizando a distancia minima a TODAS as ja atribuidas na lista, entre uma escada deterministica de variantes HSL do tom natural do modelo (luz e matiz do proprio nome). Cores exatamente iguais sao descartadas; a familia de matiz do modelo e preservada quando ha espaco.

## Verificacao

- 335 testes (25 suites) passando; novo teste com 24 nomes reais do usuario: nenhuma cor repetida, distancia minima global >= 40 e determinismo entre chamadas. Testes anteriores de vizinhanca (>= 70) seguem valendo.
- Verificado ao vivo por captura: painel Barras verticais por modelo com 12 modelos em 12 cores distintas (a dupla colidente desapareceu).
- SwiftLint sem violacao nova; empacotamento com smoke test e instalacao em /Applications.
