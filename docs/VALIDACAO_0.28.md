# Validacao 0.28

08/09/2026. Versao 0.28.0, build 19, branch dev. Ambiente macOS 27 beta arm64.

## Solicitacao original

Concluir a revisao preparatoria e abrir o PR de dev para master ao final. Nenhum merge autorizado.

## Revisao e correcoes

CodeRabbit concluiu o diff completo entre master 60ae669 e dev 4513b21: 79 arquivos, evento review_completed, codigo de saida 0. Foram recebidos 12 apontamentos brutos, quatro minor e oito trivial. A triagem confirmou dois caminhos incompletos da recarga, corrigidos nesta rodada:

- FileWalker ainda podia abortar toda a coleta se uma entrada desaparecesse antes da leitura de suas propriedades ou antes de descer em um diretorio. O tratamento agora ignora somente CocoaError.fileReadNoSuchFile nessas duas etapas. Falhas de permissao e outros erros continuam sendo propagados.
- A derivacao de indicadores de snapshots legados percorria eventos e consultava presenca em disco no MainActor. A normalizacao agora ocorre dentro das tarefas detached de carregamento e recarga. A interface recebe os status prontos; precondicoes locais verificam que a derivacao nao executa na fila principal.

Nao foram aplicadas sugestoes de caches globais de formatadores, novas camadas de propriedades ou fallbacks para estados sem caminho de falha atual demonstrado. A deteccao retorna todas as ferramentas conhecidas; os temas atuais possuem rampas definidas. Ajustes apenas editoriais ou de organizacao de testes nao foram tratados como bloqueadores.

## Evidencia local

- Testes anteriores ao fix falharam com remocao real de arquivo, diretorio excluido e diretorio antes da descida. O erro observado foi NSCocoaErrorDomain 260. As remocoes sao sincronizadas pelo ponto de leitura injetado, sem depender de temporizacao aleatoria.
- Depois do fix, os tres cenarios conservam a fonte saudavel. Contraprovas de erro de metadados e de diretorios sem permissao continuam passando.
- Cobertura confirmou execucao dos dois ramos: duas ausencias tratadas pelo callback do enumerador e duas pela captura de erro de metadados; quatro erros reais continuaram propagados pelo callback.
- Cache legado mantem eventos, totais, versao e indicadores quando stamps falham. Um teste adicional cobre a falha sem cache. As tarefas de leitura e normalizacao verificam a execucao fora da fila principal.
- Suite completa: 234 testes em 14 suites passaram. SwiftLint estrito: zero ocorrencias em 61 arquivos. ShellCheck e diff check passaram.

## Fechamento

- Entregue: duas correcoes confirmadas, testes de regressao e revisao incremental. CodeRabbit concluiu a revisao dos quatro arquivos Swift alterados com zero apontamentos e codigo de saida 0. Essa revisao complementa a revisao completa dos 79 arquivos, sem substituir seu escopo.
- Semgrep: zero achados em 63 arquivos, com parsing parcial das macros de AggregationHeatmapTests, CodexLoaderTests, SourceSelectionTests e SurfaceLoaderTests. Detect-secrets e TruffleHog sem candidatos no escopo de codigo/documentacao; verificacao externa de credenciais desativada. Gitleaks sem achados no patch.
- Build release arm64 e assinatura ad hoc validados. App 0.28.0/build 19 aberto; recarga terminou em 9,0 s na captura. Zcode permaneceu no grupo principal com 7.491 eventos e TOTAL 776.3M no periodo, ligado na sidebar e no heatmap. Contadores sujeitos a novas leituras.
- Semana inicial, seis faixas horarias, totais dos paineis e nove avisos recolhidos preservados. Nenhuma mudanca de layout foi introduzida.
- A correcao de enumeracao nao acrescenta novos percursos nem releitura ampla. A derivacao de indicadores permanece um passe por snapshot sem status e agora ocorre fora da fila principal. Nao foi medido um ganho geral de desempenho nem demonstrada ausencia absoluta de vazamentos.
- Ferramentas especificas de Python, PowerShell, C++ e QML nao se aplicam aos arquivos versionados deste projeto Swift.

Parecer preparatorio: nenhuma falha bloqueante confirmada permanece nesta rodada. Abertura de PR autorizada pelo usuario, apos publicacao e conferencia das referencias. O merge continua dependendo de pedido explicito.

Limites preexistentes: [RECOVERY_BACKLOG.md](../RECOVERY_BACKLOG.md). Intel permanece fora do escopo por pedido do usuario. Nao ha workflow de CI versionado; validacao local nao equivale a CI remoto aprovado.
