# Validacao 0.23

07/09/2026, versao 0.23.0, build 14, branch dev.

## Pedido e status

Corrigir desperdicio de espaco, empilhamento de caminhos, rotulos repetidos e abas altas nas configuracoes. Usar skills de interfaces e procurar problemas similares.

- Entregue: navegacao segmentada baixa, titulo unico Configuracoes, deteccao em colunas e duas linhas para ferramenta com um programa e um diretorio.
- Entregue: sidebar compacta em duas linhas; legenda redundante removida; altura do seletor proporcional ao conteudo; margens acumuladas reduzidas.
- Entregue: auditoria independente de SidebarView, PanelCard e ContentView. Editores de datas desabilitados foram identificados como oportunidade, mas mantidos para preservar os controles atuais nesta correcao visual.
- Parcial: teste de largura minima. A automacao falhou ao redimensionar Settings e depois ao consultar a janela; reiniciar o app recuperou a consulta, mas a tentativa de redimensionar o painel principal nao apresentou mudanca verificavel. Nao contar tentativas como testes aprovados.
- Nenhum pedido ignorado. Nao foram alterados contadores, filtros, leitores, defaults, settings persistidos ou historicos.

## Skills, implementacao e impacto

- swiftui-expert-skill: referencias de APIs, layout e janelas macOS. baseline-ui: hierarquia, espacamento, primitivas acessiveis e ausencia de efeitos decorativos. Regras de React/Tailwind nao se aplicam ao produto SwiftUI.
- SettingsViews.swift: Picker segmentado nativo com Geral/Deteccao, titulo unico, Grid com Programa/Dados e caminhos ao lado; texto completo selecionavel com quebra de linha. Explicacao extensa movida para ajuda. Limites flexiveis de tamanho, minimo 640 x 460 pt.
- TokenGraphApp.swift: politica contentMinSize para Settings. Base na [documentacao Apple](https://developer.apple.com/documentation/swiftui/windowresizability). O efeito do redimensionamento nao foi confirmado pela automacao neste ambiente.
- SidebarView.swift: primeira linha com ferramenta/TOTAL, segunda com IN/OUT. Nome nao repetido, mesma origem periodInventoryByTool e ajuda com eventos em disco.
- ToolPicker.swift: altura depende do numero de ferramentas, largura e linhas; limite de 300 pt preserva rolagem. Na captura larga, 19 instaladas ocupam tres linhas e 148 pt de grade em vez de 300 pt.
- ContentView.swift: margem externa e intervalo entre paineis de 12 pt, eliminando parte do espacamento acumulado. Celulas do heatmap continuam fixas.
- version.env: incremento para 0.23.0/14 com backup timestamp em /tmp. README, CHANGELOG, HANDOFF e backlog atualizados.

## Evidencias

- Claude Code passou do bloco com titulo, dois subtitulos e dois caminhos empilhados para duas linhas alinhadas. Captura: /tmp/tokengraph-023-deteccao.jpg.
- Cabecalho Configuracoes com seletor baixo, sem icone ausente em caixa alta nem repeticao Deteccao no titulo.
- Sidebar com nome completo de Oh My Pi / OMP, TOTAL alinhado a direita e IN/OUT abaixo. Captura: /tmp/tokengraph-023-paineis.jpg.
- Seletor com 19 instaladas em tres linhas, sem grande area vazia abaixo. Captura: /tmp/tokengraph-023-seletor.jpg.
- Caminhos de programas e dados continuam completos na arvore de acessibilidade. Os dois niveis do seletor e escolhas do usuario permanecem preservados.

## Validacao tecnica e limites

- 217 testes em 13 suites passaram com DEVELOPER_DIR apontando para Xcode-beta e swift test --build-system native. A primeira chamada usando Command Line Tools falhou por plugin SwiftUIMacros ausente; nao foi contada como sucesso.
- Builds release arm64/x86_64 passaram depois dos ajustes finais. lipo confirmou bundle universal; codesign --verify --deep --strict passou.
- Semgrep: 105 regras nos quatro arquivos visuais, parsing 100%, zero achados; cena do app examinada separadamente. TruffleHog e detect-secrets sem achados; Gitleaks no diff preparado, ShellCheck e git diff --check executados.
- SwiftLint continua com divida preexistente, incluindo nomes x/y, tamanho e estilo; nao esta limpo. Ferramentas Python, Java, QML e PowerShell nao se aplicam a este patch Swift e nao foram contabilizadas como executadas.
- Nao foram adicionados testes que apenas espelham o layout; a regressao existente e as capturas cobrem a mudanca reversivel de apresentacao.
- Durante a falha de automacao, sample de dois segundos encontrou a thread principal aguardando eventos em todas as amostras, CPU 0%, footprint 298,0 MiB e pico 605,8 MiB. Isso nao prova ausencia de bloqueios fora da amostra nem e comparacao controlada de desempenho.
- Logs em /tmp/tg23-tests-final.log, /tmp/tg23-package-final.log, /tmp/tg23-semgrep.log, /tmp/tg23-ui-sample.log. Capturas e dados locais ficam fora do commit.

## Proxima atividade

Concluir a verificacao da largura minima quando a automacao de janela estiver funcional. Pendencias anteriores de perfil prolongado e execucao Intel continuam no backlog.
