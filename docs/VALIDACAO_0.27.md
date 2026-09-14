# Validacao 0.27

08/09/2026. Versao 0.27.0, build 18, branch dev, macOS arm64.

## Solicitacao original e status

Corrigir zcode, instalado e com consumo, exibido em Outras; conferir a mesma omissao nas demais ferramentas. Entregue: deteccao, testes, build e verificacao visual. Nenhum PR aberto ou merge executado.

## Causa e correcao

O grupo instalado depende da deteccao do programa, nao da existencia de tokens. ToolDetection procurava o comando zcode, mas omitia ZCode.app. A reproducao local retornou historicos em ~/.zcode e nenhum programPath, embora /Applications/ZCode.app existisse.

ToolDetection agora reconhece ZCode.app em /Applications e ~/Applications. A tabela de nomes passa a reconhecer OpenCode.app, Devin.app e MiniMax Code.app, cujas identidades foram confirmadas nos metadados locais. OpenCode usa o ID ai.opencode.desktop e armazenamento opencode; Devin declara applicationName devin-desktop e dataFolderName .devin, apesar do ID legado de Windsurf. MiniMax Code usa o ID com.minimax.agent; sua deteccao nao implica cobertura adicional dos historicos.

Nao houve mudanca de criterio, contadores, selecao ou layout. Historico sem programa continua utilizavel; programa instalado sem consumo continua no grupo instalado, desligado por padrao no periodo sem dados.

A auditoria tambem examinou outros bundles locais. Claude Desktop, Kimi Chat, Qwen Chat e Qoder nao foram associados por semelhanca de nomes a outros ToolID. Hermes-Setup nao comprova agente instalado. O handler de URL do Claude Code nao foi adicionado como evidencia independente porque pode ser um atalho sem o executavel de destino. Outras integracoes sem correspondencia confirmada permanecem no backlog.

## Evidencias

- Teste novo falhou antes da correcao: ZCode.app presente, grupo instalado vazio. Depois passou em dois diretorios de aplicativos injetados, sem consultar preferencias ou historicos reais.
- Contraprovas cobrem historico zcode sem bundle, programa sem consumo e identidade distinta de Devin e Windsurf.
- Suite completa: 230 testes em 14 suites passaram. SwiftLint estrito: zero ocorrencias em 61 arquivos. ShellCheck e diff check passaram.
- Semgrep: zero achados em 63 arquivos; parsing parcial das macros de quatro arquivos de testes, conforme backlog. Verificacao adicional dos dois arquivos Swift alterados sem achados.
- Detect-secrets e TruffleHog sem candidatos no escopo da entrega; sem verificacao externa de credenciais. Gitleaks sem achados no historico e patch analisados.
- Build release arm64 passou. Bundle 0.27.0/build 18 com assinatura ad hoc verificada.
- Probe real depois da correcao: programPaths de zcode contem /Applications/ZCode.app, preservando os dois caminhos de historico.
- App reiniciado e inspecionado por captura nativa: zcode aparece em segundo lugar na sidebar e no seletor principal do heatmap, ligado. Apos a leitura, mostrou 7.478 eventos e TOTAL 765.2M, IN 763.7M, OUT 1.5M no periodo. Esses valores sao da captura, sujeitos a novas leituras.
- A leitura terminou em 9,6 s; periodo de uma semana, grade de seis linhas e avisos recolhidos preservados. A captura desta rodada encerra a pendencia anterior de verificacao visual do bundle com as quatro correcoes da 0.26.

## Limites e proxima atividade

O patch acrescenta quatro consultas de metadados por diretorio conhecido durante a deteccao em segundo plano. Nao percorre historicos, nao executa aplicativos e nao acrescenta trabalho ao desenho dos graficos.

Ferramentas Python, PowerShell, C++ e QML nao se aplicam ao codigo versionado deste projeto Swift. Intel permanece fora do escopo por pedido do usuario. As limitacoes de memoria no macOS beta e de fontes nao reconhecidas continuam em [RECOVERY_BACKLOG.md](../RECOVERY_BACKLOG.md).

A revisao externa do diff completo continua pendente apos as falhas de conexao registradas na [rodada 0.26](VALIDACAO_0.26.md); nao foi contada como aprovada. Proxima atividade preparatoria: concluir essa revisao antes de decidir a abertura do PR. Este pedido de correcao nao autoriza abrir PR.
