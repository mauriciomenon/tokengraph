# Fila recuperada do TokenGraph

23 registros humanos do historico e dez turnos do anexo recuperados, sem erros de parse e sem lacunas no mapeamento. Pedidos recorrentes e confirmacoes nao sao novas features. A lista nao transforma respostas antigas ou contratos indiretos em pedidos novos.

## Atividades atuais

| Etapa | Atividade | Estado |
| --- | --- | --- |
| S1 | Recuperacao integral dos pedidos e registro persistente | entregue |
| S2 | SQLite: copias conflitantes, cobertura entre sessoes, overflow e reparo dirigido | em_correcao |
| S3 | Seletores: corte 1% e ferramentas em periodos proprios | em_correcao |
| S4 | Tres passagens externas e revisao do delta | pendente |
| S5 | Build 0.170, instalar app e validar GUI e banco | pendente |
| S6 | Commits locais atomicos e atualizar evidencia e fila | em_andamento |

## Pedidos humanos

| ID | Pedido | Estado | Evidencia e proximo passo |
| --- | --- | --- | --- |
| R01 | Levantamento aprofundado do estado do repositorio/codigo usando skills e varias passagens | parcial | Revisoes anteriores sao por escopo; nao ha certificacao universal do repo. |
| R02 | Pesquisar/evoluir limitacoes de fontes Electron/daemons, inclusive com.vorssaint.utils/clipboard/agent-prices.json | parcial | Preco/config/credencial/quotas nao comprovam consumo; fontes pendentes exigem contrato. |
| R03 | Compilar e entregar app em /Applications, conferir versao/arquitetura/copia e abertura | parcial | Entrega build213 documentada; nova rodada requer pacote do codigo corrigido e GUI. |
| R04 | Remover sufixo de esforco high tambem em Flash sem unir Flash/Pro/familias distintas | parcial | normalizacao existente encontrada; conferir seletor/graficos/skills/pinos/filtros atuais. |
| R05 | Commit local somente e um ou mais commits atomicos ao concluir cada etapa | parcial | Obrigacao recorrente; sem push/PR/branch/merge por inferencia. |
| R06 | Usar commits locais sem GPG nesta rodada preservando identidade e configuracaoGit | parcial | Permissao especifica presente; nao mudar identidade nem config global. |
| R07 | Revisar importacao inteira, background/janela/Quit e fechamento abrupto | parcial | Importacao depende do processo, semdaemon; ensaios SIGKILL anteriores nao provam energia/hardware/todos interleavings. |
| R08 | SQLite proprio como espelho historico ativo; migrar caches binarios integralmente preservandooriginais | parcial | SQLite ativo/BLOBs preservados documentados; historico semprova ainda limitado. |
| R09 | Preservar campos opcionais e desconhecidos uteis: reasoning,requested/effective/sessionmodel,IDs,tempo,custo,duracao/raw | parcial | Campos presentes quando comprovados; nao inventar dadoausente ou dizer todo schemafuturo coberto. |
| R10 | Corrigir TODOS problemas reproduzidos e riscos da Auditoria da importacao/persistencia | parcial | Auditoria e precorrecao; cada item necessita comparar codigo/evidencias posteriores, nao repetir findings como atuais. |
| R11 | Tres passagens com modelos EXTERNOS reais distintos de plugins/skills; tambem usar skills/plugins | parcial | Pi/OMP/Grok/GLM/Kimi reais antes documentados; nova rodada exige passagens do novo pacote. Falha/timeout/auth/quota naoPASS. |
| R12 | Usar outras rotas CLI reais pi/omp/hermes/opencode/claude/devin/cursor em vez de repetir so ferramentas falhas | parcial | Nem todoCLI tem isolamento valido; inventario prova controles antes de enviar apenas codigo sintetico. |
| R13 | Corrigir report/grafico temporal Devin minutoaminuto e investigar outras fontes com mesmo padrao | parcial | Horarioresposta/identity corrigidos documentados. Outrasfontes nao certificadas integralmente por minuto. |
| R14 | Distinguir materializacaonode.created_at do horario proprio metadata.created_at | parcial | Validadortemporal deve confrontar campossource/SQLite/agregacao semconfundir timestampsauxiliares. |
| R15 | Deduplicar copias Devin por identidade resposta sem apagaroriginais ou aposentar semprova | parcial | 175 registros incertos continuam preservados/naoreatestados; assinatura contadores nao e identidade. |
| R16 | Revalidar base como fonte->SQLite->agregacao->GUI, com campos extras permitindo verificacoes | parcial | Integrity_check e banco=backup nao comprovam conteudoautoritatitivo. Evidencias anteriores delimitadas. |
| R17 | Unir copias legadas divergentes e usar backupSQLite na recuperacao sem perdade metadata/duplaconsumo | parcial | Correcoes documentadas; fontes/BLOBs antigos devem continuar integrais, ensaioisolado pertinente. |
| R18 | Corrigir Hermes excesso de uma sessao ocultando saldo de outra | parcial | Saldo por sessao/eixos positivos documentado; confirmar fixtures/codigo atual semrepetirsuiteinteira. |
| R19 | Corrigir warning Charts Custom UnitPoint em AxisValueLabel anchor | parcial | Anchor nomeada entregue historicamente; warning automaticdimension diferente permanece aberto. |
| R20 | Validacao focada: nao rodar todos testes/gitleaks a cada rodada | parcial | Instrucao humana prioritaria sobre checklists genericos; suite/scanners apenas por risco/proporcionalidade. |
| R21 | Corrigir sincronismo/consistencia de botoes,selecao e periodos nao aplicados | parcial | Correcoes0.166 documentadas nao fecham queixa nova; reprodutores atuais sao obrigatorios. |
| R22 | Corrigir historicos de sessoes distintas com mesmo horario/consumo, preservando TOTAL20 e originais | parcial | Caminhogravacaohistoricadireta diferente de migracao/replay; nao usar fingerprint como identidade. |
| R23 | Continuar perfil/validacao e debug do software | parcial | Debug pedido amplo; GUI nao possui runtimeisolado suportado por flag; diagnostico sem dadospessoais porharness. |
| R24 | Recuperar toda fila perdida e corrigir muitos erros/inconsistencias do software | parcial | Pedidoatual abrange fila anterior, nao cancela requisitos; root integra repros/correcoes por slices. |
| H01 | Adicionar X de fechar no About, mantendo padrao visual | parcial | Codigo atual possui dismiss, xmark, Esc e acessibilidade Fechar. HANDOFF registra clique observado build213. Implementacao encontrada em codigo, mas fechamento integral exige evidencia atual na rodada. Revalidacao visual corrente pertence a rodada do root. |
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
| P07 | P2 | Rotulos23:00 e05/10 sobrepostos naextremidadedireita graficoempilhado |
| P08 | P2 | WarningAutomaticMarkdimension noempilhadoLog isolado semdefeitodadosprovado |
| P09 | P2 | StacksGUI e parses anterioresacapture/wholefiles/ClaudeResponseCopies semrepro |
| P10 | P2 | Perfil horas/energia/hardware/intercalacao multiprocesso nao certificados |
| P11 | P3 | TooltipVisivel omitefixadosextras; N+fixados explica6/8vs8/12 |
| P12 | P3 | MotorSwiftPMnative depreciado; futurobuildisolado swiftbuild |
| P13 | P2 | TempoZcode/historicoalto e filtrosantesparse exigemequivalencia produtor |
| P14 | P2 | PISourceexterna/GeminiJSONLnovos/CursorAgentbinario semschema |
| P15 | P2 | LeakasNSXPC/AppKit beta inconclusivos; naoremoveracessibilidade |
| P16 | P3 | ValidacaoIntel excluidausuario e Windows/Linux nao suportadosUI |
| P17 | P3 | Sugeridos exportpreview/ordenargrupos/maiscolunas eram refinamentoposterior, naoentregaobrigatorianova |
| P18 | P2 | Revisoesexternas falhasquota/timeout/auth nao contamPASS; instalacao/isolamentopendente |
| P19 | P3 | Bito/Qodo/Qlty/Sourceryintegracoeshistoricas semnovapedidopatchautomatico |
| P20 | P3 | Arraste real janela semevidencia; renderizacao minimo/largo naosubstitui |

## Falhas desta rodada

| ID | Prioridade | Falha | Estado |
| --- | --- | --- | --- |
| F1 | P1 | Escrita une identidade repetida com metadata conflitante | reproduzido |
| F2 | P1 | Cobertura legada retira consumo de sessao diferente | reproduzido |
| F3 | P1 | Validacao aceita agregado SQLite com overflow | reproduzido |
| F4 | P2 | Corte1% recalcula denominador apos desligar modelo | reproduzido |
| F5 | P1 | Ferramenta com dados no periodo proprio nao entra no painel | reproduzido |
| F6 | P2 | Geracao do descritor sem manifesto nao diferencia vazio legitimo de referencia alterada | limite_confirmado |

## Rastreabilidade e limites

O JSON ao lado conserva origem, linha, hash, evidencia, ambiguidades e contratos indiretos. Textos privados completos permanecem somente nos arquivos locais de origem. Evidencia capturada de rodadas anteriores nao significa validacao nova nem aprovacao universal.

Os documentos anteriores ficam preservados como historico. Prevalece o comportamento estabilizado atual e o pedido humano posterior, sem rollback por contradicao antiga. Commits somente locais, sem assinatura nesta rodada, autoria humana configurada, sem push.
