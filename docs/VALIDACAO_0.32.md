# Validacao 0.32

16/09/2026. TokenGraph 0.32.0, build 23, branch dev. macOS 27 beta arm64, UID 501.

## Solicitacao original

Analisar profundamente a logica de paineis e deixar os layouts de graficos consistentes entre sessoes do app, inclusive os paineis que foram retirados.

## Diagnostico

- Panels, closedPanels e userChangedPanels viviam so em memoria: nada ia para o settings.json nem para o cache de uso.
- Todo lancamento re-semeava ChartPanel.defaultLayout; paineis fechados ou removidos voltavam e titulo, tipo, cores, log, ordem, colapso e escalas customizadas se perdiam ao reiniciar.
- A protecao do 0.29 (userChangedPanels) valia apenas dentro da mesma sessao; o teste panelEditsSurviveBootstrap passava por reusar a mesma instancia.

## Entregue

- PanelLayout (panels, closedPanels, knownAvailableTools) agora persiste em AppSettings com chave opcional retrocompativel: settings antigos decodificam sem a chave e a ausencia significa layout padrao, que continua semeado a cada sessao.
- O init do UsageStore restaura o layout salvo antes de qualquer semeadura, marca userChangedPanels e didSeedPanels e impede que o bootstrap ressuscite painel retirado.
- Toda mutacao de layout persiste para a proxima sessao: editPanel, addPanel, closePanel, reopenPanel, removePanel, replacePanels, setToolsOnAllPanels, setPanelsCollapsed e undo (que antes gravava settings sem layout).
- Ferramentas novas continuam entrando nos paineis restaurados: knownAvailableTools viaja no layout, preservando a semantica de newcomers sem reabrir tudo.
- Testes: painel retirado nao volta na sessao seguinte (com bootstrap completo), ausencia de layout semeia padrao, undo grava layout restaurado e ferramenta nova entra nos paineis restaurados. 266 testes em 15 suites.

## Limites

- O layout persiste no settings.json da maquina; nao ha sincronizacao entre maquinas.
- Paineis referenciando ferramentas removidas do enum em versoes futuras decodificam com o conjunto ignorado, mantendo o restante do painel.
