# Validacao 0.175 e 0.176

## Entrega

TokenGraph 0.176.0/build223 instalado em /Applications/TokenGraph.app, arm64, fonte18cf1f3. Assinatura deep/strict PASS e SHA-256 da origem/copia iguais: 81efd5be15a15c4fba1e2f6af2552c4e3d786f4db0e5af29de0e8e57daa72263.

Commits locais de codigo: 758929c (parametros DSH) e 18cf1f3 (modelo do diario). Identidade humana configurada conservada; commits sem assinatura conforme autorizacao. Sem push, PR, branch, worktree, merge ou reescrita.

## Antes e depois

| Caminho | Antes | Depois |
| --- | --- | --- |
| DSH transcript | Header/context ignorados; alias configurado marcado como efetivo | RequestedModel separado; reasoning/limites/defaults/horarios/seq/turn/step no JSON tecnico |
| DSH diario | Chave configurada marcada como efetiva | Origem selected, chave/data/contadores conservados |
| Cache | Arquivo inalterado podia reutilizar leitor antigo | LeitorDSH2 exige releitura somente DSH, inclusive descritor1 |
| Copias | Ultima copia incompleta podia perder parametros | Mesclagem conserva detalhes anteriores da mesma identidade |
| SQLite | Alias derivado antigo podia sobreviver como effectiveModel | Reimportacao remove alias derivado e conserva prova anterior de responseModel |
| Tipos opcionais | Estruturas tecnicas poderiam guardar texto; null podia virar zero | Tipos estruturados rejeitados; null permanece desconhecido |

Fontes primarias empacotadas DSH confirmam que message.source.provider/model vem da requisicao. O plugin usage-stats0.3.4 deriva a chave diaria de message.source ou header.config. Header/context persistem entre passos quando nao mudam; novo header substitui contexto, nova sessao zera ambos. Correlacao exige provedor e modelo iguais. Nenhum horario de header substitui a data da resposta.

## Validacao focada

- RED: swift test --build-system native --filter DSHMetadataTests; 3 testes falharam, 11 issues, antes do patch.
- 0.175 final: DSHMetadataTests, DSHLoaderTests, PiMetadataRetentionTests, ArchiveRawJSONMergeTests e DeepSeekArchiveTests: 40 testes/5 suites PASS, 0.171s.
- 0.176 final: DSHMetadataTests e DSHLoaderTests: 28 testes/2 suites PASS, 0.043s. Inclui descritores nil/1, diario e replay SQLite.
- Pedido temporal retomado: TemporalQualityTests, 6 testes/1 suite PASS, 0.015s. Nao somar execucoes sobrepostas como testes distintos.
- SwiftLint strict: sete arquivos no primeiro slice, tres no segundo, zero violacoes. Diffcheck PASS.
- Release arm64 compilado; 35.28s no222, 32.06s no223. Avisos de depreciacao do motor native e hdiutil registrados; nao sao falha de compilacao. SMOKE_TEST automatico desligado para evitar instancia paralela; abertura/GUI reais executadas na instalacao.

## Confronto da fonte e do banco pessoal

Leitura readonly da fonte atual: 1 evento DSH/TOTAL72.157. Data, identidade, modelo, provedor e contadores iguais ao SQLite anterior. Novo leitor recupera high, maxTokens256.000 e contextWindow1.000.000. A fonte nao prova rota api.deepseek.com ou versao retornada: unresolved-alias conservado.

No223, 17 colunas originais DSH identicas ao baseline; uso bruto anterior preservado, effectiveModel derivado removido, requestedModel/origem selected corretos. Schema2/snapshot18 conservados; leitorDSH2. 65.904 eventos ativos no manifesto e SQL; 718.645 linhas arquivadas, failedTools vazio e quick_check OK. Cinco BLOBs usage_legacy_imports.snapshot e cinco usage_legacy_snapshots.content identicos por SHA-256. Preferencias semanticamente iguais, sem restauracao manual. Nenhum diario DSH no arquivo pessoal examinado.

Primeiro probe vinculou artefato antigo .build/out; resultado descartado. Probe correto recompilado com modulo/objetos .build/debug e leitor novo, 0.08785s. Uma recarga221 encontrou arquivo Codex mudando durante leitura, preservou dados anteriores e informou aviso; recargas222/223 finalizaram sem failedTools. Erro de tabela em consulta exploratoria foi corrigido usando import_state; consulta falha nao conta validacao.

## About e qualidade temporal

About permaneceu durante recarga normal221 e durante carga inicial222, inclusive com valores dos graficos mudando ao fundo. X fechou e devolveu janela principal. No223, About0.176/X e retorno a Hoje conferidos. Ocorrencia174 nao reproduzida nestas duas condicoes; causa nao isolada, sem patch especulativo.

A correcao temporal entregue em0.172 continua no codigo dos paineis/exportacoes/Indicadores. GUI223 mostrou 113 registros sem horario individual comprovado em dois paineis no recorte observado. Esse113 foi observado no AX, nao recontado por SQL nesta etapa. Nao redistribuir datas sem prova. Screenshots pessoais e AX completos ficam privados em /tmp; nenhum grafico pessoal foi versionado.

## Revisoes e limites

CodeRabbit real: 24.658s, exit0, outcome completed, cinco arquivos Core, uma issue minor. Tipagem corrigida; revisao manual adicional detectou null->zero e foi atendida. Mudancas finais posteriores nao recebem atestado do hash anterior. Segundo slice diario recebeu revisao manual, sem nova chamada CodeRabbit.

Cursor/Grok e OMP/Kimi nao executados por pedido de encerramento do usuario, antes de qualquer envio. Pacote preparado17.946bytes, validador egress zero findings, zero pareceres novos. Pi nao repetido; timeouts anteriores nao contam PASS. Evidencia tecnica em EVIDENCIAS_0.175_0.176.json.

Sem suite completa, scanners pesados, novo SIGKILL, perfil prolongado, Intel ou outras plataformas. DSH examinado tem apenas uma linha; isso nao certifica todo produtor ou todo historico. Diarios historicos sem fonte nao recebem migracao offline de modelOrigin apenas pelo bump. Fonte removida nao permite recuperar parametros nunca capturados. 175 Devin e 59 aliases DeepSeek seguem com incertezas documentadas.

Proxima atividade transferida ao usuario/Claude: HANDOFF_CLAUDE_0.176.md e fila recuperada. Esta etapa encerra por pedido do usuario; nenhuma expansao nova de escopo.
