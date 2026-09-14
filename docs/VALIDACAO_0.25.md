# Validacao 0.25

07/09/2026, versao 0.25.0, build 16, branch dev. Execucao macOS 27 beta arm64.

## Solicitacao original e status

Zerar erros SwiftLint, finalizar verificacao de desempenho neste ambiente, ignorar Intel, atualizar README/documentos, retirar conversas e configuracoes locais de IA do Git preservando disco, corrigir gitignore e verificar GitHub/GitLab.

- Entregue: SwiftLint estrito com zero erros e zero avisos. Baseline tinha 401 ocorrencias no codigo do projeto, incluindo 26 erros, alem de ocorrencias em arquivos gerados.
- Entregue: gargalo do cache do heatmap corrigido e medido; ensaio de 1.000 ciclos e amostragem de memoria concluidos.
- Parcial: ausencia de vazamentos no processo GUI nao demonstrada. leaks aponta ciclos de componentes do sistema, com inspecao restrita neste macOS beta. O achado permanece explicito no backlog.
- Entregue: README, CHANGELOG, HANDOFF e backlog atualizados; versao antiga e link para arquivo agora local corrigidos.
- Entregue: nenhuma conversa exportada rastreada encontrada. AGENTS.md retirado somente do indice, preservado localmente. Pastas de assistentes e ambientes ignoradas; nenhum arquivo local apagado, nenhum historico reescrito.
- Entregue: GitHub e GitLab consultados via SSH. GitHub possui dev; GitLab possui master e nao possui dev. Nao foi criada branch ou aplicado merge.
- Ignorado por pedido: execucao/build Intel nesta rodada.

## Implementacao e impacto

- `.swiftlint.yml`: inclui Sources, Tests, Scripts e Package.swift; exclui .build/build. Nenhuma regra desativada, limite aumentado ou baseline usado para ocultar erros.
- Arquivos Swift: formatacao, nomes explicitos, resultados nomeados e divisao por responsabilidade. Agregacoes temporais, de modelos, eixos e heatmap foram separadas. UsageStore conserva estado observado, com extensoes de paineis, agregacoes memoizadas e leitura assincrona.
- TokenTotals, HeatmapResult e UsageLoadResult substituem tuplas extensas. ToolID.piCLI mantem rawValue `pi`, preservando cache e configuracoes anteriores.
- Leitores Zcode/OpenCode e fluxo de refresh foram divididos em etapas de leitura, normalizacao e preservacao. Guardas de reentrancia, TTL Cursor, intervalos Codex e tratamentos de falha permanecem cobertos pelos testes.
- GUI dividida em arquivos de graficos e suporte; controles, cores, avisos recolhidos e semana inicial preservados.
- Cache do heatmap: horas efetivas por coluna substituem capacidade bruta na chave. No modo diario a chave independe de largura. Mudancas de eventos ou ferramentas continuam invalidando resultados.
- `.gitignore`, manifesto e version.env tiveram copias timestamp em /tmp. AGENTS.md permanece no disco e ignorado.

## Desempenho e memoria

Ensaio release, 500.000 eventos sinteticos, periodo fixo de sete dias, seis repeticoes e capacidades 42...83. Binaries anterior e novo executados neste Mac; dados nao dependem dos historicos reais.

| Medida | Antes | Depois |
|---|---:|---:|
| Mediana para percorrer 42 larguras equivalentes | 0,70472 s | 0,01894 s |
| Intervalo observado | 0,69802...0,70899 s | 0,01700...0,02397 s |
| Soma de verificacao | 254016000 | 254016000 |

Reducao aproximada de 37,2 vezes no ensaio especifico. Cada grupo equivalente reutiliza uma grade em vez de armazenar 42 copias. Isso nao representa ganho de 37 vezes para todos os graficos ou para a leitura de disco.

- Ensaio geral de agregacoes manteve a mesma soma de verificacao, 968105627. Passagens frias ficaram aproximadamente entre 0,16 e 0,18 s; consultas memoizadas, na ordem de dezenas de microssegundos. Pequenas variacoes entre execucoes nao sustentam conclusao de ganho geral.
- 1.000 ciclos concluidos em 88,77 s, alternando invalidacao e reutilizacao. Nas nove amostras finais de RSS, 160.928...162.464 KiB, sem crescimento continuo; pico de footprint informado pelo processo: 157.418.264 bytes. Ensaio limitado, nao prova ausencia absoluta de retencao.
- GUI acompanhada por 37 amostras ao longo de tres minutos: RSS 515.664...621.840 KiB, retornando aproximadamente a 540 MiB. Houve troca de periodo durante o ensaio. Dados reais e selecao diferem da sessao anterior; nao usar estes valores como comparacao controlada de memoria entre versoes.
- leaks: 35.872 bytes na primeira coleta e 48.592 apos interacoes, com ciclos NSXPCConnection/AppKit. O processo possui restricoes de inspecao. Nenhuma correcao especulativa ou remocao de acessibilidade foi aplicada para ocultar o resultado.
- Logs locais: /tmp/tg25-resize-before.log, /tmp/tg25-resize-after.log, /tmp/tg25-benchmark-before.log, /tmp/tg25-benchmark-after.log, /tmp/tg25-stress.log, /tmp/tg25-stress-memory.log, /tmp/tg25-app-after-memory.log e /tmp/tg25-app-after-leaks-end.log.

## Testes, analise e evidencia visual

- 220 testes em 14 suites passaram. Tres novos testes verificam reutilizacao de buffers do heatmap, mudanca de plano e invalidacao por eventos/selecao. Os 217 testes anteriores foram preservados.
- Build release arm64 e verificacao codesign --verify --deep --strict passaram. Intel nao foi executado.
- SwiftLint estrito: zero ocorrencias em 61 arquivos. ShellCheck passou. Semgrep: 105 regras, zero achados, parsing parcial de macros de testes (98,3% na rodada ampla); nao contar linhas nao analisadas como aprovadas.
- detect-secrets e TruffleHog sem achados no escopo. Gitleaks passou no diff preparado antes do commit.
- Revisao independente com CodeRabbit e triagem nao encontrou regressao acionavel. Os apontamentos descartados eram preexistentes, de estilo ou sem caminho de falha demonstrado.
- App abriu em 0.25.0 com semana e avisos recolhidos. Troca para mes e retorno a semana verificados, preservando faixas do heatmap, totais e graficos. Captura: /tmp/tokengraph-025-final.jpg.
- A primeira tentativa SwiftLint sem DEVELOPER_DIR falhou ao carregar SourceKit; usar Xcode-beta resolveu. Falhas intermediarias de compilacao por tipos/access modifiers foram corrigidas antes do resultado final. Tentativas de automacao com ID invalido nao foram contadas como sucesso.
- Ferramentas especificas de Python, Java, QML, C/C++ e PowerShell nao se aplicam ao patch Swift; nao foram contabilizadas como executadas.

## Repositorios e limites

GitHub e GitLab acessiveis por SSH. Na verificacao inicial, GitHub/dev estava em 7c959db; master de ambos em c5302e8. GitLab/dev ausente. Nenhum merge, PR, nova branch ou reescrita de historico faz parte da entrega. O commit da rodada sera enviado a github/dev e comparado com a referencia remota.

Capturas, perfis, conversas e configuracoes locais permanecem fora do commit. O historico antigo de AGENTS.md permanece; remove-lo retroativamente exigiria reescrever historico e nao foi solicitado.

## Proxima atividade

Rodada de codigo encerrada apos commit e verificacao remota. Acompanhamento externo: confirmar os ciclos de componentes do sistema quando houver macOS estavel disponivel. Publicar dev no GitLab exige pedido explicito para criar essa referencia remota.
