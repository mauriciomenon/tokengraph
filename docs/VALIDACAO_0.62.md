# Validacao 0.62.0 (build 57)

Rodada confirmada com o usuario via perguntas antes de implementar: rotulos curtos na grade "Adicionar", novo grafico vertical por ferramenta e titulos com a dimensao ferramenta descrita.

## Decisoes confirmadas pelo usuario

- Mapeamento das abreviacoes correto (tabela apresentada); nada foi perdido: os 9 graficos existentes continuam e entra 1 novo.
- Empilhado renomeia: o antigo "Barras" vira "Barras por ferramenta" e o empilhado passa a "Empilhado por ferramenta", evitando dois graficos com o mesmo nome.
- Ordem da grade segue a lista do usuario, com o novo botao na celula vazia da linha 4.

## O que foi implementado

- Grade "Adicionar" em 5x2 com rotulos curtos (ChartKind.shortTitle): Heatmap, Modelo (B.v.) / Token (mod.), Ferramenta (B) / Acumulado, Modelo (B) / Ferramenta (B.v.), Linha (mod.) / Linha (F.), Barras (F.). Mouse over com o nome completo. Sem botao largo (10 itens fecham a grade).
- Novo painel "Barras verticais por ferramenta" (ChartKind.toolsVertical): coluna por ferramenta em ordem de uso, cor por ferramenta, valor em chip no topo, toggle Log (ligado por padrao, como no vertical por modelo), legenda manual; sem corte de 1% nem limite de modelos (ferramentas sao poucas). Disponivel no "+", no menu Grafico e na grade.
- Titulos: .line = "Linha por ferramenta", .bar = "Barras por ferramenta", .stackedTools = "Empilhado por ferramenta". Painel empilhado novo continua com titulo padrao "Tokens por ferramenta" (nome historico). Layouts gravados migram no carregamento: paineis com os titulos padrao antigos ("Linha", "Barras", "Barras por ferramenta") recebem os novos; titulos personalizados nao sao tocados.

## Verificacao

- 324 testes (23 suites) passando, incluindo metadados dos tipos (10 casos, rotulos e titulos) e a migracao de titulos antigos preservando titulos personalizados ("Minha linha").
- SwiftLint sem violacao nova em relacao ao baseline (a divisao de ModelCharts em VerticalCharts.swift inclusive resolveu uma violacao antiga de tamanho de arquivo).
- Empacotamento com smoke test de abertura e instalacao em /Applications; validacao ao vivo da grade e do novo painel.
