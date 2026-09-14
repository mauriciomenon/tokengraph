# Validacao 0.24

07/09/2026, versao 0.24.0, build 15, branch dev.

## Solicitacao e status

Finalizar os ajustes visuais da rodada anterior e tornar Avisos menos verboso e mais discreto.

- Entregue: Avisos recolhidos por padrao, com contagem. Expandir mostra fontes; expandir uma fonte mostra seu texto completo selecionavel. Falhas de leitura mantem identificacao propria.
- Entregue: verificacao de layout estreito/largo, caminhos longos e seletores expandidos usando views SwiftUI reais em NSHostingView.
- Entregue: botoes longos em duas linhas e fundo opaco no seletor expandido, com camada compacta oculta para desenho, cliques e acessibilidade.
- Nenhum pedido ignorado. Arraste real de janela pelo sistema nao foi validado: tentativas anteriores de automacao nao alteraram a largura ou falharam. O ensaio nativo valida disposicao nas larguras definidas, nao o gesto do sistema.

## Impacto

SidebarView.swift altera apresentacao dos avisos e quebra dos titulos. ToolPicker.swift altera visibilidade da camada compacta e fundo expandido. Contadores, filtros, leitores e persistencia permanecem com a mesma implementacao. version.env atualizado com backup timestamp em /tmp. README, CHANGELOG, HANDOFF e backlog registram o fechamento.

## Evidencia visual

- App final: Avisos 9 recolhido; abrir revelou nove fontes; abrir Codex mostrou a divergencia completa informada pela fonte. Recolhimento confirmado pela acessibilidade. Captura /tmp/tokengraph-024-avisos.jpg.
- Settings em 640 e 900 pt: caminhos longos completos, incluindo Cursor state.vscdb; Claude com programa e dados em duas linhas. Capturas /tmp/tg-final-settings-640-long.png e /tmp/tg-final-settings-900-long.png.
- Sidebar em 300 pt: titulos completos em duas linhas; Avisos em uma linha. Captura /tmp/tg-final-sidebar-all.png.
- Seletor em 640/1120 pt e paineis em 1100/1600 pt: colunas adaptadas, rolagem e controles legiveis. Capturas /tmp/tg-final-picker-640-all.png, /tmp/tg-final-main-1100-all.png e /tmp/tg-final-main-1600-all.png.
- Harness temporario injeta settings e eventos sinteticos, sem ler settings reais. Copias das views alteram apenas estado inicial de expansao e removem bootstrap do ensaio. Views restantes compiladas diretamente do projeto. Janela de teste fora da tela; dimensoes reais registradas. Capturas e harness ficam fora do commit.

## Validacao tecnica e limites

- 217 testes em 13 suites passaram. Builds finais release arm64 e x86_64 passaram. Mudancas finais de apresentacao verificadas no build e nas capturas.
- Semgrep: 105 regras em dois arquivos, parsing 100%, zero achados. detect-secrets e TruffleHog sem achados. Bundle universal confirmado por lipo; codesign --verify --deep --strict passou.
- Logs: /tmp/tg24-tests.log, /tmp/tg24-package-final.log, /tmp/tg-layout-fixture-run-all.log.
- SwiftLint tem avisos preexistentes; nao esta limpo. ShellCheck passou. Ferramentas Python, QML, Java e PowerShell nao se aplicam ao patch Swift.
- Perfil prolongado de memoria, macOS estavel e execucao Intel permanecem no backlog anterior. Nao se afirma ausencia absoluta de regressao ou vazamentos.

## Proxima atividade

Retomar o perfil prolongado de memoria em macOS estavel, conforme backlog; o escopo visual desta rodada esta implementado e validado nas larguras descritas.
