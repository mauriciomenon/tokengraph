# Validacao 0.53.0 (build 48)

Rodada de layout pedida pelo usuario: a faixa de pesquisa personalizada (De e Ate) da barra lateral ficou recolhida.

## O que mudou

- A secao Periodo exibe por padrao somente duas linhas: o menu de preset (Ultimas 24 h, Hoje, ...) e a linha de status com o intervalo (ex.: "25/09/26, 19:38 -> 26/09/26, 19:38").
- De e Ate so aparecem quando o preset e "Personalizado", o unico caso em que sao editaveis; antes ficavam permanentemente visiveis, desativados e esmaecidos nos demais presets. Trocar para qualquer outro preset recolhe de novo. Nenhum estado persistido: toda abertura nasce recolhida.
- Nenhuma outra alteracao: fontes, textos, ordem dos presets, agregacoes e persistencia do periodo (0.50) intocadas.

## Verificacao

- 316 testes (22 suites) passando; SwiftLint sem violacao nova em relacao ao baseline.
- Validacao ao vivo na janela real do app 0.53 por arvore de acessibilidade: com preset "Ultimas 24 h" a secao mostra Preset e a linha de status (sem De/Ate); ao escolher "Personalizado" as duas linhas de data aparecem e voltam a sumir ao trocar o preset.
- Empacotamento com smoke test de abertura e instalacao em /Applications.
