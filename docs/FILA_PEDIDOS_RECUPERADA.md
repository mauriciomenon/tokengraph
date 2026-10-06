# Fila recuperada do TokenGraph

23 registros humanos do historico e dez turnos do anexo recuperados, sem erros de parse e sem lacunas no mapeamento. Pedidos recorrentes e confirmacoes nao sao novas features. A lista nao transforma respostas antigas ou contratos indiretos em pedidos novos.

## Atividades atuais

Atualizacao0.177: faixa longa contestada pelo usuario removida da tela e dos dois caminhos PNG,5138f75+2c6b9e5/build225. Bloco de avisos dos Indicadores tambem retirado por ordem explicita. SQLite preservado; nao recolocar avisos em outro local. Validacao focada em VALIDACAO_0.177.md. A exibicao anterior113 nao comprova qualidade da base nem equivale aos175Devin historicos.

Atualizacao0.175/0.176: S11/F16 entregues no escopo testado,758929c/18cf1f3/build223. Parametros DSH e proveniencia diaria preservados,40/28/6testes focados com sobreposicao;manifesto65.904=SQL/BLOBsintactos. P26 backfill diario sem fonte pendente, zero linhas pessoais afetadas;P25nao reproduzido. Cursor/OMPcanceladosantesenvio. Etapa encerrada por pedido do usuario;handoff docs/HANDOFF_CLAUDE_0.176.md.

Atualizacao 0.174: P23 entregue no dc35bef/build221. Eixos verticais sem sobreposicao, legenda PNG completa, Core e SQLite intactos. Seis testes focados e quatro renders/GUI/SQL aprovados; CodeRabbit parcial. Relatorio VALIDACAO_0.174.md/EVIDENCIAS_0.174.json.

Atualizacao0.173: R25/F15/S9 entregues no escopo comprovado, fonte5821f9b/build220. Versoes DeepSeek separadas, evidencia no SQLite e originais preservados;184testes focados/GUI=SQL.59aliases incertos e sobreposicao vertical pendentes. Duas chamadas externas timeout, zero pareceres novos. Relatorios VALIDACAO_0.173.md/EVIDENCIAS_0.173.json.

Atualizacao 0.172: F14 entregue no 941c426/build 219. Aviso de precisao temporal no painel/PNG/Indicadores, separado de falhas do importador. 71 testes focados e GUI/SQL semana 384/dia 97/Undo; 175 Devin preservados. CodeRabbit fontes limpas/testes parcial e suplemento externo GLM/Kimi PASS. Relatorio VALIDACAO_0.172.md/EVIDENCIAS_0.172.json. As pendencias amplas continuam parciais; nenhuma certificacao universal.

| Etapa | Atividade | Estado |
| --- | --- | --- |
| S1 | Recuperacao integral dos pedidos e registro persistente | entregue |
| S2 | SQLite: copias conflitantes, cobertura entre sessoes, overflow, reparo e manifesto | entregue e testes PASS |
| S3 | Seletores: corte 1% e ferramentas em periodos proprios | codigo e GUI entregues no escopo observado |
| S4 | Tres passagens externas e suplementos de revisao | serie 0.170-0.172: 14 pareceres, dez PASS/quatro inconclusivos, por escopos distintos |
| S5 | Build corrente, instalar app e validar GUI e banco | build225/0.177 instalado; validacao visual em VALIDACAO_0.177.md; provas SQL223 e anteriores preservadas como historicas |
| S6 | Commits locais atomicos e atualizar evidencia e fila | 2c6b9e5 fonte/build225; fechamento documental local separado; sem push |
| S8 | Qualidade temporal visivel sem afetar importacao | avisos retirados dos Indicadores; faixa contestada removida dos paineis/PNGs; historico sem prova continua parcial |
| S9 | Versoes DeepSeek e preservacao SQLite sem fontes | entregue no escopo comprovado;59incertos conservados, externos timeout |
| S10 | Eixos verticais e legenda PNG | entregue nas larguras observadas; dados conservados |
| S11 | DSH: parametros tecnicos, proveniencia transcript/diario, releitura isolada | entregue no escopo testado; limite sem fonte em P26 |

## Pedidos humanos

| ID | Pedido | Estado | Evidencia e proximo passo |
| --- | --- | --- | --- |
| R01 | Levantamento aprofundado do estado do repositorio/codigo usando skills e varias passagens | parcial | Revisoes anteriores sao por escopo; nao ha certificacao universal do repo. |
| R02 | Pesquisar/evoluir limitacoes de fontes Electron/daemons, inclusive com.vorssaint.utils/clipboard/agent-prices.json | parcial | Preco/config/credencial/quotas nao comprovam consumo; fontes pendentes exigem contrato. |
| R03 | Compilar e entregar app em /Applications, conferir versao/arquitetura/copia e abertura | entregue no alvo Mac arm64 | Build225/0.177.0, fonte2c6b9e5; comprovacao em VALIDACAO_0.177.md. SQL223 e testes anteriores sao provas historicas; outras plataformas nao executadas. |
| R04 | Remover sufixo de esforco high tambem em Flash sem unir Flash/Pro/familias distintas | parcial | normalizacao existente encontrada; conferir seletor/graficos/skills/pinos/filtros atuais. |
| R05 | Commit local somente e um ou mais commits atomicos ao concluir cada etapa | parcial | Obrigacao recorrente; sem push/PR/branch/merge por inferencia. |
| R06 | Usar commits locais sem GPG nesta rodada preservando identidade e configuracaoGit | parcial | Permissao especifica presente; nao mudar identidade nem config global. |
| R07 | Revisar importacao inteira, background/janela/Quit e fechamento abrupto | parcial | Importacao depende do processo, semdaemon; ensaios SIGKILL anteriores nao provam energia/hardware/todos interleavings. |
| R08 | SQLite proprio como espelho historico ativo; migrar caches binarios integralmente preservandooriginais | parcial | SQLite ativo/BLOBs preservados documentados; historico semprova ainda limitado. |
| R09 | Preservar campos opcionais e desconhecidos uteis: reasoning, modelos, IDs, tempo, custo, duracao/raw | parcial | Pi responseId/parentId e sessao corrigidos; 1.722 eventos enriquecidos sem mudar chaves/base, 15 IDs conferidos. responseModel corrigido no 74999dd/leitor 2; 1.722 registros conferidos, 236 retornos comprovados/1.486 desconhecidos; schemas futuros nao certificados. |
| R10 | Corrigir TODOS problemas reproduzidos e riscos da Auditoria da importacao/persistencia | parcial | Auditoria e precorrecao; cada item necessita comparar codigo/evidencias posteriores, nao repetir findings como atuais. |
| R11 | Tres passagens com modelos EXTERNOS reais distintos de plugins/skills; tambem usar skills/plugins | parcial | Serie 0.170-0.172: tres passagens e suplementos, 14 pareceres/dez PASS/quatro inconclusivos em escopos distintos. CodeRabbit fontes temporal limpas/testes parcial. Falhas e timeouts nao contam PASS. |
| R12 | Usar outras rotas CLI reais pi/omp/hermes/opencode/claude/devin/cursor em vez de repetir so ferramentas falhas | parcial | Nem todoCLI tem isolamento valido; inventario prova controles antes de enviar apenas codigo sintetico. |
| R13 | Corrigir report/grafico temporal Devin minutoaminuto e investigar outras fontes com mesmo padrao | parcial | Horarioresposta/identity corrigidos documentados. Outrasfontes nao certificadas integralmente por minuto. |
| R14 | Distinguir materializacaonode.created_at do horario proprio metadata.created_at | parcial | Validadortemporal deve confrontar campossource/SQLite/agregacao semconfundir timestampsauxiliares. |
| R15 | Deduplicar copias Devin por identidade resposta sem apagaroriginais ou aposentar semprova | parcial | 175 registros incertos continuam preservados/naoreatestados; assinatura contadores nao e identidade. |
| R16 | Revalidar base como fonte->SQLite->agregacao->GUI, com campos extras permitindo verificacoes | parcial | Integrity_check e banco=backup nao comprovam conteudoautoritatitivo. Evidencias anteriores delimitadas. |
| R17 | Unir copias legadas divergentes e usar backupSQLite na recuperacao sem perdade metadata/duplaconsumo | parcial | Correcoes documentadas; fontes/BLOBs antigos devem continuar integrais, ensaioisolado pertinente. |
| R18 | Corrigir Hermes excesso de uma sessao ocultando saldo de outra | parcial | Saldo por sessao/eixos positivos documentado; confirmar fixtures/codigo atual semrepetirsuiteinteira. |
| R19 | Corrigir warning Charts Custom UnitPoint em AxisValueLabel anchor | parcial | Anchor nomeada entregue historicamente; warning automaticdimension diferente permanece aberto. |
| R20 | Validacao focada: nao rodar todos testes/gitleaks a cada rodada | entregue nesta rodada | Testes pertinentes executados; suite completa e scanners pesados nao executados. |
| R21 | Corrigir sincronismo/consistencia de botoes,selecao e periodos nao aplicados | parcial | Correcoes0.166 documentadas nao fecham queixa nova; reprodutores atuais sao obrigatorios. |
| R22 | Corrigir historicos de sessoes distintas com mesmo horario/consumo, preservando TOTAL20 e originais | parcial | Caminhogravacaohistoricadireta diferente de migracao/replay; nao usar fingerprint como identidade. |
| R23 | Continuar perfil/validacao e debug do software | parcial | Debug pedido amplo; GUI nao possui runtimeisolado suportado por flag; diagnostico sem dadospessoais porharness. |
| R24 | Recuperar toda fila perdida e corrigir muitos erros/inconsistencias do software | parcial | Pedidoatual abrange fila anterior, nao cancela requisitos; root integra repros/correcoes por slices. |
| R25 | DeepSeek Flash/Pro com versao e aliases por data/rota; SQLite rico para futura remocao de fontes; testes focados | entregue no escopo comprovado | Build220,184testes/GUI=SQL/hash dos originais;59aliases sem prova conservados; campos nao capturados nao sao recuperaveis sem fonte. |
| H01 | Adicionar X de fechar no About, mantendo padrao visual | entregue no escopo observado | About217 fecha pelo X/Esc; About218 exibe0.171.0 e fechaX; janela principal reaparece. |
| H02 | Corrigir labels deslocados dos graficos de linha mantendo padrao dos demais graficos | parcial | Eixo compartilhado atual soma origem do plot, stride e clamp. Backlog ainda registra colisao na ponta direita dos empilhados. Confrontar todos paineis/periodos/larguras atuais, sem considerar antigo alinhamento prova de ausencia de sobreposicao. |
| H03 | Dar distancia adequada entre legenda e grafico de linhas | parcial | ModelLineChart atual tem ChartZeroLegend e padding superior16. Entrega visual antiga registrada. Implementacao encontrada em codigo, mas fechamento integral exige evidencia atual na rodada. Nao houve nova medicao de geometria nesta subtarefa; reabrir se repro atual divergir. |
| H04 | Usar dados intermediarios reais entre intervalos para reduzir angulos | parcial | automaticoParaLinha atual chamado pelo painel e export. Escolha manual e preservada; legenda deriva do mesmo intervalo. Implementacao encontrada em codigo, mas fechamento integral exige evidencia atual na rodada. Avaliacao visual e confronto dos dados atuais sao atividades de root/outro agente. |
| H05 | Aplicar automaticamente o detalhe temporal intermediario sem exigir ajuste manual | parcial | Codigo atual automatico usa escada fina por largura quando panel.bucketInterval=nil. Implementacao encontrada em codigo, mas fechamento integral exige evidencia atual na rodada. Revalidar no app corrente Automatico e PNG sob larguras distintas. |
| H06 | Corrigir ou esclarecer intervalo de um painel alterando intervalo geral | parcial | Picker atual edita panel.bucketInterval. HANDOFF diz seletor por painel. Queixa humana nao pode ser encerrada apenas pela resposta antiga do assistente. Reproduzir dois paineis abertos, global/proprio/manual/automatico e undo/export. |
| H07 | Verificar grafico ainda pontudo e os dois prints enviados | parcial | Apenas texto image.png consta no anexo; pixels dos prints nao estao presentes nele. Codigo hoje usa monotone. Conferencia visual atual necessaria; nao afirmar que os prints antigos foram examinados por esta subtarefa. |
| H08 | Deixar linha menos retilinea e com menos pontas | parcial | monotone existe em linhas por ferramenta/modelo/acumulado/area; HANDOFF especifica a escolha posterior do usuario. Implementacao encontrada em codigo, mas fechamento integral exige evidencia atual na rodada. Efeito visual nao reavaliado aqui. Antiga regra linear e historica, nao nova ordem humana. |
| H09 | Detectar/importar Reasonix Studio que nao apareceu | parcial | So ha alegacao antiga de perfil Chromium; ausencia global nao foi comprovada de novo. Verificar contrato/fontes reais antes de concluir inexistencia de uso. |
| H10 | Detectar/importar Orca que nao apareceu | parcial | HANDOFF registra agregador dos backends Codex/Claude/OpenCode; consumo distinto nao demonstrado. Separar deteccao/atribuicao de consumo e nao somar espelho duplicado. |
| H11 | Detectar/importar Grok Bot que nao apareceu | parcial | HANDOFF registra heartbeat e backend grok. Nova prova de ausencia global nao executada. Confrontar backend e atribuir somente com identidade comprovada. |
| H12 | Detectar/importar DSH CLI e desktop que nao apareceu | parcial | Existe DSHLoader atual com session.jsonl.zstd e complemento diario. Antiga conclusao so saldo foi explicitamente corrigida. Schemas assistant/attempt e cobertura diaria parcial permanecem limitados. |
| H13 | Entregar resumo e seguir regras do repo | parcial | Anexo possui resumo antigo; regras/processo seguem obrigacoes recorrentes. Entregar resumo desta rodada e fila completa, com limites sem afirmar certeza universal. |
| H14 | Fazer Agy CLI aparecer no uso de tokens | parcial | Loader atual percorre brain e transcript oculto diretamente. HANDOFF registra56eventos/modelo e habilitacao antiga. Conferir dados/toggles atuais; nao atribuir queixa atual ao usuario sem prova. |
| H15 | Retomar trabalho travado e corrigir recarga geral incluindo Agy e Claude | parcial | Fila/cancelamento/refresh foram corrigidos em rodadas documentadas; imports atuais dependem do processo. Sem confronto novo nesta subtarefa. Verificar recarga real, periodo, stamps, selecao e igualdade fonte->SQLite->GUI, incluindo fontes citadas. |
| H16 | Verificar outros aplicativos e suas fontes de uso | parcial | Pesquisa antiga do assistente descartou apps por shell/arquivos insuficientes; conclusao ampla foi retificada. Retomar fontes especificas pendentes, sem tratar tabela vazia ou nome de arquivo como ausencia global. |
| H17 | Revisar conclusao de Codex desktop sem log e explicar onde obtem consumo | parcial | Uso compartilhado com ~/.codex documentado; leitor moderno existe segundo HANDOFF. Distinguir GUI/backend; nenhuma nova confrontacao pessoal foi feita nesta subtarefa. |
| H18 | Pesquisar mais profundamente kimi-desktop/KimiCU/Kimi CLI e webbridge em vez de descartar shell Electron | parcial | Nenhum contador comprovado nas amostras anteriores; isso nao prova ausencia global. Obter schema e valores numericos autoritativos; nao inventar tokens. |
| H19 | Pesquisar mais profundamente MiniMax Agent/.minimax em vez de descartar shell Electron | parcial | Schema local_runtime_token_usage anteriormente vazio; MiniMaxCode possui leitor atual de chamadas em outra fonte. Nao conflitar ausencia na amostra Agent com cobertura completa do produto; obter registros/schema Agent. |
| H20 | Pesquisar mais profundamente gooeypi/.gk/.mmx em vez de descartar shell Electron | parcial | PI/OMP tem consumo de backend; atribuicao exclusiva GUI nao provada. Obter identidade de sessao confiavel para atribuicao sem dupla soma. |
| H21 | Pesquisar mais profundamente Claude Desktop em vez de descartar shell Electron | parcial | Tres blobs Blink/V8/Snappy decodificados sem contadores nessa amostra. Replay completo LevelDB/chaves ativas/tombstones esta explicitamente pendente. |
| H22 | Pesquisar mais profundamente GitHub Copilot/.copilot em vez de descartar shell Electron | parcial | Leitor atual usa assistant_usage_events/session-store.db; antiga afirma so config foi superada. Confronto atual e schema futuras variantes; separar deteccao de ausencia no periodo. |

## Auditoria original

| ID | Item | Estado |
| --- | --- | --- |
| A01 | Revisar fluxo inteiro descobrimento/stamps/reuse/leitores/reconciliacao/cache/UI | parcial |
| A02 | Distinguir janelaFechada/processo/Quit/daemon e cancelamento | parcial |
| A03 | Provar fechamento abrupto e retomada semcorrupcao, dentro dos cenarios testados | parcial |
| A04 | Implementar espelhoSQLite historico verdadeiro e preservar fonteremovida | parcial |
| A05 | Camposfuturos requested/effective/session/origin/modelo/raw/reasoning/cache/custo/duracao/IDs | parcial |
| A06 | Consistencia e desempenho local mensuravel | parcial |
| A07 | Settings ilegivel nao virar defaults substituindo original | parcial |
| A08 | Overflow/somas invalidas como erro semtrap | parcial |
| A09 | Drenar pedido durantebootstrap semperder fila | parcial |
| A10 | Remoto enfileirado nao virar force completo | parcial |
| A11 | Cancelamento externo propagado para leitura/save e lifetimeexplicito | parcial |
| A12 | withSnapshot coerente entre consultas e fallbacksemcopiaporerronegocio | parcial |
| A13 | Customroot com warning emfalha semimportparcial silencioso | parcial |
| A14 | Backupsettings semcolisao/errooculto e recuperacao explicita | parcial |
| A15 | Lookupmodeloskills semsucessofalso/stampemfalha | parcial |
| A16 | Autorefresh reajusta piso depoisde scanlento | parcial |
| A17 | Contadores negativos/fracionarios invalidos rejeitados consistentemente | parcial |
| A18 | Stampspaths/skills e limites detectabilidade tamanho/mtime iguais | parcial |
| A19 | Deadline/cancelamento SELECT/JSONL de pontaaponta | parcial |
| A20 | Leitura de fonte nunca READWRITE/query_only commanutencaoWAL | parcial |
| A21 | Cobertura parcial DSH/OpenCode/Qwen semperderresiduovalido/duplasoma | parcial |
| A22 | Identidade/dedup persistidos entre arquivos/retries/fontes | parcial |
| A23 | Migracao completudeBLOB/metadata/fontes removidas e politica retencao | parcial |
| A24 | Evitar reprocessamento amplo e copiasinteiras redundantes; benchmarkReleaseGUI | parcial |

## Pendencias recuperadas

| ID | Prioridade | Item |
| --- | --- | --- |
| P01 | P1 | 175Devin/21.840.364tokens semidentidade/horarioproprio recuperavel, preservados/naoreatestados |
| P02 | P1 | 103requestsZcode ausentes e reconciliacoesCodexhistoricas semnovaprova |
| P03 | P2 | ClaudeDesktop replaycompletoLevelDB/chaves/tombstones |
| P04 | P2 | KimiDesktop/CLI e MiniMaxAgent consumo/schema semregistroprovado |
| P05 | P2 | gooeypi atribuicaosemduplasoma PI/OMP |
| P06 | P2 | DSH assistant/attempt/futurosschemas e cobertura diaria parcialmenteambigua |
| P07 | P2 | Corrigido7ed69a0/build215: rotulos medidos e sem colisao nos renders |
| P08 | P2 | Corrigido7ed69a0/build215: warning, barras invisiveis e contador acumulado emLog |
| P09 | P2 | StacksGUI e parses anterioresacapture/wholefiles/ClaudeResponseCopies semrepro |
| P10 | P2 | Perfil horas/energia/hardware/intercalacao multiprocesso nao certificados |
| P11 | P3 | Entregue8551ada/build215: tooltip explica limite mais fixados |
| P12 | P3 | MotorSwiftPMnative depreciado; futurobuildisolado swiftbuild |
| P13 | P2 | TempoZcode/historicoalto e filtrosantesparse exigemequivalencia produtor |
| P14 | P2 | PISourceexterna/GeminiJSONLnovos/CursorAgentbinario semschema |
| P15 | P2 | LeakasNSXPC/AppKit beta inconclusivos; naoremoveracessibilidade |
| P16 | P3 | ValidacaoIntel excluidausuario e Windows/Linux nao suportadosUI |
| P17 | P3 | Sugeridos exportpreview/ordenargrupos/maiscolunas eram refinamentoposterior, naoentregaobrigatorianova |
| P18 | P2 | Revisoesexternas falhasquota/timeout/auth nao contamPASS; instalacao/isolamentopendente |
| P19 | P3 | Bito/Qodo/Qlty/Sourceryintegracoeshistoricas semnovapedidopatchautomatico |
| P20 | P3 | Arraste real janela semevidencia; renderizacao minimo/largo naosubstitui |

| P21 | P2 | Cliente Pi/gateway OpenCodex: default opt-in corrigido no7fc4333; selecao explicita conjunta ainda pode misturar camadas; sem ID comum nao deduplicar por vetor |

## Falhas desta rodada

| ID | Prioridade | Falha | Estado |
| --- | --- | --- | --- |
| F1 | P1 | Escrita une identidade repetida com metadata conflitante | corrigido e validado localmente |
| F2 | P1 | Cobertura legada retira consumo de sessao diferente | corrigido e validado localmente |
| F3 | P1 | Validacao aceita agregado SQLite com overflow | corrigido e validado localmente |
| F4 | P2 | Corte1% recalcula denominador apos desligar modelo | corrigido e validado localmente |
| F5 | P1 | Ferramenta com dados no periodo proprio nao entra no painel | corrigido e validado localmente |
| F6 | P2 | Geracao do descritor sem manifesto nao diferencia vazio legitimo de referencia alterada | corrigido e validado localmente |
| F7 | P1 | Log usa contador acumulado e nao desenha barras | corrigido e validado localmente |
| F8 | P2 | Rotulos colidem apos clamp | corrigido e validado localmente |
| F9 | P1 | Eixo causa crash acima de Int.max | corrigido e validado localmente |
| F10 | P1 | Pi descarta responseId e sessao do header | corrigido e validado; IDs pessoais conferidos no build 216 |
| F11 | P1 | Pi confunde modelo selecionado com efetivo e ignora responseModel | corrigido no build 217; campos Pi fonte/SQLite conferidos |
| F12 | P1 | Periodo global restaura ferramentas conhecidas removidas | corrigido no codigo/build 217; GUI conferida no escopo observado |
| F13 | P1 | Gateway OpenCodex entra automaticamente nos totais | opt-in corrigido no 7fc4333/build 218 |
| F14 | P1 | Precisao temporal historica/agregada | Implementacao219 historica; usuario mandou retirar avisos da interface.5138f75/2c6b9e5, build225, retirada entregue. Metadados conservados. |
| F15 | P1 | Alias DeepSeek unia versoes/rotas/datas sem evidencia persistida | corrigido5821f9b/build220;59registros sem prova continuam explicitos |

## Evidencia desta continuacao

Doze falhas atuais foram corrigidas no codigo, com regressao antes/depois. O teste de overflow foi isolado do manifesto para provar SUM sem mascara. Tres passagens externas e dois suplementos concluiram dez pareceres (seis PASS/quatro inconclusivos) e oito casos locais de triagem passaram no contrato reproduzido. Ver docs/VALIDACAO_0.170.md e docs/EVIDENCIAS_0.170.json. Estados antigos parciais preservam as limitacoes de cobertura; nao significam que todas as implementacoes historicas foram desfeitas. O JSON registra os commits e estados atuais por etapa.

Proveniencia responseModel Pi corrigida no 74999dd, leitor 2. Selecao global corrigida no 168af2a. Build 217 instalado; importacao normal e confronto Pi concluidos, zero divergencias nos 1.722 registros identificados. Suplemento IDs versao 1 recebeu dois PASS; suplemento final versao 2/global recebeu outros dois PASS, com escopos separados. CodeRabbit views concluiu com sete observacoes (cinco trivial/duas minor), triadas e delimitadas; Core final concluiu com findings 0, outcome completed_with_warnings preservado. GUI pessoal foi conferida na continuacao0.171; ver limites no novo relatorio.

## Rastreabilidade e limites

O JSON ao lado conserva origem, linha, hash, evidencia, ambiguidades e contratos indiretos. Textos privados completos permanecem somente nos arquivos locais de origem. Evidencia capturada de rodadas anteriores nao significa validacao nova nem aprovacao universal.

Os documentos anteriores ficam preservados como historico. Prevalece o comportamento estabilizado atual e o pedido humano posterior, sem rollback por contradicao antiga. Commits somente locais, sem assinatura nesta rodada, autoria humana configurada, sem push.

## Continuacao 0.171

GUI nativa conferida: About/X/Escape, Devin desligado atraves de periodos globais, periodo proprio preservado, Log nos dois empilhamentos e Undo pelos botoes. Preferencias restauradas semanticamente; descoberta conservou agy/bito/opencodex no inventario conhecido, sem escrita direta de restauracao. Sete valores visiveis por build iguais ao SQL.

F13 corrigido no7fc4333: o relatorio anterior afirmou incorretamente OpenCodex desligado. Dados o ligavam automaticamente. Agora gateway exige selecao explicita nos paineis/Indicadores/modelos; inventario bruto e SQLite completos. 53testes/7suites, lint/diffcheck; CodeRabbit0issues e suplemento GLM/KimiPASS. Total12pareceres/oitoPASS/quatroinconclusivos, sem reinterpretacao.

Build218/0.171.0 entregue em /Applications; GUI opt-in/Undo confere delta1724070 com SQL. Manifesto64422=SQL/quick_checkOK;175Devin preservados. Inventario150SQLite sem nova ponte para identidade/horario historicos. Ver VALIDACAO_0.171.md/EVIDENCIAS_0.171.json. Proxima atividade: proveniencia individual e politica de camadas com prova, demais fontes pendentes no backlog.

## Continuacao0.173

DeepSeekV4.0Flash/V4.1Flash/V4.0Pro separados; aliases temporais apenas na rota nativa comprovada. Originais/fingerprints/JSON desconhecido conservados, resolucao versionada no SQLite e backup; migracao sem fontes testada.184testes focados, lint18Swift e GUI=SQL. Build220 instalado/assinatura/hash/AboutX; preferencias restauradas. Copia717651linhas com hash de campos originais igual;5216DeepSeek reais/chaves/base e dezBLOBs preservados. Codex mudou durante leitura e dados anteriores foram preservados, failedTools nao vazio.

CodeRabbit sete sugestoes triadas, completed_with_warnings e hash final nao atestado. GLM/Kimi novos timeout260s, zero novos pareceres. PendentesP23sobreposicao vertical eP24evidencia individual para59aliases, alem da fila ampla anterior. Proxima atividade: slice visual e prova de aliases; nao apagar fontes que contem campos ainda nao capturados.

## Continuacao 0.174

P23 entregue: eixo nativo omite somente textos que colidem, sem retirar barras/valores/nomes da legenda e acessibilidade. Legenda PNG em linhas usando WrapLayout existente; GUI com rolagem. Seis testes focados, quatro renders 560/1100, 14 valores sinteticos identicos, quatro totais DeepSeekGUI=SQL. Core/schema/leitores sem mudanca; 5.216 DeepSeek e dez BLOBs preservados; manifesto65.434=SQL, failedTools vazio, quick_checkOK. Hoje/preferencias restaurados por Undo. Build221 instalado/dc35bef, arm64/assinatura/hash/AboutX. CodeRabbit0findings/completed_with_warnings, hash final nao atestado; nenhuma nova chamada Pi/OMP. P25 registra captura do About trocada para janela principal durante carga, causa ainda nao isolada; apos carga funciona. Proxima atividade: reproducao dirigida desse interleaving e evidencia para aliases incertos. Fila ampla permanece parcial.
