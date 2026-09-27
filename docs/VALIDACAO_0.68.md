# Validacao 0.68.0 (build 64)

Correcao do recuo das legendas manuais dos graficos verticais.

## O que mudou

- As legendas de "Barras verticais por modelo" e "Barras verticais por ferramenta" comecam alinhadas com o zero do eixo Y (mesmo recuo de 48 pt usado pelas legendas automaticas desde a 0.64). Na 0.67 elas tinham perdido o recuo porque a unificacao de cores tocou so no conteudo dos chips, e essas legendas manuais nao usam o ChartZeroLegend.

## Verificacao

- 326 testes (23 suites) passando; SwiftLint sem violacao nova em relacao ao baseline.
- Validacao ao vivo por captura da janela real: legenda do vertical com o primeiro item sob a coluna do zero, coerente com os demais graficos.
- Empacotamento com smoke test de abertura e instalacao em /Applications.
