# Validacao 0.63.0 (build 58)

Rodada de ajustes confirmados item a item com o usuario (AskUserQuestion) apos a critica de textos esquecidos e do titulo encostado no par desfazer/refazer.

## O que mudou

- Titulo "TokenGraph" centralizado na barra de ferramentas (placement .principal); o botao de recolher a barra lateral permanece na sua posicao e o par Desfazer/Refazer continua na esquerda, agora longe do titulo.
- Botao de expansao das duas listas da sidebar: "Mais N" (era "Mais N com consumo"); "Recolher" segue como estava.
- Avisos de lista vazia encurtados: "Nenhuma ferramenta." e "Nenhum modelo." (eram "... com consumo neste periodo").
- Dicas "Mostra as demais ferramentas/modelos com consumo no periodo" NAO mudaram (usuario marcou apenas os avisos de lista vazia).

## Verificacao

- 324 testes (23 suites) passando; SwiftLint sem violacao nova (a divisao anterior de ModelCharts resolveu uma antiga).
- Validacao ao vivo na janela real: titulo centralizado, par Desfazer/Refazer na esquerda, recolher intacto, rodapes com "Mais N" e "Visivel: N".
- Empacotamento com smoke test de abertura e instalacao em /Applications.
