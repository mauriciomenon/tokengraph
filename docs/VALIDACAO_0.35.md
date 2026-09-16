# Validacao 0.35

16/09/2026. TokenGraph 0.35.0, build 27, branch dev. macOS 27 beta arm64, UID 501.

## Solicitacao original

Duas ordens: tirar de vez do menu da esquerda as ferramentas que ficavam esmaecidas (instaladas sem uso), deixando essas somente na janela de ferramentas; e criar um grafico igual ao Tokens por ferramenta, mas por modelos.

## Sidebar

- sidebarTools e a unica fonte do menu da esquerda: instaladas e com consumo no periodo. Instaladas sem uso (Agy, CCSwitch, Claude Code, CodeWhale, Copilot e afins) saem da sidebar e continuam na janela Ferramentas, com o mesmo tratamento de antes.
- O seletor de chips dos paineis (selectableTools) passou a exigir consumo no periodo; historico sem programa instalado mas com consumo continua selecionavel.
- Contador do botao de expansao diz "Mais N com consumo" e a mensagem de vazia e "Nenhuma ferramenta com consumo neste periodo."
- Verificado na interface real: sidebar compacta com 4 linhas e "Mais 4 com consumo"; nenhuma linha esmaecida sem uso; badge de indicadores mostra "Detalhes, 10".

## Tokens por modelo

- Novo ChartKind stackedModels, titulo "Tokens por modelo": barras empilhadas por dia com um segmento por modelo de topo e serie "Outros" com o resto do dia, para a barra fechar com o TOTAL do periodo.
- Mesma forma do Tokens por ferramenta: banner IN/OUT/TOTAL, eixo X por dia com dominio do periodo, dominio Y 0...max*1.1, toggle Log por painel, legenda embaixo, hover com RuleMark e cartao por dia listando modelos em ordem decrescente com TOTAL.
- Cores seguem os graficos de modelo (paleta neutra do Charts), conforme a regra de modelos do handoff. Limite de modelos vem de Settings.
- Disponivel no botao Adicionar, no menu Grafico ("Novo tokens por modelo") e no layout padrao de instalacoes novas.
- Verificado na interface real: painel criado pelo botao, titulo, banner, Tipo = Tokens por modelo, controles e eixo de dias presentes, com dados reais (2.8B no periodo).

## Testes

281 em 17 suites: sidebar so com consumo, seletor exigindo consumo, novo tipo no conjunto e no layout padrao. Smoke test de abertura aprovado no empacotamento; interface conferida por arvore de acessibilidade com o app em execucao.

## Limites

- A serie "Outros" cobre modelos fora do corte e tokens sem modelo identificado; nao ha seletor de modelo individual no painel.
- Ferramentas instaladas sem uso reaparecem na sidebar no dia em que passarem a ter consumo no periodo.
