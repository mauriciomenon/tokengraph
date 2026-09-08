# Validacao 0.26

08/09/2026, versao 0.26.0, build 17, branch dev. Ambiente macOS 27 beta arm64.

## Solicitacao original

Corrigir os problemas encontrados na revisao preparatoria e repetir o levantamento do PR com evidencia suficiente para avaliar estabilidade. Concluir a correcao de autoria autorizada no GitLab do repositorio SSA Qt.

## Implementacao

- `Persistence.swift`: leitura de metadados preserva o erro original. A varredura ignora somente arquivo inexistente apos enumeracao; permissao negada e outros erros continuam sendo propagados. A interface opcional usada pelo carregador Codex conserva seu comportamento.
- `UsageStoreRefresh.swift`: snapshot sem status usa a mesma derivacao dos eventos que o bootstrap, mantendo contagens e totais do inventario quando a verificacao de fontes falha.
- Testes isolados reproduzem remocao entre enumeracao e leitura, erro real de permissao e falha de recarga com snapshot legado sem status.
- Selecao de fontes e enumeracao compartilham exclusoes dos carregadores genericos. Uma pasta de plugins sem permissao nao deve bloquear fontes validas; erros em diretorios de consumo continuam sendo propagados.
- Heatmap diario normaliza a chave do bucket para o inicio do dia. Reproducao anterior: 20 tokens nas celulas contra TOTAL 30 em periodo de 100 dias iniciado as 10h; os 10 tokens do primeiro dia parcial eram omitidos.
- Versao, README, CHANGELOG e HANDOFF atualizados. Nenhuma mudanca de layout faz parte deste patch.

## Resultados locais

- `swift test --build-system native --enable-code-coverage`: 227 testes em 14 suites passaram. Os testes de regressao e as contraprovas foram executados, incluindo permissao negada real sob UID 501. Sob root, os testes que exigem negacao POSIX sao explicitamente desabilitados.
- Reproducao independente do heatmap: antes, 20 nas celulas contra TOTAL 30; depois, 30 contra 30. Teste parametrizado cobre UTC e America/New_York, exclusao de outra ferramenta e eventos fora do periodo.
- Reproducao independente de diretorio excluido: antes, erro global NSCocoaErrorDomain 257; depois, uma fonte valida preservada. Contraprovas verificam que diretorios de consumo sem permissao ainda falham e que Codex conserva diretorios aceitos apenas pelos seus carregadores dedicados.
- SwiftLint estrito: zero ocorrencias em 61 arquivos. ShellCheck e `git diff --check` passaram.
- Semgrep: zero achados em 63 arquivos, com parsing parcial em quatro arquivos de testes: AggregationHeatmapTests, CodexLoaderTests, SourceSelectionTests e SurfaceLoaderTests. Trechos nao analisados nao contam como verificados.
- Gitleaks: zero achados nos 12 commits anteriores do diff e no patch desta rodada. Detect-secrets: zero candidatos no codigo versionado. A varredura ampla inicial tambem encontrou hashes de artefatos locais de build; esses arquivos nao integram a entrega. TruffleHog: zero segredos verificados ou candidatos no escopo Sources, Tests, Scripts, Package.swift, README, CHANGELOG, docs e version.env, sem verificacao externa de credenciais.
- Build release arm64 concluido e assinatura ad hoc validada com `codesign --verify --deep --strict`. Versao do bundle: 0.26.0, build 17.
- Cobertura de linhas: UsageStoreRefresh 115/116 (99,14%), HeatmapAggregation 201/220 (91,36%), JSONSupport 182/213 (85,45%), Persistence 132/218 (60,55%). Esses numeros nao representam cobertura total dos estados, concorrencia ou plataformas.
- Ferramentas Python (`py_compile`, ruff, ty, pip-audit, bandit, vulture, pytest), PSScriptAnalyzer e ferramentas C++/QML nao se aplicam: nao ha arquivos versionados dessas linguagens neste projeto Swift.

## Validacao visual e desempenho

A abertura da 0.26 com as duas primeiras correcoes foi inspecionada: semana de sete dias, seis linhas no heatmap, avisos recolhidos e inventario atualizado. Amostragem do processo mostrou a thread principal no run loop durante a coleta; CPU de 0 a 0,3% em 12 amostras. O footprint instantaneo foi de aproximadamente 288 MB, com pico observado de 686 MB. Isso nao constitui comparacao controlada nem prova de ausencia de vazamentos.

A verificacao visual do bundle com as quatro correcoes ficou pendente: o Mac estava bloqueado e a ferramenta de interface solicitou desbloqueio manual. Nao contar a captura anterior como validacao visual do codigo final. Nenhuma mudanca de layout foi introduzida nesta rodada.

Permanecem os limites registrados na [rodada 0.25](VALIDACAO_0.25.md): ciclos de componentes NSXPC/AppKit no macOS beta sem conclusao em sistema estavel, custo da leitura inicial do cache legado e fontes sem contadores reconhecidos. A poda evita percorrer arvores descartadas; a correcao do heatmap acrescenta uma normalizacao por bucket diario, sem novo percurso dos eventos.

## Parecer preparatorio do PR

Base master: `60ae669ecb3c614971e65a9286692270b1813e36`. O levantamento considera o diff completo de dev contra essa base, incluindo os ciclos anteriores. A revisao anterior do CodeRabbit concluiu e apontou duas falhas confirmadas; a revisao independente desta rodada confirmou outras duas. As quatro estao corrigidas e cobertas por testes.

O CodeRabbit foi chamado novamente para o diff completo com as correcoes. A primeira tentativa recebeu 28 apontamentos parciais, mas terminou com `WebSocket closed`, exit code 1. A segunda chegou a fase de revisao e terminou com o mesmo erro, sem apontamentos nem evento de conclusao. Nenhuma tentativa foi contada como aprovada. Alertas parciais de estilo ou hipoteses sem caminho de falha demonstrado nao justificaram alterar contratos estabilizados ou adicionar instrumentacao apenas para satisfazer o revisor.

Status: correcoes entregues e validacao local aprovada dentro do escopo exercitado; revisao externa final e verificacao visual final parciais. Nao ha evidencia suficiente para afirmar certeza de 100%. Nenhum PR foi aberto, fechado ou mesclado. O parecer e o rascunho locais foram atualizados para a 0.26.

## Pendencias e proxima atividade

- Concluir verificacao visual do bundle final apos desbloqueio do Mac.
- Repetir CodeRabbit quando a conexao do servico estiver disponivel e triar qualquer achado novo antes de aprovar o PR.
- Nao ha workflow de CI versionado; testes locais nao equivalem a CI remoto aprovado. Intel permanece fora do escopo por pedido do usuario; Windows/Linux nao sao suportados pela interface atual.
- A autoria das quatro referencias do repositorio SSA Qt foi restaurada no GitLab por SSH, com hashes iguais aos do GitHub. A permissao temporaria de force push foi removida e a protecao persistida foi conferida. A lista Contributors do GitHub ainda pode depender da atualizacao do cache do servico.

Pendencias permanentes: [RECOVERY_BACKLOG.md](../RECOVERY_BACKLOG.md).
