# Recuperacao da fila e consistencia 0.170

Solicitacao original: recuperar os pedidos perdidos e corrigir o software, incluindo importacao, migracao SQLite, metadados, sincronismo de selecao e periodos, tres passagens externas e commits locais atomicos. A fila em FILA_PEDIDOS_RECUPERADA.md/.json mapeia 23 registros humanos do historico local e dez turnos do anexo, sem erros de parse ou lacunas nesse material. Confirmacoes e contratos indiretos nao foram transformados em novas features.

## Correcoes e impacto

| Falha reproduzida | Antes | Depois e evidencia |
| --- | --- | --- |
| F1: copias da mesma identidade no lote | Contexto conflitante da segunda copia podia ser descartado | Valida contra a linha enriquecida corrente; contradicao rejeita o lote atomicamente. Atualizacoes autoritativas entre saves e excecoes comprovadas Codex/Claude conservadas |
| F2: cobertura legada entre sessoes | Sessao B retirada pela resposta A com mesmo horario/vetor; TOTAL 10 | Contextos conflitantes conservam duas sessoes e TOTAL 20; reparo dirigido dos marcadores comprovadamente errados |
| F3: overflow do agregado | Linhas validas individualmente podiam produzir SUM invalido | Total global verificado antes do commit, backup e recuperacao; falha conserva estado anterior |
| F4: corte de modelos | Desligar modelo grande mudava o denominador do corte de 1% | Denominador permanece TOTAL do periodo/ferramentas; buckets e series densas coerentes |
| F5: periodo proprio | Ferramenta com dados somente na faixa do painel nao entrava no inventario | Inventario une faixas ativas; desligamento explicito, vazio, Undo/redo e troca do tipo do painel preservados |
| F6: descritor SQLite | Referencia alterada podia parecer snapshot vazio | Manifesto opcional activeEventCount confronta a quantidade da geracao; leitura e validacao transacionais |
| F7: barras em log | Barra sem base positiva nao aparecia; segmento acumulado substituia o contador individual | Base 1, contador individual e span explicito; renderizacao reproduzida antes/depois |
| F8: rotulos nas pontas | Clamp aproximado permitia sobreposicao | Largura real da fonte e separacao em pixels; 76 traces sem colisao no escopo medido |
| F9: limite numerico do eixo | Conversao para Int abortava com dominio acima de Int.max | Leitura Double e formatacao antes da conversao limitada; fixture que abortava agora conclui |
| F10: IDs Pi descartados | responseId ausente do SQLite em 15/15 eventos examinados; session_id tambem ausente | responseId/parentId no JSON tecnico, sessao do header por arquivo e versao de leitor para reler somente Pi; requestID nao recebe alias novo |
| F11: modelo Pi selecionado tratado como efetivo | SDK guarda model selecionado e responseModel quando a resposta declara modelo diferente; leitor ignorava essa distincao | Modelo selecionado separado do retornado, effectiveModel exige prova e evidencia historica explicita e preservada; leitor Pi 2 rele somente sua fonte |
| F12: periodo global restaurava selecao removida | Quatro caminhos religavam ferramentas conhecidas ao alterar preset/inicio/fim/dia | Conserva selecao vazia/subset; descoberta de ferramentas novas e Undo/redo permanecem |

Ajuda Visivel tambem corrigida: explica o limite mais itens fixados. Schema SQLite 2, snapshot 18 e leitor Devin 3 conservados; leitor Pi 2 como campo opcional do descritor, apos a versao 1 que recuperou IDs. Descritores antigos sem manifesto ou versao Pi continuam decodificaveis. Ausencia da versao Pi exige releitura dessa fonte, sem invalidar as demais ferramentas.

Persistencia ativa continua SQLite. Cinco caches binarios originais permanecem como BLOBs integrais de evidencia. Sem daemon novo, replay integral compulsorio ou distribuicao temporal inventada. A proxima gravacao normal estabelece o manifesto nos descritores antigos. Backup conserva frequencia diaria.

## Reproducao e validacao local

Testes novos permanentes: ArchiveBoundaryConsistencyTests.swift, ArchiveDescriptorConsistencyTests.swift, SelectionOwnPeriodTests.swift, SeletorModelosTests.swift e PiMetadataRetentionTests.swift. Fixtures e preferencias isoladas. Os filtros se sobrepoem; nao somar os resultados como testes unicos.

- Corte: reproducao inicial com tres falhas; 182 testes/seis suites PASS em 0,693 s.
- Periodo proprio: quatro testes/oito falhas e troca de tipo com duas falhas; 230 testes/nove suites PASS; final 28 testes/quatro suites PASS.
- Arquivo/migracao: 41 casos/95 falhas e reparo de 20 casos/60 falhas antes; final 153 testes/20 suites PASS em 3,375 s. Boundary: cinco metodos/62 casos PASS. Uma regressao no primeiro guard de copias legadas foi descoberta e corrigida antes do commit.
- Manifesto: duas reproducoes/oito falhas; 99 testes/oito suites PASS em 1,559 s. Cobre geracao inexistente, linha removida, vazio legitimo, identidade duplicada, compatibilidade antiga, manifesto negativo e backup valido.
- Hermes/modelos: 21 testes/tres suites PASS em 0,412 s, incluindo excesso por sessao/dimensao, residual persistido e aliases Flash/high. Preferencias pessoais iguais em bytes ao baseline apos abertura do build 214.
- Pi: RED de tres metodos/cinco casos com 106 issues. GREEN final de 64 testes/oito suites em 0,219 s; tres metodos novos/seis casos expandidos. Fonte real da fixture chamada exclusivamente para Pi; header reiniciado por arquivo, aliases explicitos respeitados, ID de resposta separado do request, dados sensiveis removidos e replay de linhas antigas sem duplicacao. Falha Pi conserva historico, marca failedTools e tenta novamente.
- Proveniencia Pi, commit 74999dd: RED de dois casos/16 issues e retencao historica com quatro issues antes; GREEN 71 testes/nove suites em 0,877 s e lint zero. SDK local openai-completions inicializa output.model com model.id selecionado; preserva chunk.model diferente em responseModel. Fonte examinada possui 1.889 mensagens assistant com usage e 263 com responseModel. Identidade, data, contadores e modelo de exibicao conservados; metadados distinguem selecao/resposta. Historico explicitamente comprovado no raw nao e perdido quando o proximo registro omite resposta. Evidencias /tmp/tg-170-pi-model-implementation-evidence.json e /tmp/tg-170-pi-model-producer-evidence.json; contrato de todas as versoes historicas do produtor nao atestado.
- Selecao global, commit 168af2a: RED de oito combinacoes vazio/subset por preset/inicio/fim/dia, 38 issues. GREEN 69 testes/14 suites, lint zero; quatro callers usam descoberta padrao sem restaurar ferramentas conhecidas removidas. Testa Undo/redo e descoberta Hermes. Evidencia /tmp/tg-170-external-p3-triage-evidence.json.
- Overflow isolado: a revisao externa encontrou uma lacuna real no teste anterior. A linha extra copiava active_generation e o manifesto rejeitava COUNT antes de SUM, mascarando a prova de overflow. O teste agora coloca a linha extra em geracao historica e confirma primeiro que o snapshot ativo ainda tem uma linha. Validacao, backup e recuperacao rejeitam o agregado; copia valida permanece intacta. Commit b76c183; oito metodos/duas suites PASS em 0,686 s, log /tmp/tg-170-overflow-isolated.log.
- SwiftLint strict dos arquivos alterados e git diff --check PASS. Suite completa, scanners pesados e novo SIGKILL pessoal nao executados nesta rodada.

Reparo dirigido: fixture de 10.000 marcadores sinteticos, dez conflitos. Cinco chamadas sem alteracao em 6,36 a 6,74 ms; reparo em 8,50 ms; segunda chamada sem alteracao. Indice de marcadores e lookup por chave utilizados; RSS maximo 19,9 MB/footprint 12,7 MB. Mede somente esse lookup sintetico, sem garantia de desempenho global da GUI.

## Graficos e evidencia visual

Renders das views reais com dados sinteticos: 12 antes e 12 depois, 38 renders adicionais de fixtures, 76 observacoes do eixo e zero violacoes de distancia; menor separacao medida 4,477 pt. Casos incluem larguras estreita/larga, zero, um, pares, valores grandes/Int.max, outros, horario de verao nos dois sentidos e faixa parcial de seis horas. O renderer final nao registrou Custom UnitPoint, AutomaticMarkDimension nem erros fatais. Cinco avisos preexistentes de escala de cores vazia permanecem na fixture zero.

Log conserva base 1: contador igual a 1 tem altura zero, sem ser alterado para 2 ou removido dos dados. PNGs antes/depois versionados nesta rodada usam dados sinteticos, nao screenshots pessoais. Evidencia detalhada: /tmp/tg-170-chart-evidence.json e docs/EVIDENCIAS_0.170.json.

## Revisoes externas, plugins e triagem

Tres passagens focadas originais e dois suplementos concluiram dez mensagens finais reais de duas familias CLI. Somente codigo e fixtures sinteticas foram enviados. IDs de modelo/provider/esforco sao relatados pelo CLI; nao constituem atestacao independente do backend remoto.

| Passagem | Familia relatada | Parecer | Duracao | Esforco solicitado/relatado |
| --- | --- | --- | --- | --- |
| 1 | GLM 5.3 | PASS | 211,836 s | high/high |
| 1 | Kimi K3 | INCONCLUSIVO | 351,511 s | high/max |
| 2 | GLM 5.3 | INCONCLUSIVO | 127,783 s | high/high |
| 2 | Kimi K3 | PASS | 194,706 s | high/max |
| 3 | GLM 5.3 | INCONCLUSIVO | 65,977 s | high/high |
| 3 | Kimi K3 | INCONCLUSIVO | 262,576 s | high/max |
| 4: IDs Pi/leitor 1 | GLM 5.3 | PASS | 89,697 s | high/high |
| 4: IDs Pi/leitor 1 | Kimi K3 | PASS | 218,157 s | high/max |
| 5: leitor Pi 2/global | GLM 5.3 | PASS | 249,679 s | high/high |
| 5: leitor Pi 2/global | Kimi K3 | PASS | 217,174 s | high/max |

Passagens originais: dois PASS/quatro INCONCLUSIVO. Suplementos: quatro PASS. Total: seis PASS/quatro INCONCLUSIVO, sem reinterpretar os anteriores. INCONCLUSIVO permanece assim; execucao bem-sucedida do CLI nao e aprovacao do contrato inteiro. Os pacotes Core foram congelados no 23b2f02; o terceiro inclui GUI no 7ed69a0. As correcoes posteriores Pi e teste de overflow receberam validacao local, sem serem retroativamente atribuidas a esses pareceres. Evidencia: /tmp/tg-170-audit/focused-final-report.json.

Primeiras chamadas amplas Pi/GLM e Pi/Kimi expiraram em 600,019 s, exit 143, apenas thinking parcial. Claude falhou com API_retry desconhecido. Essas tentativas nao contam entre os seis pareceres finais. Isolamento desligou tools/MCP/contextos/skills/extensions/sessao e telemetria por flag. Nao se certificam retries invisiveis ou politica remota de retencao.

O confronto local dos findings executou oito casos, todos com resultado esperado:

| Caso | Resultado observado |
| --- | --- |
| Modelos normalizados distintos na mesma identidade/lote | Rejeicao atomica conserva baseline |
| Aliases reconhecidos Flash High/Low | Uma linha, TOTAL 20 |
| qualifiedModel conflitante | Rejeicao atomica conserva baseline |
| Modelo autoritativo atualizado entre saves | Uma linha com valor novo |
| requestedModel atualizado entre saves | Uma linha com requested-b |
| Legado BA internamente contraditorio | Importacao rejeitada; autoridade, descritor, BLOB e ledger de falha preservados |
| Legado AB internamente contraditorio | Mesmo contrato de rejeicao e preservacao |
| Legado BB consistente divergente da autoridade | Importacao aceita; conflito registrado fora dos totais, BLOB intacto e TOTAL autoritativo 20 |

A premissa de preload de identities nao existe no writer real. Override de alias bruto e intencional; fileRanges invalidados na deduplicacao seguem contrato existente. Triagem nao demonstrou um novo defeito nesses casos. A corrida TOCTOU sugerida no probe anterior ao BEGIN nao foi reproduzida e continua condicional ao contrato de escrita concorrente. SUM REAL exige contorno da validacao de tipos e nao foi demonstrado como caminho normal. Evidencia: /tmp/tg-170-external-p1-triage-evidence.json, compilacao/execucao exit 0, oito casos. Isso nao converte quatro pareceres inconclusivos em aprovacao universal.

Suplemento dos IDs Pi (passagem 4) concluiu GLM e Kimi com PASS, restrito ao leitor versao 1. Suplemento final (passagem 5) concluiu outros dois PASS para modelo Pi/leitor 2 e selecao global, no freeze ad93ded. Pareceres estaticos por escopo; testes locais e confronto pessoal complementam, sem substituir limites historicos. Evidencias em /tmp/tg-170-audit/pi-supplement-report.json e /tmp/tg-170-audit/final-supplement-p5-report.json. Oito hashes Source/Test da passagem 5 iguais ao freeze ad93ded. Seis SELECTs nativos no libsqlite3 macOS 3.54.0 aceitaram invalid/null/scalar/array como ausencia de prova (0) sem erro e objeto tecnico valido como prova (1). Nenhum novo defeito demonstrado; ensaio limitado ao runtime examinado. Evidencia /tmp/tg-170-audit/p5-native-json-proof.json.

CodeRabbit real concluiu tres deltas anteriores, exit 0 e zero issues publicados: modelos, periodos/arquivo/manifesto e texto Visivel. O delta dos quatro arquivos de graficos foi inicialmente recusado por limite e depois concluiu como completed_with_warnings: sete observacoes nao verificadas, cinco trivial/duas minor, zero major/critical. Nao e resultado zero issues. Triagem preserva base 1/contador 1 com altura zero e slots globais para alinhamento; modelBuckets ja agrupa data/modelo. Cache de largura/generic helper nao receberam custo ou defeito reproduzido; formatacao proposta por locale conflita com contrato. Duplicacao de Date nao apareceu em 144 casos de ticks, incluindo horario de verao; comentario de documentacao foi identificado sem impacto nos dados. Escopo CodeRabbit apenas quatro views, nao o patch global posterior. Evidencia /tmp/tg-170-external-p3-triage-evidence.json.

CodeRabbit final Core tambem concluiu, exit 0, quatro Sources, findings 0 e nenhum evento finding. Outcome literal completed_with_warnings preservado, sem converter para aprovacao limpa; testes excluidos pelo filtro. Evidencia /tmp/tg-coderabbit-170-core-final-evidence.json.

Skills de diagnostico, auditoria externa, verificacao apos entrega e orientacao SwiftUI utilizadas, alem de subtarefas para repros, banco readonly e revisoes. A copia recuperada da skill SwiftUI nao possui references/latest-apis.md; nenhuma nova API temporal foi introduzida.

## Banco pessoal e limites de proveniencia

Confronto transacional readonly entre baseline online e banco corrente: 712.652 para 714.835 linhas, 2.183 chaves novas e zero antigas perdidas. Somente 2.258 chaves comuns Devin mudaram JSON de horarios auxiliares de gravacao. Contadores, modelos, data escolhida, sessao e request intactos; campo temporal escolhido confere com event_date, desvio maximo 0,238 microssegundo. Cinco BLOBs e os 16 objetos de schema identicos. Quick_check OK. Manifesto corrente: 62.196 eventos esperados e lidos. Backup diario anterior com 709.628 linhas representa corte diferente, sem exigir igualdade com a importacao atual.

Os sete valores AX conferiram exatamente com SQL na faixa inclusiva America/Asuncion de 29/09/2026 13:02:08.155002 a 06/10/2026 13:02:08.155002. Sao sete itens visiveis, nao o total global. Novas chaves nao receberam confronto manual integral com cada produtor. Evidencia: /tmp/tg-170-personal-consistency-evidence.json.

Os 175 registros Devin incertos/TOTAL 21.840.364 permanecem identicos nas 20 colunas basicas, preservados e nao reatestados. Nenhuma identidade ou hora foi inventada. Consistencia de arquivo, BLOB intacto e ausencia de perda de chaves nao provam fidelidade individual de todo historico.

Pi/OpenCodex: 15 pares unicos com mesmo vetor completo, ordem e modelo fisico; TOTAL 1.118.190 em cada camada. Rota Pi para gateway loopback demonstrada, e diferenca de horarios corresponde a durationMs com erro maximo de 12 ms. Nenhum ID compartilhado provado. Retificacao 0.171: a afirmacao anterior de OpenCodex desabilitado nao era suportada pelas preferencias; ele podia entrar automaticamente na soma. O build 218 passa a exigir selecao explicita. Selecionar cliente e gateway juntos exige politica explicita de camada/proveniencia; nao aposentar linhas por vetor/tempo. Evidencia: /tmp/tg-170-cross-pi-opencodex-verdict.json.

A perda de IDs Pi foi corrigida no codigo, commit 235ec52. A prova pessoal anterior ao patch encontrou responseId descartado em 15/15 e sessao do header somente embutida em source_path. A recuperacao pessoal ocorreu pela importacao normal do build 216, seguida de leitura readonly. Os 1.722 eventos Pi antigos conservaram chaves e 17 campos basicos; todos receberam enriquecimento de metadados. Na amostra de 15 respostas, responseId e sessao correspondem exatamente a fonte, inclusive sessao estruturada e JSON. Versao Pi 1, manifesto 63.542 igual ao SQL, zero failedTools; cinco BLOBs e preferencias conservaram hashes. Evidencia /tmp/tg-170-post216-personal-evidence.json, leitura em 0,715 s. Sem escrita manual no banco, preferencias ou produtor externo. Evidencias: /tmp/tg-170-pi-ids-evidence.json e /tmp/tg-170-pi-ids-implementation-evidence.json.

## Entrega, status e proxima atividade

Build 215, versao 0.170.0, arm64, fonte 0ef70a5 instalado em /Applications/TokenGraph.app. Assinatura deep/strict e SHA-256 da copia conferidos: 97883c35ae5e282342123d7be8737bbb642ce276f3574de3396cfa50a84dca69. Inclui graficos e texto Visivel. Build 216/fonte 3e39c1c instalado em /Applications/TokenGraph.app, arm64; assinatura e hash da copia conferidos: deb7cb98f6d0ce54a0d8ffe56d0f5816b5bda59c37e7b5fc2355b2b510c685fa. Importacao normal concluiu e IDs Pi foram confrontados readonly. Build 215 permanece historico anterior a essa correcao.

Build 217/fonte ad93ded instalado em /Applications/TokenGraph.app, arm64, com assinatura deep/strict exit 0 e hash da copia igual: 4f71795869224688ea1383f77881149663326dcf4263594ec7a6231b6b095cb2. Inclui modelo Pi e selecao global. Importacao normal concluiu.

Confronto readonly de 6,581 s: todos os 1.722 registros Pi identificados conferem com a fonte em requestedModel, effectiveModel, modelOrigin, raw responseModel e modelo de exibicao, com 1.722 verificacoes por campo e zero divergencias. Rotulo do modelo declarado pela resposta presente em 236; os 1.486 restantes permanecem sem prova do modelo do servidor. responseModel e declaracao da resposta, sem atestacao independente do backend. Chaves e 17 campos basicos anteriores identicos. Manifesto 63.785 igual ao SQL, quick_check OK, schema 2/snapshot 18, zero failedTools; cinco BLOBs e preferencias iguais em bytes. Os 175 Devin incertos conservam o hash das 20 colunas basicas do baseline. App sem stderr. Evidencia /tmp/tg-170-post217-personal-evidence.json.

Leitura transacional fixa do banco; arquivos da fonte foram lidos para selecionar campos tecnicos, enquanto produtores podem continuar escrevendo. Nenhuma conversa foi impressa ou enviada; identificadores privados nao foram enviados aos modelos externos nem commitados. Uma inspecao local inicial imprimiu inadvertidamente o caminho Pi em caracteres, contendo ID tecnico no nome do arquivo. O valor nao e reproduzido neste relatorio; resultados finais mostram contagens/campos e detalhes permanecem nos arquivos privados em /tmp. Nao se certificam todas as versoes historicas do produtor.

Na primeira etapa, Mac bloqueado impediu CUA, screenshot pessoal e interacoes finais About/periodos. A continuacao0.171 concluiu os fluxos nativos descritos no novo relatorio. AX e render sintetico nao substituem GUI pessoal completa. Importacao anterior terminou; amostra em repouso CPU 0,0%/RSS 156.368 KiB. Startup mostrou trabalho em background e main thread no runloop. Amostra curta nao certifica memoria prolongada. Smoke anterior de 12 s utilizou fontes pessoais normalmente e SIGTERM, sem equivaler a crash isolado.

Amostra do build 217 aos 5 min 20 s: CPU 0,0%, RSS 970.672 KiB, physical footprint 891,7 M e pico 1,6 G no vmmap. Build 216 foi observado em aproximadamente 85 MB a dez minutos; sao cortes vivos diferentes dos builds 215/216, sem controle para atribuir causalidade ao patch. Nao permitem concluir ganho ou memoria prolongada otimizada. Amostra posterior aos 11 min 32 s: CPU 0,0% e RSS 501.248 KiB. Sao observacoes de recuperacao, sem benchmark controlado ou garantia prolongada. Evidencia /tmp/tg-170-app217-vmmap-summary.txt.

Entregue: recuperacao da fila no material disponivel, doze falhas reproduzidas corrigidas no codigo, texto Visivel, regressao focada, tres passagens externas originais mais dois suplementos executados e triagem local. Parcial: quatro pareceres originais inconclusivos, historicos sem prova individual; GUI interativa conferida posteriormente no escopo0.171. Suplemento final versao 2/global concluiu com dois PASS. Pacote 217, correcoes Pi/global e confronto pessoal dos campos Pi identificados estao entregues. Recuperacao dos IDs no build 216 foi aprovada no escopo examinado, sem certificar todos os campos do produtor. Nao executado: suite completa, scanners pesados, novo SIGKILL pessoal, perfil de horas, energia/hardware e outras plataformas.

Cobertura de schemas novos, Claude Desktop LevelDB, atribuicao exclusiva gooeypi, fontes Kimi/MiniMax Agent e historico sem prova continuam registrados na fila. Dados agregados sem horario nao recebem distribuicao por minuto. Corrida TOCTOU condicional e contabilizacao cliente/gateway ficam no backlog; nenhuma delas foi ocultada ou corrigida por inferencia.

Investigacao responseModel Pi concluida no codigo e testes, commit 74999dd, incluida no build 217. Releitura dirigida e confronto pessoal dos 1.722 registros desta versao concluidos, sem divergencias nos campos examinados. Modelo de exibicao continua o selecionado; o campo efetivo tecnico exige evidencia da resposta, sem presumir equivalencia quando ausente.

Os 14 commits anteriores ao fechamento documental tiveram autoria/committer humanos conferidos. Commits somente locais, identidade humana configurada, sem assinatura por comando autorizado e sem alterar configuracao Git. Nenhum push, branch, PR, worktree, merge ou reescrita. Fechamento documental em commit local desta etapa. GUI/About/periodos conferidos posteriormente no escopo0.171. Recuperacoes historicas e outros produtores exigem nova prova antes de alterar dados. Fila e evidencias versionadas no fechamento documental.

## Retificacao e continuacao0.171

A afirmacao acima de OpenCodex desabilitado nao estava correta. disabledTools nao o excluia e dados no periodo o ligavam automaticamente. O7fc4333/build218 exige opt-in explicito nos paineis, Indicadores e modelos; inventario e SQLite preservados. Mistura de camadas por selecao explicita ainda requer politica e identidade comprovada.

GUI pessoal agora observada: About217 X/Esc e218 X, selecao Devin atraves de periodos, periodo proprio, Log e Undo. Sete valores exatos por build iguais ao SQL. Manifesto64422=SQL e175Devin/hash20 preservados. Inventario150SQLite nao recuperou nova identidade/horario. Validacao adicional53testes7suites, CodeRabbit0issues/quatroarquivos e suplemento externoGLM/KimiPASS. Ver VALIDACAO_0.171.md/EVIDENCIAS_0.171.json para limites, selecao do gateway e prova da entrega218.
