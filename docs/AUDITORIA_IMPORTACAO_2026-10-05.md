# Auditoria da importacao e persistencia do TokenGraph

Este documento preserva o diagnostico anterior as correcoes. O estado da entrega
e as evidencias posteriores ficam em `docs/VALIDACAO_0.160.md`.

Data: 2026-10-05. Repositorio /Users/menon/git/tokengrafos, branch dev, base58b4a8d, codigo local0.159.0/b199. Solicitacao: revisar importacao completa, execucao depois de fechar, fechamento abrupto, espelho SQLite, campos futuros, consistencia e desempenho.

Auditoria com diagnosing-bugs, sqlite-expert, tres frentes independentes, testes CLI, fixtures executando o Core real, CodeRabbit, pesquisa primaria e CUA. Nenhum arquivo do repo ou indice foi alterado nesta rodada. Os33arquivos staged da entrega anterior permanecem preparados; commit continua pendente de assinatura GPG. Nao houve novo build de produto, commit, push, PR, branch, worktree ou migracao de dados.

## Resultado por pedido

| Pedido | Evidencia | Estado |
| --- | --- | --- |
| Processo inteiro de importacao | Leitura do fluxo descoberta/stamps/reuse/leitores/reconciliacao/cache/UI e matriz de todos os leitores;124testes pertinentes passaram | Levantamento entregue; correcao nao feita |
| Continua em background ao fechar? | Fechar janela via CUA manteve PID23132 vivo, CPU0%; cancelar task em fixture deixou42leituras adicionais e uma gravacao; Quit da unica instancia49478 deixou zero processos TokenGraph | Comportamento verificado |
| Fechamento abrupto corrompe? | Dez SIGKILL no writer isolado,20.000eventos/copia; todas reabertas completas, com campos e TOTAL400.000 preservados | Passou no cenario testado; energia/hardware/multiprocesso nao testados |
| Bom espelho SQLite local? | Nao existe DBSQLite persistente proprio do TokenGraph; sao duas copias plist, com eventos reduzidos. SQLite serve como fonte/backup temporario | Ausencia confirmada; arquivo historico completo nao implementado |
| Campos uteis futuros | Modelo bruto e alguns campos de rota preservados; reasoning/custo/duracao/sessao/solicitado geralmente descartados | Lacunas mapeadas; enriquecimento nao implementado |
| Consistencia e desempenho | Copias reais identicas,305.131eventos; benchmark Core de carga/save/agregacao; sete problemas reproduzidos e riscos adicionais separados | Diagnostico entregue, sem afirmar estabilidade total |

## Fluxo atual

AppPaths define cache/settings. A abertura inicia detection e carrega UsageSnapshot das fontes locais. UsageCache.load escolhe maior savedAt entre arquivos decodificaveis e versoes aceitas; o array ja aparece na GUI enquanto refresh confere as fontes. Stamps usam caminho/tamanho/mtime e WAL; nao sao hashes integrais. UsageRefresh decide reutilizacao global ou por ferramenta, le fontes alteradas e reconcilia duplicatas conforme cada leitor. Falha de ferramenta preserva seus eventos anteriores e registra warning/failedTools. O resultado grava todo o snapshot em duas copias, atualiza estado da GUI e carrega skills.

O cache e derivado, nao arquivo historico permanente. Remover uma fonte pode remover seus eventos na proxima importacao bem-sucedida. Teste CodexLoaderTests/indiceAbsolutoRemocaoENovoArquivo passou: o evento do arquivo apagado desaparece, permanecem os atuais. Preservacao apos falha de leitura e diferente de preservar historico apos exclusao da fonte. Sem payload bruto e IDs gerais, nao e possivel recuperar metadados descartados quando a origem desaparece.

Referencias: Sources/TokenGraphCore/Persistence.swift:118,160,188,216; UsageStoreRefresh.swift:4,23,47,119; UsageRefresh.swift:32,111,209. Matriz completa dos leitores e seus contratos: [fidelidade](/tmp/tokengraph-fidelidade-importacao-20261005.md).

## Fechamento, cancelamento e interrupcao

Fechar janela e Quit sao operacoes distintas. WindowGroup nao exige terminar o processo ao fechar a ultima janela. Tasks SwiftUI da view mantem bootstrap/timer; desaparecer a view cancela essas tasks cooperativamente. As leituras Task.detached nao guardam handle nem propagam cancelamento. Fixture cancelou a tarefa externa durante a primeira leitura: outras42rodaram, cache foi salvo uma vez e um evento foi aplicado depois do cancelamento. Isso explica continuidade da importacao ja iniciada no mesmo processo; nao existe daemon externo proprio. O timer da view nao e um servico independente permanente depois de fechar.

Teste CUA fechou a janela e retornou noWindowsAvailable; ps confirmou PID23132, PPID1, CPU0, RSS192.720KiB. A reabertura por CUA foi seguida por observacao de outra instancia49478, filha de shell49375, enquanto o primeiro Quit encerrou23132. A atribuicao exata da segunda abertura nao foi comprovada por logs do launcher; nenhum subagente executou o app. Para evitar concluir falsamente que Quit manteve um worker, conferi que49478 era a unica instancia, repeti Quit por CUA e ps retornou exit1 sem nenhum processo. Nao atribuir esse novo PID a daemon de importacao. A automacao exigiu caminho exato porque bundleID e ambiguo entre /Applications e a copia local.

Dez SIGKILL foram aplicados somente ao executavel de fixture, em atrasos0/5/20/50/100/150/250/400/600/800ms apos o marcador de escrita. Os snapshots restantes eram inteiros, de uma geracao unica cada, com20.000eventos, provider/qualifiedModel/fallback e TOTAL400.000 corretos. Rodadas tardias conservaram geracoes novas2,3,6,8; primeiras conservaram a anterior. Nao houve corrupcao observada. Nao houve SIGKILL do app pessoal nem teste de falta de energia. Nao foi provado que o kill incidiu em cada instrucao critica do rename.

UsageCache.save grava cada arquivo com .atomic, mas nao faz transacao conjunta das duas copias. Uma pode ser nova e outra anterior; load escolhe a mais recente legivel. A [documentacao Apple](https://developer.apple.com/documentation/foundation/nsdata/writingoptions/atomic) define escrita auxiliar e substituicao, sem estabelecer aqui prova de durabilidade do produto em queda de energia. Preferences tem debounce400ms: um crash pode perder a ultima mudanca ainda nao salva, mesmo sem arquivo corrompido. Quit normal tenta flush de settings/layout, sem aguardar importacao. Duas instancias nao possuem coordenacao de escrita entre processos.

## Problemas reproduzidos

| Prioridade | Problema | Repro e impacto | Codigo |
| --- | --- | --- | --- |
| P1 | Settings ilegivel vira defaults | Fixture valida com limite7/chmod0200: load retornou12; save conseguiu substituir o original. Cadeia de startup pode persistir defaults pela migracao, inferida do codigo, sem executar contra settings pessoal | Persistence.swift:88; UsageStore.swift:395-406 |
| P1 | Overflow encerra importador | OpenCodex com inputInt.max/cache1 encerrou subprocesso com SIGTRAP(exit-5), repetido2vezes; controle Int.max-1/cache1 importou1evento. Contador invalido precisa virar erro coerente, nao trap | OpenCodexLoader.swift:38-40; somas similares Claude/Pi/Bito ainda apenas estaticas |
| P2 | Pedido durante abertura fica pendente | Cache bloqueado por fixture, pedido remoto, liberar bootstrap: zero leituras, pendingRemoteRefresh/pendingForcedRefresh=true ao retornar | UsageStoreRefresh.swift:4-20,54-56 |
| P2 | Remoto enfileirado vira releitura completa | Recarga leve pausada, pedido remoto apenas, liberar:2passes,43loaders,42nao-Cursor com force=true | UsageStoreRefresh.swift:54-69 |
| P2 | Cancelamento externo nao interrompe leitura/save | Cancelar primeira leitura manteve42leituras adicionais,1save e1evento aplicado. Precisa politica explicita de lifetime; continuidade ao fechar janela nao e sozinha prova de bug | UsageStoreRefresh.swift:125-143 |
| P2 | withSnapshot direto nao e snapshot entre consultas | Fixture consulta1, writer externo altera, consulta2 no mesmo callback: path=fonte, valores1depois2. Cada query abre conexao independente; conjunto pode misturar instantes | SQLite.swift:50-52,74; leitores com varias queries |
| P2 | Fallback copia por erro de negocio | Fixture SQLite10MiB, callback LoaderError de schema: callback executado2vezes e erro igual apos backup;14,6ms extras nesta amostra, custo cresce com DB | SQLite.swift:53-69 |

Importacao isolada nao acessou settings/fontes pessoais; caches pessoais foram apenas lidos para inventario e benchmark. Preferencias reais nao foram editadas manualmente. Abrir/fechar o app produz sua persistencia normal e novos eventos de fontes em uso.

## Riscos estaticos ainda sem repro especifica

- Falha em complemento customRoot usa try? e pode retornar importacao parcial sem warning (UsageLoaders.swift:135-142).
- Backup de settings invalido usa timestamp com1segundo e oculta falha/colisao de copyItem, apesar do log declarar copia (Persistence.swift:94-99).
- Lookup SQLite de modelo das skills retorna mapa vazio em erro real; fonte principal pode ser carimbada e manter falta de modelo apos lock desaparecer (SkillUsageLoader.swift:301-304,369-375).
- Intervalo automatico calcula minutes antes do loop; scan posterior lento nao reajusta o sleep ate configuracao mudar (ContentView.swift:117-125; UsageAutoRefresh.swift:11-18).
- Cache negativo/fracionario ou erro de contador possui validacao heterogenea. JSONValue.int pode truncar numeros; generic extractor pode transformar dado invalido em zero sem aviso. Nao atribuir esse defeito aos leitores Copilot/DSH, que ja possuem validacao mais estrita.
- Stamps agregados de skills usam soma de tamanhos e maxmtime: nao identificam toda mudanca possivel de arquivo/path. Stamps gerais nao detectam reescrita com tamanho/mtime identicos.
- Timeout de withSnapshot vale para onlineBackup, nao para toda consulta direta. busy_timeout5000 controla lock; falta deadline/cancel de SELECT longo. FileWalker JSONL e varios leitores nao propagam cancellation; Zstd possui limites mais fortes.
- READWRITE/query_only fallback pode executar manutencao WAL; query_only nao equivale a filesystem imutavel. Leitura SQL direta nao e transacao de snapshot entre queries.
- Cobertura parcial de transcript pode suprimir agregado completo em DSH/OpenCode/Qwen. Escolha evita dupla contagem mas pode perder parte do historico; completar residual exige contrato e identidade comparaveis.
- Dedup geral nao e persistido: somente Codex moderno conserva sourceEventID. Pi/Extra/Agy e outros podem precisar identidade comprovada para lidar com espelhos/retries.

Analise completa independente de persistencia: [storage](/tmp/tokengraph-storage-audit-20261005.md). Estes riscos nao foram apontados pelo CodeRabbit; vieram da leitura e dos experimentos locais.

## Espelho e campos futuros

O snapshot v12 guarda date,tool,model,input,output,cache,total,provider?,qualifiedModel?,modelFallback?,sourceEventID?. Fora eventos guarda stamps/statuses/failedTools/cursorSavedAt/fileRanges/codexModernFiles. Skills guarda skill/model/date/tool. Nao existe payload bruto nem SQL schema de espelho do produto.

| Campo | Atual | Evolucao util delimitada |
| --- | --- | --- |
| Modelo | model bruto; rota opcional; selecao completa opcional | Separar requestedModel e reportedEffectiveModel quando ambos vierem da fonte; modelOrigin diferencia reportado/selecionado/inferido |
| Reasoning | Geralmente somado em OUT ou validado e descartado | reasoningTokens opcional, sem adicionar novamente aos OUT inclusivos |
| Cache | CACHE agregado | cacheReadTokens/cacheWriteTokens separados e uso de convencao declarada pela fonte |
| Identidade | sourceEventID so em Codex moderno | ID estavel com namespace; session/thread/turn/request quando comprovados; caminho/proveniencia por evento |
| Tempo | Um timestamp | Precisao/origem de horario, aggregate diario/sessao versus chamada; inicio/fim/duracao quando existem |
| Custo | Descartado | Valor bruto, unidade/currency, sem converter creditos/AIU para tokens |
| Campos desconhecidos | Descartados | usageRaw compacto ou extrasJSON limitado a metadata de uso, sem duplicar textos/transcripts completos |
| Historico | Cache substituivel por leitura atual | Definir retencao historica e politica de exclusao/tombstones antes de chamar de arquivo completo |

Modelo selecionado nao prova modelo efetivamente executado: Agy vem de nota de selecao; MiMo pode usar ultima mensagem user; varias ferramentas registram modelo real da resposta, mas nem todas. Nao inferir identidade efetiva apenas pela selecao ou sufixo.

SQLite seria uma opcao de evolucao, nao uma correcao ja entregue. Se aprovado: schema versionado e compacto, uma transacao por lote, ID unico da fonte, indices(tool,date)/(modelo,date), RAW usage JSON limitado, WAL e politica de durabilidade escolhida conforme requisito. Preservar snapshots recuperaveis/migracao testada. Nao trocar .plist por SQLite antes de decidir se o objetivo e cache, espelho historico ou ambos. A [API oficial de backup SQLite](https://www.sqlite.org/backup.html) usada no produto e adequada para copiar bancos vivos; o problema de leitura direta acima e outro caminho.

## Inventario e desempenho medidos

Snapshot real inicial:305.131eventos,18ferramentas com dados,22.026.054bytes por copia. Dois SHA-256 iguais ed876498572084e72dcfb049ee7e36637572a6ab26891113d3585d33a62f3f5d; v12, savedAt2026-10-05T11:32:58.011908UTC, failedTools[]. Nenhum contador negativo detectado; sourceEventID duplicado por ferramenta=0. Campos preenchidos: model305.101(30vazios),sourceID18.201,provider9.492,qualifiedModel1.821,modelFallback1.821.

TOTAL diferente de IN+OUT: Codex36,OpenCode3,OpenCodex410. Isto nao e automaticamente corrupcao: fixtures e leitores preservam totais autoritativos com breakdown incompleto/convecao propria. OpenCodex merece confrontar o writer original, porque a fixture atual soma cache/reasoning aos componentes mas conserva TOTAL que difere pela soma desses campos. Nao ajustar silenciosamente contadores para fechar soma. Depois de reabrir/Quit, cache tinha305.274eventos e ambas copias ainda iguais, SHAa75b044d248cedfe5346d0eaab62b1e5edd28faeb12a5c17c94ed80e46e9f7fb; a diferenca temporal vem de fontes em uso.

Harness Swift ligado ao Core DEBUG atual, uma amostra, `/usr/bin/time -l`: ler/decodificar as duas copias1,818s; codificar/gravar uma copia0,979s; totalsByTool de305.131eventos, incluindo min/max e criacao de dates para range,0,088s. Tempo total2,89s; RSSmax320.143.360bytes(305,3MiB). Isto nao e benchmark release da GUI, pico de importacao ou comparacao antes/depois; nao extrapolar para todos os volumes. Python leu cada plist em0,94/0,97s, medida separada e nao performance do aplicativo.

Pontos de custo: load decodifica ambas copias iguais; recarga modificada codifica todos os eventos e escreve duas copias, mesmo quando poucos registros mudaram. Reuse leve evita esse caminho quando stamps fecham. Arrays/dicionarios crescem com todo historico; limite por linha nao limita tamanho total do historico. Bug remoto enfileirado transforma passe seletivo em leitura ampla e deve ser corrigido antes de migracao de storage.

## Verificacao e artefatos

- `swift test --filter 'PersistenceTests|RefreshTests|CacheRobustnessTests|StoreIntegrityTests|DatabaseLoaderTests|CodexModernLoaderTests|CopilotLoaderTests|DSHLoaderTests|AggregationTests/(pedidoDeRecargaDuranteOutraNaoSome|cargasDeSkillConcorrentesSaoCoalescidas|totalsByToolIsSinglePassAndFastWithRealVolume|bucketsWithFloorCacheIsFastWithRealVolume)'`:123testes/9suites, exit0,0,960s; /tmp/tokengraph-importacao-testes-20261005.log.
- `swift test --filter CodexLoaderTests/indiceAbsolutoRemocaoENovoArquivo`:1teste, exit0; /tmp/tokengraph-importacao-remocao-20261005.log. Suite completa556 havia passado na entrega anterior, codigo de produto nao mudou nesta auditoria.
- Harness fluxo /tmp/tokengraph-importacao-fluxo-20261005.swift(.json), cache /tmp/tokengraph-importacao-cache-20261005.swift, arestas /tmp/tokengraph-importacao-arestas-20261005.swift(.json); compilados com swiftc contra TokenGraphCore.o Debug e libzstd.o existentes.
- Dados: /tmp/tokengraph-importacao-dados-20261005.json; crash: /tmp/tokengraph-importacao-crash-20261005.json; overflow/controle: /tmp/tokengraph-importacao-overflow-controle-20261005.json; desempenho: /tmp/tokengraph-importacao-desempenho-20261005.log.
- CodeRabbit fresh31arquivos,0issues,exit0, envelope completed_with_warnings/unverified findings. Indice alternativo confirmado; diff remoto nao equivale a auditoria de todos arquivos inalterados. Tres frentes locais complementaram a cobertura, sem editar produto.
- Sem nova bateria de scanners pesados, CI remota ou testes de outras arquiteturas; sem novos testes versionados. Fixtures temporarias e relatorios permanecem em /tmp para conferencia.

## Plano de correcao proposto, nao executado

1. Robustez e fila: proteger somas dos quatro leitores; distinguir settings ausente/ilegivel/corrompido e exigir backup efetivo antes de substituir; drenar fila apos bootstrap, manter intencao force/remote separada. Impacto previsto OpenCodexLoader.swift,UsageLoaders.swift,BitoWingmanLoader.swift,Persistence.swift,UsageStore.swift,UsageStoreRefresh.swift e fixtures pertinentes. Confirmar politica de cancelamento/fechar janela antes de alterar lifetime.
2. Consistencia das fontes: erro customRoot explicito, lookup skills sem sucesso falso, fallback SQLite somente recuperavel e transacao/backup consistente para leitores com varias consultas. Impacto previsto UsageLoaders.swift,SkillUsageLoader.swift,SQLite.swift e leitores afetados/testes. Limitar escopo por risco e medir lock/custo; nao copiar todo banco a cada leitura por padrao.
3. Metadata/espelho: definir contrato de historico e campos comprovados; implementar opcionais essenciais com releitura/versionamento de cache. SQLite/retencao e decisao separada com migracao, crash tests, indices e benchmark release. Nao inventar modelo real, timestamps, IDs ou custos faltantes.

Proxima atividade: aprovar o escopo da primeira correcao antes de editar. Nenhuma correcao foi aplicada nesta auditoria; riscos encontrados continuam abertos. Nao ha evidencia para declarar confianca100% ou ausencia universal de corrupcao.
