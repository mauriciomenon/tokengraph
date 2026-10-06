# DeepSeek e historico SQLite 0.173

Pedido: identificar versao real ou declarada de Flash/Pro, verificar aliases por data e rota, conservar evidencia tecnica para uso futuro sem depender das pastas de origem e validar somente caminhos tocados.

| Item | Antes | Depois e estado |
| --- | --- | --- |
| Modelos | Alias DeepSeek sem distincao temporal | V4.0 Flash, V4.1 Flash e V4.0 Pro separados; entregue no escopo comprovado |
| Aliases | Mesmo nome podia unir versoes e provedores | Regra por rota nativa, data UTC e precisao; builds Nvidia e IDs Go independentes; entregue |
| Selecao e pinos | Preferencias antigas dependiam do nome bruto | Alias antigo expande versoes associadas; desligar V4.1 preserva V4.0; Undo recomposto; entregue |
| SQLite | Sem conclusao de versao rastreavel | modelResolution com canonicalModel, basis, evidence e ruleVersion; tres colunas virtuais consultaveis; entregue |
| Evidencia futura | Parte dos campos tecnicos de registro nao capturada | Whitelist ampliada para model/version/revision/provider/api/fingerprint/finish_reason/response_id; JSON tecnico e campos desconhecidos de usage conservados; entregue para dados capturados |
| Fontes apagadas | Reavaliacao poderia depender de novas leituras | Historico anotado e recuperado com sources vazio, backup atualizado; teste isolado e copia real aprovados; fontes reais nao apagadas |
| Revisao externa nova | Dois pareceres solicitados | Duas tentativas Pi/GLM/Kimi terminaram por timeout, zero conclusoes; parcial |

## Regra e fontes

A documentacao primaria atual registra a introducao de V4.1 Flash em 2026-09-10 e os aliases nativos `deepseek-flash`, `deepseek-v4-flash` e `deepseek-v4-flash-vision-exp`. A noticia inicial previa redirecionar Pro depois de 14/09; atualizacoes e precos atuais retiram essa premissa: V4 Pro continua separado. A hora da mudanca dos aliases antigos nao foi comprovada. O horario de faturamento nao foi usado como horario de roteamento. Fontes: [updates](https://api-docs.deepseek.com/updates/), [precos](https://api-docs.deepseek.com/quick_start/pricing-details-cny/), [noticia inicial supersedida](https://api-docs.deepseek.com/news/news260910/).

Alias nativo antigo em 10/09 fica marcado como transicao 4.0/4.1; a partir de 11/09, dentro da janela verificada ate 06/10 inclusive, resolve para V4.1. Nome explicitamente V4.0 e builds fixos nao recebem essa troca. Pro V4 resolve V4.0 Pro. Rota sem contrato e horario nao individual nao recebem certeza inventada. [Nvidia](https://build.nvidia.com/deepseek-ai/deepseek-v4-flash) e [OpenCode Go](https://dev.opencode.ai/docs/go/) mantem IDs/contratos proprios. Modelo explicitamente distinto na resposta prevalece; effectiveModel igual ao nome original pode ser fallback e nao atesta backend.

A conclusao e separada do dado original. `model`, qualifiedModel, provider, requested/session/effectiveModel, IDs, contadores, timestamps auxiliares, precisao, rawUsageJSON/sourceUsageJSON, custo/duracao e metadados desconhecidos existentes continuam preservados. As colunas resolved_model/model_resolution_basis/model_resolution_evidence derivam do JSON. Nao duplicam verdades independentes. A gravacao resolve depois de mesclar evidencia da linha, dentro da mesma transacao; cancela/rollback conserva o estado anterior. Anotacao obsoleta deixa de existir quando a regra nao se aplica. Nenhuma identidade ou fingerprint foi substituida pelo nome exibido.

SQLite e o arquivo historico ativo; nao voltou a cache binario. Os BLOBs legados sao evidencia preservada dentro do SQLite. O enriquecimento nao garante que campos nunca capturados possam ser reconstruidos depois de apagar sua fonte. Nenhum prompt ou credencial foi acrescentado ao espelho. Sem apagamento de fontes nesta rodada.

## Provas locais

184 testes focados em dez suites passaram em0.741s. Filtro: DeepSeekModelTests, DeepSeekArchiveTests, SeletorModelosTests, ArchiveProvenanceColumnsTests, RotaModeloTests, TemporalQualityTests, AggregationTests e SkillTests. Dez metodos novos cobrem versoes/limites UTC/rota/build/response/fingerprint, seletores/pinos/Undo, metadados futuros, migracao sem fontes, backup, idempotencia, merge e anotacao obsoleta, cancelamento e falha antes de COMMIT. A ultima alteracao preventiva explicita ruleVersion recebeu nova execucao somente dos dez testes DeepSeek, duas suites,0.131s. Strict SwiftLint dos18 Swift files: zero violacoes; diff check aprovado. Nao houve suite completa ou scanners pesados.

O RED reproduziu a omissao antiga. Erros intermediarios de compilacao foram corrigidos (qualificacao de floor, argumentos da fixture e enum ColorMode); esses intentos nao contam como aprovacao. O primeiro link do probe isolado falhou por objetos zstd faltantes; nenhum banco foi migrado nesse intento.

Copia real:717.651 linhas, quick_check OK. Hash de todos os campos nao virtuais de usage_events, retirando apenas a nova conclusao modelResolution do JSON: `78d87e041c72449435e3d75ff1804fd7383dced77c4eb2246cb9cf6ac5f7c0aa`, identico antes/depois. Anotacao das5.216 linhas DeepSeek manteve TOTAL1.554.460.617. Reabertura com sources vazio carregou64.986 eventos; migracao inteira com schema/backup20.079s; repeticao sem alteracoes0.263s. Nao e benchmark SQL isolado nem certificacao de todas as fontes.

| Conclusao ativa na copia | Eventos | TOTAL |
| --- | ---: | ---: |
| V4.0 Flash declarado | 118 | 64.571.765 |
| V4.0 Pro declarado | 474 | 57.950.360 |
| V4.1 Flash declarado | 379 | 183.538.598 |
| V4.1 Flash por alias oficial | 4.186 | 1.233.884.310 |
| Transicao 4.0/4.1 | 58 | 14.443.427 |
| Alias sem rota comprovada | 1 | 72.157 |

App instalado: as5.216 chaves DeepSeek e17 campos basicos conferem com baseline, SHA256 `93453e49561847f3d7cabd790024a9811b4ed1014acef95d7e1316230f48f048`. Cinco BLOBs snapshot e cinco content continuam iguais aos da copia inicial. Manifesto65.050=SQL65.050, archive717.715 apos importacao normal, quick_check OK. `failedTools=[codex]`: arquivo da sessao ativa mudou durante leitura, snapshot anterior conservado e warning objetivo. Esse estado nao foi omitido nem tratado como importacao limpa.

GUI nativa no periodo06/09 15:55:15.365631 a06/10 mesmo horario UTC-3: V4.1 Flash1.417.422.908; V4.0 Flash57.108.574; V4.0 Pro55.505.153; transicao14.443.427, todos iguais ao SQL. O alias72.157 permanece no inventario/SQLite e abaixo do corte, sem pino. Desligar V4.1 remove sua serie e conserva V4.0; Undo restaura. Uma importacao simultanea acrescentou Devin e moveu a ancora durante o clique, portanto nao se afirma total global identico atraves dele. Segundo Undo restabeleceu Hoje e escolhas originais; comparacao semantica inclui Sets do inventario, sem escrita manual nas preferencias. Sobre0.173/X/retorno a janela principal conferidos, screenshot versionado. Grafico pessoal local em/tmp, nao enviado aos modelos.

Instalado /Applications/TokenGraph.app0.173.0/build220, arm64, fonte5821f9b. Build release empacotado; assinatura deep/strict e binario fonte=copia SHA256 `cae4cca2d481ea8c3d6a87a9294d82aaeb1afa439cd2c68ce15efcb183cef713`. Smoke automatico do pacote desativado; abertura e verificacao nativa executadas separadamente. CPU instantanea0.0%, RSS854.656KiB depois de dez minutos, stderr0bytes. Essa amostra nao substitui perfil prolongado/footprint.

## Revisoes e limites

Skills diagnosing-bugs, database-migrations, external-model-audit-coordinator, SwiftUI expert recuperada e plugin CodeRabbit usados. Documentacao primaria pesquisada; auditorias locais de fontes e consumidores separadas. SwiftUI expert recuperada do backup por ausencia na arvore ativa; referencias adicionais ausentes, sem APIs novas nesta rodada.

CodeRabbit CLI0.8.2: duas revisoes nativas, sete sugestoes (tres minor/quatro trivial), exit0, outcome completed_with_warnings, mensagem unverified findings. Fixados stale annotation, ruleVersion explicito, nome do cache e pinos resolvidos. A sugestao de missingOnly em toda gravacao foi rejeitada: congelaria conclusoes apos enriquecimento de evidencia. Limite UTC<07/10 equivale a ate06/10; fixture independente do limite foi conservada. Codigo mudou durante essa revisao, que nao atesta o hash final. Logs NDJSON originais/hashes/deltas constam no JSON.

Pi1.0.4/opencode-go confirmou GLM5.3 e KimiK3 no inicio, high solicitado e esforco efetivo indisponivel. Ambos260.03s/exit143, sem mensagem final, zero pareceres concluidos. Nao houve retries/ferramentas/mudanca de modelo visiveis nem dados pessoais no pacote. Packet/system e egress conferidos byte a byte; hashes fonte congelados antes/depois. Raw streams locais e hashes preservados; nenhuma inferencia de PASS pelo thinking parcial. Os14 pareceres anteriores nao sao validacao nova de DeepSeek.

Permanecem59 registros sem prova suficiente para uma unica versao, validade temporal da regra limitada a06/10 e skills sem rota individual. Label density no eixo vertical com14 modelos/pinos sobrepoe nomes: observado e registrado, nao corrigido neste slice. Pendencias anteriores,175 Devin incertos, outras fontes, camadas cliente/gateway e perfil prolongado continuam na fila. Sem fontes reais apagadas, novo SIGKILL, testes de energia, multiplataforma ou validacao pesada.

Codigo commitado localmente no5821f9b; fechamento documental em commit local separado, sem push/PR/branch/worktree/merge/reescrita. Proxima atividade: corrigir a sobreposicao vertical em slice proprio e obter evidencia individual para os aliases incertos; fila ampla continua parcial.
