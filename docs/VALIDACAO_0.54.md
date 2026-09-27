# Validacao 0.54.0 (build 49)

Rodada pedida pelo usuario: seletor de MODELOS na barra lateral, igual ao seletor de ferramentas, com todos os modelos marcados por padrao.

## O que foi implementado

- Secao "Modelos" na barra lateral, logo abaixo de "Ferramentas neste Mac", com o mesmo formato: seletor "Ordenar" e linhas com interruptor na cor do modelo, duas faixas (nome + TOTAL em cima; eventos a esquerda e IN/OUT a direita embaixo, no layout da 0.52), seis linhas visiveis antes de "Mais N com consumo" e "Recolher".
- Ordenar tem duas opcoes: "Por uso no periodo" (padrao, TOTAL descrescente) e "Alfabetico". Nao existe "Personalizada" no seletor de modelos.
- Todos os modelos nascem LIGADOS. Desligar um modelo o oculta dos quatro paineis de modelo, do TOTAL que serve de denominador aos percentuais e dos "Mais usados"/"Uso recente" do mapa de calor; variantes de esforco (ex.: swe-2-high) somam no modelo base e saem junto. Modelos fixados desligados tambem saem (desligar vence).
- O modelo desligado continua na lista, apagado, para religar com um clique; a escolha e gravada nas preferencias e o botao Desfazer reverte.
- Desligar uma FERRAMENTA tira dela tambem os modelos na lista (a lista espelha o dado que os graficos veem).

## Sobre a pergunta do usuario (o que "Personalizada" faz)

- No seletor de FERRAMENTAS, "Personalizada" usa a ordem manual montada em Configuracoes > Ordem das ferramentas (setas para subir/descer cada ferramenta). No seletor de modelos a opcao nao existe por decisao do pedido (so Por uso e Alfabetico).

## Verificacao

- 320 testes (23 suites) passando; novos testes em `SeletorModelosTests`:
  - modelos nascem ligados e os graficos os incluem;
  - desligar tira o modelo (e variantes) de modelBars, do total base e dos insights do heatmap, a lista continua trazendo-o, e o undo restaura;
  - inventario por modelo soma variantes com contagem de eventos e IN/OUT, e ferramenta desligada a remove da lista;
  - ordem por uso (padrao) e alfabetica.
- Defaults de decodificacao para settings antigos (disabledModels vazio, modelSort por uso).
- SwiftLint sem violacao nova; empacotamento com smoke test e instalacao em /Applications.
