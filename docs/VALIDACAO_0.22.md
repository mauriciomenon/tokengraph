# Validacao 0.22

Rodada de 07/09/2026, versao 0.22.0, build 13, branch dev.

## Solicitacao original e status

Continuar o perfil de memoria, auditar configuracoes ignoradas, esconder zerados por padrao, expandir ferramentas em dois niveis, mostrar caminhos completos em Settings, centralizar avisos, renomear a ordem personalizada e melhorar a leitura das linhas. Mudancas imediatas e simplificacao autorizadas.

| Pedido | Status | Resultado |
| --- | --- | --- |
| Configuracoes aplicadas ou removidas | Entregue | Defaults corrigidos, ordem persistida, HEX validado e controles sem efeito retirados |
| Zerados por padrao | Entregue | Default true; false explicitamente salvo continua respeitado |
| Mais ferramentas em dois niveis | Entregue | Instaladas primeiro, catalogo depois; numero considera somente instaladas recolhidas |
| Caminhos completos em nova aba | Entregue | Deteccao somente leitura, programas separados de historicos |
| Avisos e nome Personalizada | Entregue | Fonte normal, bullets, detalhes fora das linhas das ferramentas |
| Linhas esparsas | Entregue | Marcadores positivos e unidade temporal; zeros e interpolacao linear preservados |
| Continuar perfil | Parcial | RSS, footprint, CPU, releitura e pilhas coletados; Instruments nao anexou; sessao prolongada e macOS estavel pendentes |

Nenhum pedido ignorado. Nao foram alterados os leitores nem inventada distribuicao temporal para agregados de sessao.

## Impacto e auditoria de configuracoes

- ContentView.swift: descoberta e bootstrap concorrentes; pontos nos graficos de linha. SidebarView.swift, PanelCard.swift e ToolPicker.swift extraidos com os respectivos estados locais.
- UsageStore.swift e ToolDetection.swift: instalacao exige programa; disponibilidade tambem aceita historico/eventos/status. Scan compartilhado com Settings, fora da thread principal, sem executar programas nem percorrer conteudo dos historicos. Consulta locais conhecidos, nao todas as instalacoes possiveis.
- Theme.swift, Models.swift e TokenFormat.swift: defaults, layout inicial e rotulo Personalizada. SettingsViews.swift: abas, caminhos completos, HEX aplicado no Enter e versao do bundle.
- Testes ampliados em StoreIntegrity, Refresh, Aggregation e ToolDetection. version.env atualizado com backup em /tmp antes da edicao. README, CHANGELOG, HANDOFF e backlog documentam a rodada.

| Configuracao | Comportamento verificado |
| --- | --- |
| theme | Continua dirigindo cores e aparencia dos paineis, sidebar e Settings |
| collections / activeCollectionID | Paleta ativa mantida; trocar colecao limpa rascunhos HEX; valor invalido nao substitui cor |
| showPanelTools / showSidebarTools | Mantem visibilidade dos dois seletores |
| toolSort / customToolOrder | Ordenacao compartilhada; alteracao pela sidebar persiste; nome Personalizada |
| modelBarLimit | Limite 5...12, rotulo Modelos visiveis; corte de 1% preservado |
| defaultColorMode / defaultBestFit / hideZeroTools | Aplicados nos paineis iniciais e novos, sem sobrescrever ajustes dos paineis abertos |
| defaultChartKind | Define Novo painel; layout inicial com os diferentes graficos continua preservado |
| enabledTools / disabledTools | Escolhas explicitas preservadas; historico continua utilizavel sem programa instalado |
| showNotInstalled | Campo removido; substituido pelos dois niveis de expansao local |
| Cores nos paineis de modelos | Seletor sem efeito removido; paleta propria mantida e explicada |
| Cortar inicio vazio | Controle acessivel sem ligar periodo proprio; totais preservados |
| Selecao compartilhada | Permite desligar o ultimo item; novos paineis preservam selecao vazia |

O settings local foi copiado antes dos ensaios e Esconder zerados foi ligado conforme pedido. As ferramentas previamente desligadas pelo usuario continuam desligadas. Testes usam AppSettings injetado, sem ler o settings real.

## Validacao local e visual

- 217 testes passaram em 13 suites. Cobertura nova: defaults na inicializacao/bootstrap, selecao vazia, instalacao versus historico, grupos e contagens, scan injetado, caminhos/executaveis e diretorios.
- Builds release arm64 e x86_64 passaram apos o ajuste visual final. lipo confirmou ambas; codesign --verify --deep --strict passou; vtool confirmou minimo macOS 14. Execucao local arm64.
- Semgrep: 109 regras, 43 arquivos, zero achados, aproximadamente 96,3% de parsing. Gitleaks, TruffleHog e detect-secrets sem achados no escopo examinado. ShellCheck e git diff --check passaram.
- SwiftLint executado: avisos de estilo/tamanho/tuplas ainda presentes, incluindo codigo extraido; nao apresentado como limpo. Python, QML, PowerShell e Java nao se aplicam a este patch Swift e nao foram contabilizados como executados.
- Tres revisoes de subagentes e CodeRabbit concluidas. Primeira conexao CodeRabbit falhou; nova execucao concluiu e apontou serializacao desnecessaria do scan antes do bootstrap, corrigida.
- Teste visual encontrou altura zero no seletor expandido dentro do overlay. ScrollView passou a ter altura explicita de 300 pt; repeticao confirmou os dois niveis, com rolagem.
- Nesta maquina foram detectadas 19 instaladas, catalogo de 37. Sidebar compacta mostra quatro e Mais 15; seletor adapta a quantidade a largura, com Mais 13 na janela larga e Mais 17 na estreita.
- Aba Deteccao mostra Agy com dois executaveis e Aider apenas com historico, caminhos completos e texto selecionavel, sem campos editaveis.
- HEX GGGGGG mostrou erro; 4F46E5 foi reaplicado com sucesso. Corte vazio mudou o inicio da linha de 31/08 para o primeiro consumo em 01/09 sem mudar TOTAL. Preferencias de zerados conferidas depois de reiniciar.
- Janela estreita manteve controles em duas linhas e heatmap com seis faixas; colunas passaram de 4h para 8h conforme largura. Linhas continuaram renderizando os picos reais, com marcadores positivos.

Capturas privadas fora do commit: /tmp/tokengraph-022-final.jpg, /tmp/tokengraph-022-seletor.jpg, /tmp/tokengraph-022-deteccao.jpg, /tmp/tokengraph-022-estreita.jpg, /tmp/tokengraph-022-avisos.jpg e /tmp/tokengraph-022-releitura.jpg.

## Memoria e CPU

macOS 27 beta (26A5425a), app release arm64 e historicos locais crescendo durante a rodada. Footprint e RSS sao medidas diferentes; nao comparar como se fossem a mesma metrica nem como ensaio controlado contra 0.21.

- Abertura do pacote revisado: footprint 318,0 MiB, pico 528,5 MiB.
- Releitura completa terminou em 30,5 s, com interface renderizando e comando de atualizar reabilitado. Footprint posterior 361,8 MiB, pico 552,8 MiB.
- Serie de 40 amostras de RSS durante/depois da releitura: maximo 723.552 KiB, ultima 631.712 KiB. CPU final 0,2%, com amostras anteriores de 0%. Retencao do alocador varia; nao e evidencia isolada de vazamento.
- Outra sessao, 120 amostras a cada 2 s: RSS variou entre 201.568 e 515.504 KiB; footprint posterior 329,7 MiB. Atualizacao incremental daquela sessao exibiu 23,1 s.
- Instruments Allocations falhou ao anexar. Arquivo trace criado sem coleta nao foi contado como sucesso.
- leaks sem logging: abertura 416 blocos/19.936 bytes; depois de interacoes 667 blocos/31.984 bytes. Sessao anterior mais longa apresentou 1.446 blocos/69.376 bytes. Sao achados reais da ferramenta, sem prova de que todo bloco corresponda a bug do app.
- Ensaio separado iniciado com MallocStackLogging=1: abertura 416 blocos/26.400 bytes; depois da consulta de acessibilidade/expansao, 484 blocos/30.752 bytes. Logging muda tamanho/custo, portanto valores nao sao diretamente comparaveis ao ensaio normal.
- Pilhas dos tres ciclos NSXPCConnection: LNProcessInstanceRegistryClient.makeXPCConnection em AppIntents e ln_applicationServiceWithError em LinkServices. Alocacoes adicionais NSAccessibilityCustomAction: NSToolbarItemViewer.accessibilityCustomActions, chamado por NSAccessibilityEntryPointActionNames no AppKit. Frame do produto limitado a entrada TokenGraph_main nessas pilhas.
- Evidencia localiza os achados observados em frameworks do sistema; nao comprova ausencia de outros vazamentos. Nao se removeu acessibilidade nem se adicionou contorno para APIs privadas. Instrumentacao temporaria encerrada antes da entrega.

Logs locais: /tmp/tg22-tests-detection.log, /tmp/tg22-package-reviewed.log, /tmp/tg22-coderabbit-retry.log, /tmp/tg22-full-refresh-series.log, /tmp/tg22-full-refresh-vmmap.log, /tmp/tg22-leaks-stacks.log e /tmp/tg22-leaks-stacks-ui.log.

## Proxima atividade e riscos residuais

Repetir o perfil em macOS estavel e em sessao prolongada para distinguir crescimento de frameworks e do produto. Cobertura de extensoes/diretorios nao padrao, execucao Intel e divida SwiftLint continuam em RECOVERY_BACKLOG.md. Windows/Linux nao suportados pela interface SwiftUI atual. Nao ha fundamento para afirmar confianca absoluta ou ausencia total de vulnerabilidades.
