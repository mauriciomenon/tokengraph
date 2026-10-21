# TokenGraph — handoff e ordens do produto

Documento canônico para agentes e humanos. Em caso de dúvida, **este arquivo manda** sobre improvisação. Interface em pt-BR. Sem travessão (em dash) em UI ou títulos.

**Plano obrigatório em andamento: `docs/PLANO_ARQUITETURA.md`.** O banco é a fonte de verdade (o usuário vai apagar as fontes). Seguir os passos na ordem, marcar cada um ao concluir e não regredir: nada de regravar ou reler o histórico inteiro a cada recarga.

## Importacao e SQLite 0.161 a 0.177

Regras que valem daqui em diante. Pendencias abertas em `RECOVERY_BACKLOG.md`.

- Persistencia ativa: `usage.sqlite3` em Application Support (schema 2, `UsageSnapshot.currentVersion = 19`) com backup diario em `~/.tokengraph/usage-backup.sqlite3`. Os caches antigos ficam como BLOB de evidencia, nao como cache ativo. Fonte removida nao apaga consumo ja importado.
- Nunca inventar identidade, horario ou versao de modelo. Registro sem prova propria fica preservado e nao e redistribuido por vetor, ordem ou horario de node.
- Modelo solicitado, configurado e retornado sao campos distintos; um nao substitui o outro.
- Devin usa o horario de `chat_message.metadata.created_at` e identidade sessao/mensagem.
- DeepSeek: V4.0 Flash, V4.1 Flash e V4.0 Pro separados por nome, rota e data.
- Pi: `responseId`/`parentId` preservados; modelo selecionado separado do retornado.
- OpenCodex (gateway) so entra nos totais com selecao explicita. Selecionar cliente e gateway juntos pode contar o mesmo consumo duas vezes.
- Mudanca no que um leitor produz exige subir a versao: `readerVersion` do leitor (Devin, Pi, DSH invalidam so a propria fonte) ou `UsageSnapshot.currentVersion`.
- Avisos de precisao temporal foram retirados por ordem do usuario (0.177). Nao recolocar em painel, PNG, Indicadores, tooltip, dialogo ou configuracao. Os metadados continuam no SQLite.
- Importacao roda enquanto o processo existe: fechar a janela mantem, Sair encerra. Sem daemon.
- Erros de leitura aparecem no titulo da barra (bola vermelha a esquerda de TokenGraph; clique abre o registro circular de ate 300 erros, `~/Library/Application Support/TokenGraph/erros.json`). So erros, em linguagem de gente; aviso temporal continua proibido. Tempo limite tem segunda tentativa automatica antes de virar erro.
- Backups internos do projeto ficam em `.build/backup/` (ignorado pelo Git), com timestamp ISO no nome. Nunca apagar dados fora do repositorio.
- Antes de apagar fontes para liberar disco: abrir uma vez um build a partir de `5b0745b` e esperar a recarga terminar (a primeira rele o Codex inteiro, ~8 min) e conferir que nenhuma ferramenta ficou com falha. Depois disso o consumo e os metadados ficam no SQLite. Ficam fora dele: skills (`~/.tokengraph/skill-usage-cache.json`, retido mesmo sem fonte) e Cursor (vem da API). O backup `~/.tokengraph/usage-backup.sqlite3` so e renovado a cada 24 h.
- Auditoria no banco: queda de eventos ou tokens, ou salto acima de 25% com aumento tambem da media por evento (ferramenta com mais de 1 M tokens; uso novo com eventos novos nao alerta), vira alerta nos erros; queda so sai de aberto quando o total volta ao anterior; o backup `-antes-perda` e feito antes de uma gravacao que perde dados.
- `sourceUsageJSON` igual a `rawUsageJSON` nao e gravado (null ou ausente = igual); colunas derivadas leem `COALESCE(source, raw)`. Ao fundir dois brutos diferentes, gravar o original explicitamente.
- Codex: copia do historico do pai descartada pela janela de 1 s; usar o arquivo do pai como prova e proibido (inflou 21 B tokens).
- Devin incremental (0.206): `DevinDelta.swift`. As marcas ficam em `devinRows` sob chaves reservadas (prefixo U+001F: `marks` e `s:<sessao>`), o indice por linha usa `DevinLoader.withoutMarks`. Plano: `deltaPlan` (maior `row_id`, contagem ate ele, marca por sessao) manda reler linhas novas, linhas das sessoes cuja marca mudou e linhas sem identidade; o resto vira linha-sombra com a assinatura do cache e a montagem (`assemble`) segue igual. Volta a leitura completa se: linha apagada (contagem ate o maior id antigo mudou), mensagem de sessao sem registro, mais de 400 sessoes ou linhas sem identidade a reler, schema sem `row_id`/`last_activity_at`, ou mais de 24 h (`fullReadInterval`) desde a ultima completa. Premissa conferida no banco real: em todas as 46 sessoes `last_activity_at` >= ultima mensagem. Prova: `TG_DEVIN_INCREMENTAL=1 TG_DEVIN_DB=<copia> swift test -c release --filter realDevinIncremental` (copia com `sqlite3 sessions.db ".backup copia.db"` e `PRAGMA journal_mode=DELETE`, senao o carregador faz uma copia consistente a cada chamada); 18,6 s -> 0,37 s, identico.
- Codex incremental (0.207): `CodexLoader.modernReusePlan` relê so o arquivo moderno alterado e reaproveita os demais se nenhum id que ele entregava antes sumiu (o cache guarda os trechos depois da deduplicacao: id que some pode devolver o evento a um irmao que o descartou). Arquivo moderno removido, sem selo ou com id perdido volta a leitura completa. Prova: `TG_CODEX_INCREMENTAL=1 swift test -c release --filter realCodexIncrementalMatchesFull` (primeiro, meio e ultimo moderno: identico a leitura completa, 0,25 a 0,4 s contra 46 a 49 s).
- Zcode (0.208): transcripts lidos em paralelo (`ZcodeTranscripts.swift`, mesmo `ParallelSlices` do Claude); 6,7 s -> 3,7 s, saida identica a referencia (`TG_LOADER_BASELINE=zcode`, `.build/baseline-zcode.json`). O banco do Zcode (346 MB) nao muda desde 9/10; Cursor (3,7 s) vem da API e nao foi mexido.
- Registro de erros (0.209): `ErrorLogView` tem Copiar tudo e Exportar (`ErrorLog.exportText`) e, com alerta da conferencia ativo, Marcar como conferido (`UsageStore.acknowledgeAuditAlerts` grava em `usage_audit_ack`; `recentAuditAlerts` ignora os conferidos, o historico em `usage_audit_alerts` fica). Regressao real corrigida: a janela Indicadores tinha avisos por ferramenta com texto selecionavel (`2c6b9e5` os retirou) e o registro que entrou no lugar nao deixava copiar.
- 0.210: Reabrir segue `UsageStore.panelOrganization` (criterio do ultimo Organizar; `setCustomPanelOrder` volta a `.settings`). Codex: janela de 1 s conferida com `Scripts/codex_replay_window.py` em 1.149 filhas (copia sempre < 1 s, 1a chamada real >= 2 s; o unico registro entre 1 e 2 s nao tem consumo). Nao trocar a janela por encadeamento: uma sequencia de chamadas rapidas poderia ser descartada como copia.
- 0.211: Devin detecta edicao em linha antiga a cada recarga: `tg_fp` (`SQLiteFingerprint.swift`, registrada em toda sessao de leitura) hasheia todas as colunas de `message_nodes` menos `row_id`; as impressoes ficam em `devinRows` sob `\u{1F}fp:` (pedacos de 1.024 linhas + marcador `\u{1F}fp:v`; cache sem marcador faz leitura completa). `deltaPlan` rele as linhas com impressao diferente e volta a leitura completa se uma impressao antiga sumiu. Real: completo 22,3 s, incremental 1,2 s, identico. `fullReadInterval` volta a 24 h. O custo de 10 a 19 s que eu atribuia a leitura era cache frio do sistema (quente: 0,4 s com ou sem mmap).
- Codex (0.211): prova de copia por identidade do uso foi testada e REJEITADA: 16% das copias nao existem no pai (compactacao) e 16 chamadas reais de subagentes tem o mesmo (last, total) do pai. A janela de 1 s fica. Sondas: `Scripts/codex_replay_window.py`, `TG_CODEX_FILE=<arquivo> swift test -c release --filter realCodexFileEvents`.
- 0.212: conferencia visual FEITA com `kimi-cu` (launch_app, get_app_state em modo image/ax, click por indice AX; clique por coordenada falha com screenshot_id velho e o popover do registro fecha ao perder o foco: use `activate_window`). Corrigidos: foco inicial no titulo do primeiro painel (`ContentView` tira o foco do NSTextView), datas pt-BR no registro e nos Indicadores, botoes do registro em linha propria. A oddidade do eixo X (rotulos `18:00` do dia anterior e `13/10`) foi corrigida na 0.213: `ChartTimeAxis` recebe a faixa desenhada (`faixaDesenhada`), nao o dominio com folga; teste `EixoBarraForaDoPeriodoTests`.
- Recarga medida no app real (pacote 0.206.0): ciclo normal 2,7 s (antes 20 a 30 s), primeiro ciclo da versao 14,8 s. Custo por recarga que ainda existe (medido 12/10): Codex (resolvido na 0.207, ver acima); OpenCode 2,5 s sempre; Claude 1,7 s; historico para reconciliar 2 s; carga do snapshot 4-5 s; gravacao 5,5-8,7 s com ~32 mil dos 242 mil eventos fora do reaproveitamento. Arquivar conversas nao perdeu dado: backup de 11/10 23:30 tem 240.742 linhas ativas, todas presentes agora (241.254); revalidacao contra 9/10 sem ferramenta com menos linhas.
- Erros (0.206): alerta da auditoria NAO e falha de leitura. Tem origem "Conferencia do banco" (`ErrorLog.auditSource`) e canal proprio (`RefreshOutcome.auditAlerts`, `UsageArchive.auditAlerts`); entra no registro uma vez (`ErrorLog.record`) e so fica ativo enquanto a regra de `UsageArchiveAuditAlerts.swift` o mantiver em aberto (texto traz "alerta de dd/MM HH:mm"). `legacyWarnings` so devolve falha da importacao legada. O registro `erros.json` antigo nao foi apagado.
- Suite completa verde (1.054 testes com `swift test --no-parallel`; em paralelo, sob carga, os de cancelamento de recarga falham por tempo). SwiftLint estrito NAO esta zerado: 86 avisos antigos (ex.: `DataAuditTests`, `ArchivedSpanWriteTests`, `UsageRefresh`, `UsageArchiveBackup`); os arquivos da 0.204 estao limpos. Conferir com `swiftlint lint --strict`.
- Claude: arquivos lidos em paralelo (`ClaudeLoader` + `ParallelSlices`), unidos na ordem da lista; recarga 2,6 s -> 1,7 s no historico real (5.734 eventos, mesmo total). Sonda: `TG_CLAUDE_PROBE=1 TG_CLAUDE_ROUNDS=3 swift test -c release --filter realClaudeLoadProbe` (imprime a soma dos totais para comparar antes e depois).
- Agy: o modelo vem so do ultimo bloco `<USER_SETTINGS_CHANGE>` com a frase exata `Model Selection from X to Y` (antes pegava o primeiro " to " de qualquer mensagem e gravou texto de prompt como modelo). `AntigravityCLILoader.readerVersion` e `agyReaderVersion` invalidam so o Agy; as linhas antigas sao aposentadas por identidade. Sessao sem nota de troca fica com modelo vazio (correto, nao inventar). Trava geral `ModelNameCheck.isPlausible` em `TokenEvent.init` (descarta quebra de linha, JSON, mais de 8 palavras ou 100 caracteres; log so com o tamanho, nunca o texto); OpenCode com modelo em JSON usa o `id`.
- Paineis: nunca dois do mesmo tipo (`addPanelOnce` rola ate o existente ou reabre o fechado). Organizador automatico nos tres pontos de cada painel (`PanelOrganization`: configuracoes, formato, dados). "Excluir este painel" apaga painel e configuracao, nao os dados; o X apenas fecha. Reabrir ignora o criterio do organizador (decisao).
- 0.214 origem do uso: `UsageOrigin.swift` classifica cada evento em uso direto, automacao, proxy ou proxy + automacao pela evidencia ja gravada (Cursor `Automation ID`/`Cloud Agent ID` no `rawUsageJSON`; Claude `entrypoint` `sdk-*`; Codex `originator: codex_exec` e `model_provider` diferente de `openai`, ex.: `claude-tap-openai`; Grok `session_kind: headless` do `summary.json`, capturado no `recordMetadata`; rota `opencodex` ou proxy local conhecido em `provider`). Gravado em `metadata.usageOrigin` como `"<proxy>|<automacao>"`, ausente = direto; coluna derivada `usage_origin`. A ferramenta do evento nunca muda. Fingerprint nao inclui metadata: a anotacao nao aposenta linha. `UsageArchiveOrigins.swift` anota o historico na abertura e em cada gravacao (primeiro passe por `UsageOrigin.ruleVersion` em todos os candidatos, 3,4 s no banco real; depois so `change_seq` maior que `usage_origin_state.seq`, 7 ms). Regra nova: subir `ruleVersion`. Barra lateral: secao Origem (`settings.disabledOrigins`, filtro aplicado em `activeEvents`; `toolEvents` e o conjunto antes do filtro). Graficos `stackedOrigins` e `stackedOriginDetails` reaproveitam `StackedModelChart(originDetailed:)`. Conferido contra o backup `.build/backup/2026-10-14T143000-usage-antes-origem.sqlite3`: 313.978 linhas comuns com identidade, tokens, modelo, data e estado iguais. Sonda: `TG_ORIGIN_PROBE=<copia> swift test --filter realOriginProbe`.
- 0.214 outros: DeepSeek `deepseek-v4-1-flash` (rota Devin) vale `v4.1` (`DeepSeekModelResolution.ruleVersion = 3`). Pasta so com `skills/`, `plugins/` e afins nao prova ferramenta instalada (`ToolID.hasToolContent`). CC Mirror e Qoder lidos por `ClaudeLoader(tool:)` nas raizes canonicas (identidade `requestId:messageId`); origens customizadas seguem no leitor generico. CodeWhale e Qoder tem so `total_tokens: 0` hoje (0 eventos e correto). O OpenCodex grava o mesmo pedido que omp e pi registram (429 de 435 casam em OUT e 120 s): por isso o gateway continua fora dos totais por padrao.
- ATENCAO: `Scripts/package_app.sh` faz smoke test abrindo o app no banco REAL. Migracao nova roda ali; fazer backup em `.build/backup/` antes de empacotar.
- 0.215: leitores sem campo proprio no snapshot tem versao em `UsageSnapshot.currentReaderVersions` (Grok, CC Mirror, Qoder): fonte sem mudanca reaproveitava a leitura antiga e a 0.214 nao chegava ao banco. Troca de leitor que muda a identidade precisa declarar a antiga em `supersededSourceEventIDs` (CC Mirror tinha `<sessionId>:<id>` e ficou em dobro no historico; corrigido). Conferido no banco real: Grok 6 headless + 10 diretos, mesmo total; CC Mirror 2 respostas.
- 0.216: Acumulado por modelo (`ChartKind.cumulativeModels`) reaproveita `ModelLineChart(cumulative:)` com `Aggregation.cumulativeByModel` sobre os blocos densos; limite de modelos de `modelBarLimit`. Skills por modelo entrou na grade Adicionar (16 tipos, numero par).
- 0.217: `Aggregation.identityModel` e o nome que entra no fingerprint e NAO pode mudar (linha sem id da fonte, como o Bito, tem a chave pelo fingerprint); ajuste de nome exibido vai em `normalizedModel` (fornecedor com ponto, `displayProviderPrefixes`, caminho do Fireworks). Cores de origem por `UsageStore.originHex` (`Palette.distinctHexes` na ordem canonica do historico); rotulo detalhado curto pela ferramenta da automacao (`UsageOrigin.detailTitle`).
- 0.218: Devin informa trechos identicos ao cache (`DevinLoader.unchangedSpans`, igualdade completa casada por `sourceEventID`) nos dois caminhos com cache; o gravador deixa de regravar ~20 mil eventos por ciclo. Evento refeito traz o JSON bruto e nunca casa com o do cache, entao nada que mudou deixa de ser gravado. Testes de cancelamento de recarga falham em paralelo sob carga: conferir com `swift test --no-parallel`.
- 0.219: Claude guarda em memoria os registros por arquivo (`ClaudeLoader.recordCache`, chave ferramenta+caminho, carimbo `UsageCache.checkedStamp` igual antes e depois da leitura) e a fusao por resposta (`ClaudeResponseCopies.mergedCache`, reaproveita quando os blocos sao iguais). O custo era a fusao (`preservingMetadata` codifica e decodifica JSON por bloco), nao a leitura: 3,1 s para 0,04 a 0,17 s no historico real, mesmo total. Cache so em memoria, por processo.
- 0.220: historico para reconciliar incremental: `UsageDisplayHistory(changes:)` com `UsageArchive.reconciliationChanges` (metadados completos, so ferramentas de `reconciledTools`, delta por `change_seq`). Banco real: identico a `UsageArchive.events(tools:)` (41.568 eventos), 2,0 s para 0,018 s.
- 0.221: o cache de registros por arquivo do Claude (0.219) foi retirado e a fusao guarda so `grupo.hashValue` + evento (medicao direta: ~160 MB a menos que guardar os blocos). Claude por recarga: 1,3 s. ATENCAO ao medir memoria: a PRIMEIRA abertura de uma versao nova rele tudo e deixa o footprint ~300 MB maior (1.148 a 1.221 MB); comparar sempre na segunda abertura (`footprint -p <pid>` depois do primeiro ciclo): 0.218 830 MB, 0.221 800 MB.
- 0.222: correcoes da revisao externa (Codex gpt-6-astra max, Cursor; saidas em `.build/revisoes/*-0221.txt`). CC Mirror/Qoder: `ClaudeLoader.clientIdentity` (com `requestId`: `<pedido>:<id>`; sem: o id da mensagem; o mesmo id em sessoes diferentes e copia da mesma resposta, como no Claude). `superseded` leva SO `<sessao>:<id>` da propria linha (sessao da mensagem ou do envelope); id puro nunca (aposentaria resposta de outra sessao). `clientReaderVersion = 3`. `UsageDisplayHistory.read` confere o inode do banco antes e depois e rele tudo ate ele ficar estavel (a recuperacao grava por escrita atomica): cursor `change_seq` so vale para o mesmo arquivo. Grok: `summary.json` entra nos carimbos (`UsageSources.isStampedEvidence`) e resumo ilegivel lanca erro. Fusao do Claude: `ClaudeResponseCopies.Signature` (hash + blocos + tokens). Leitura das telas sem a coluna `usage_origin` (banco anterior lido pelo atalho somente leitura) usa NULL. Revisoes: Codex gpt-6-astra max (3 rodadas, ultima sem achado pendente), Cursor CLI, omp (zai/glm-5.3: nenhum problema grave); omp e Codex divergiram sobre declarar id puro como substituido: ficou o do Codex (nunca, para nao perder consumo). Hermes (gateway em manutencao), Grok (limite gratuito), pi e OpenCode (limite do plano Go; OpenCode tambem com erro interno `yield*y.callback`) e Devin (parou no meio) nao concluiram revisao.
- Pendente (0.222): 0.222.0 instalada em /Applications com `ditto`. As ~35 pastas so com skills apontadas pela auditoria de skills (`~/tmp/skills-audit-2026-10-14-completo.md`) nao foram apagadas: decisao do usuario.
- Historico (0.213): 0.213.0 instalada em /Applications com `ditto ~/git/tokengrafos/TokenGraph.app /Applications/TokenGraph.app` (sem `mv`; o guard barra `mv`). Release v0.213.0 publicada com zip e dmg no GitHub e no GitLab por `gh release create` e `glab release create` (comandos em `.clawness/handoff.md`; `gh` e `glab` liberados pelo usuario). Acumulado por modelo (`ChartKind` novo, por ultimo); OpenCode 2,5 a 3 s, Claude 2 s, Cursor 3,7 s (API) e Zcode 3,7 s ainda sem leitura incremental. Rotulos "Compactor (Luna)" e "GPT-5.6 Luna Medium Thinking" do Devin conferidos: vem da fonte (`modelOrigin: response_dimensions`), legitimos. Conferencia visual feita na 0.212/0.213 (ver acima); nao exercitados na tela: botao Exportar do registro, Marcar como conferido (so com alerta ativo) e o organizador por criterio no menu dos tres pontos.
- Tags anotadas `v0.159.0` a `v0.202.0` criadas no ultimo commit em que `version.env` tinha cada versao (`.build/mapa_versoes.sh`, `.build/criar_tags.sh`), publicadas em GitHub e GitLab. `0.158.0` nao tem tag: nunca teve commit proprio. A `v0.76` local difere da remota e nao foi tocada.
- Copia das fontes do Claude antes de apagar: `.build/backup/2026-10-12T132500-claude-projects.zip` (405 arquivos, conferido).
- Pendente de conferencia visual (so no app aberto): eixo X do grafico por modelo com colunas estreitas. A exportacao PNG nao mede a largura, entao nao reproduz o caso.
- Detalhe de cada rodada: historico do Git ate a tag `claude-inicio`.

## Rodada local 0.160

- Persistencia agora usa historico SQLite proprio em `usage.sqlite3`, separado do indice das fontes atuais. WAL/FULL, schema v1, snapshot v13, transacao por lote e backup em `.tokengraph/usage-backup.sqlite3`. Fonte removida nao apaga consumo importado; agregados substituidos ficam arquivados sem dupla soma.
- Reasoning, cache read/write, modelo solicitado/servido/origem, identidades, proveniencia, duracao, custo e uso bruto limitado sao opcionais e preservados quando fornecidos. Metadados parciais nao apagam campos anteriores. Modelo selecionado nao prova modelo servido.
- Preferencias com leitura estrita, backup/recuperacao registrados, gravacao imediata e conflito entre instancias. Overflow e dados invalidos viram erro; fila de bootstrap, remoto seletivo, cancelamento e retry de save foram estabilizados. Importacao pertence ao Store: fechar janela conserva o processo; Quit termina, sem daemon externo.
- Fontes SQLite usam uma transacao de leitura por callback e nao abrem a fonte READWRITE. O antigo fallback READWRITE/query_only descrito na 0.154 foi substituido. Banco checkpointado sem WAL/journal admite copia temporaria somente com stamps estaveis e quick_check.
- Reconciliacao parcial consulta o historico em seis ferramentas. Hermes inclui rota de cobranca na identidade; Devin distingue mensagens do mesmo request; Bito sem chave unica usa chave anonima. OpenCodex preserva IN/OUT inclusivos sem adicionar cache/reasoning outra vez.
- 626 testes em 49 suites e 15 interrupcoes do writer isolado passaram. Dados pessoais anteriores foram preservados e migrados, incluindo snapshot de 305.327 eventos que o app antigo depois reduziu a 70.821.

## Rodada local 0.159

- Regra de esforco cumprida tambem para nomes entre parenteses: `Gemini 3.8 Flash (High)` aparece como `gemini 3.8 flash`. A lista fechada da 0.37 continua vigente; Flash, Pro, versoes e anotacoes desconhecidas permanecem distintos. Loader e eventos brutos nao mudam; cache de uso continua v12.
- Preferencias antigas em disabledModels e pinnedModels sao comparadas pelo nome base. Habilitar remove aliases; undo restaura a lista anterior. Skills tambem agregam modelos normalizados em eventos de cache antigo, uma vez por nome bruto distinto.
- 556 testes em 43 suites passaram; CodeRabbit revisou 31 arquivos sem apontamentos nem avisos de conclusao.
- Build macOS arm64 0.159.0/b199 entregue em `/Applications/TokenGraph.app`, com backup, assinatura e SHA-256 iguais ao pacote local. About e fechamento conferidos; grafico real mostrou `gemini 3.8 flash`, TOTAL 3.001.799, preservando 56 eventos. Filtro Hoje restaurado apos conferencia temporaria de 7 dias.

## Rodada local 0.158

- Copilot: fonte detalhada `~/.copilot/session-store.db`, tabela `assistant_usage_events`, incluindo WAL. IN ja inclui cache; OUT e canonico, sem soma de reasoning. CACHE inclui read e write. `session-state/*/events.jsonl` reconcilia shutdowns por segmentos start/resume; `data.db` fica como compatibilidade legada, sem soma paralela de historico coberto. Contadores invalidos geram erro; acumulados incoerentes geram diagnostico.
- DSH: sessoes `~/.dsh/sessions` e espelho desktop `dsh-home/sessions`, em JSONL ou JSONL Zstandard, com dedup por sessao/mensagem. Fonte `assistant/message.data.usage`; stream e ledger nao sao parcelas adicionais. Cache v5 fornece fallback diario para cobertura sem transcript medido, preservando o dia local. IN inclui cache separado; reasoning nao aumenta OUT. Pacote oficial `facebook/zstd` fixado em 1.5.7, estatico, sem executavel Homebrew.
- Codex: eventos modernos `token_usage_record` por response_id, com dedup local e entre arquivos. Notificacoes legadas continuam cobrindo os trechos restantes. Acumulados thread/turn, banco state e espelhos nao representam consumo adicional. `sourceEventID` e `codexModernFiles` persistem identidade e controle do cache; ranges estaveis continuam reutilizaveis. Se qualquer arquivo moderno anterior mudar ou desaparecer, o conjunto moderno e relido para recuperar espelhos e validar conflitos.
- `UsageSnapshot.currentVersion = 12`. Descoberta e stamps cobrem banco novo, WAL, eventos e sessoes comprimidas. Horario SQL com espaco preserva UTC e hora, em vez de virar meia-noite.
- Pesquisa anterior corrigida: tabela vazia, pasta Electron ou busca por nome nao provam ausencia global de consumo. Claude teve tres blobs Blink/V8/Snappy integralmente decodificados sem contador numerico nesses objetos; replay completo do LevelDB permanece fora do escopo. MiniMax tem schema SQLite de consumo vazio no snapshot. gooeypi usa PI/OMP com uso real, mas sem atribuicao exclusiva a GUI. Kimi continua sem contador comprovado nos registros examinados.
- Validacao: 549 testes em 43 suites, dois fusos, smoke real e tres passagens CodeRabbit. GUI 0.158 confirmada, cache v12 sem ferramentas com falha, inventario com 31 eventos Copilot e um DSH. Capturas obtidas apos resolver erro temporario do CUA e isolar as duas copias do app.

## Rodada local 0.157

- **Agy com modelo** (`AntigravityCLILoader.modeloDaNota`): o passo nao traz o modelo; ele vem da nota `<USER_SETTINGS_CHANGE>` com `Model Selection` que o CLI grava no transcript. A nota vale do passo em diante (por-registro). O corte do nome e em ponto seguido de espaco, senao o ponto da VERSAO ("Gemini 3.8 Flash") corta o nome. Medido no app: `gemini 3.8 flash (high)`, 56 eventos, TOTAL 3,0M = cru (312.457 + 2.671.720 cache; OUT 17.622).
- **REGRA que faltou cumprir (0.153/0.154)**: mudanca no que o LOADER produz exige subir `UsageSnapshot.currentVersion` (10 -> 11). O carimbo da varredura olha somente os arquivos aceitos, entao o cache antigo continuava valido e o dado novo nao aparecia — sintoma: ferramenta com totaiS certos e campo novo (modelo) vazio.
- Consequencia de metodo: validar o loader contra o ARMAZENAMENTO AUTORITATIVO (banco/tabela do app de origem) e contra o que o APP MOSTRA, nao contra a propria saida do transcript.

## Rodada local 0.155

- **Copilot com loader**: `~/.copilot/data.db`, tabela `sessions` (totais acumulados por sessao: `total_input_tokens`, `total_output_tokens`, `total_cached_tokens`, `total_reasoning_tokens`, `model`, datas ISO8601). Um evento por sessao datado no inicio; cache no IN, raciocinio no OUT (`CopilotLoader`, `UsageSources.extensions(.copilot) = ["db"]`). A pasta era varrida so por json/jsonl e o banco ficava de fora.
- **Codex desktop = mesmo `~/.codex`**: rollouts com `cwd` dentro de `Application Support/Codex` aparecem em `~/.codex/sessions`, entao app e CLI compartilham o armazenamento e o loader do Codex ja cobre os dois (verificado no disco).
- **Claude Desktop**: a conclusao antiga de ausencia local foi ampla demais. A 0.158 distingue metadados recuperados de contadores nao confirmados no escopo decodificado; nao houve prova de ausencia global.
- **Apps Electron**: a conclusao antiga foi corrigida na 0.158. Codex compartilha armazenamento do backend, DSH tem sessoes comprimidas, MiniMax possui schema de uso e gooeypi usa backends externos. A pasta do shell nao representa todas as fontes do produto.

## Rodada local 0.154

- `AntigravityCLILoader` sem SQLite: varre `brain/` com `contentsOfDirectory` (nao pula pasta oculta) e le `<conversa>/.system_generated/logs/transcript.jsonl`. O `conversation_summaries.db` fica so como carimbo. Medido no app: Agy = 56 eventos (os passos com token do transcript).
- Ferramenta em `disabledTools` nao aparece nem consome: `agy` estava la. Regra de operacao: ao reclamar de ferramenta invisivel, conferir `disabledTools` ANTES de investigar loader.
- Banco WAL sem `-shm` (mimo, agy) nao abre em somente-leitura: `SQLite.withDatabase` ja tem a reserva leitura-escrita + `PRAGMA query_only`, que recria o `-shm`; a leitura com `immutable=1` e o caminho de inspecao manual.

## Rodada local 0.153

- Agy (CLI do Antigravity) com consumo: raiz = `~/.gemini/antigravity-cli`; a varredura aceita SO o `conversation_summaries.db` (indice de conversas) e o `AntigravityCLILoader` le o transcript de cada conversa direto pelo caminho (`brain/<conversa>/.system_generated/logs/transcript.jsonl`) — o transcript esta em pasta OCULTA e `FileWalker` usa `skipsHiddenFiles`, entao a varredura nunca o alcancaria. Campos: `created_at`, `input_tokens`, `output_tokens`, `cache_read_tokens` (cache SEPARADO do input: `TokenExtractor` passou a aceitar `cache_read_tokens`/`cache_creation_tokens`). Testes em `AntigravityCLITests`.
- Ferramenta em `disabledTools` (preferencias) nao aparece na sidebar mesmo com loader correto — conferir antes de acusar o loader.

## Rodada local 0.151

- Automatico de LINHA deixa de usar o passo por DURACAO (um ponto por dia numa semana = 7 retas, desenho anguloso) e passa por `SampleInterval.automaticoParaLinha`: o passo MAIS FINO da escada que ainda cabe na largura (>= 12 pt por amostra — semana 6/6 h, 2 dias hora a hora, mes 12/12 h), NUNCA mais grosso que a regra por duracao (periodo longo nao piora). Nenhum valor inventado: mesmo dado real, passo menor, e a legenda "Cada ponto cobre X" acompanha. Vale para linha, acumulado, o PNG e o fallback direto.
- "Linhas por modelo" passou a receber `intervaloEfetivo` (lia `panel.bucketInterval` direto e ignorava a decisao unica do painel).
- O seletor Intervalo e POR PAINEL (conferido no `panelLayout`: cada painel guarda o seu `bucketInterval`).

## Rodada local 0.150

- Eixo X de LINHA pelo mesmo caminho da barra: o `AxisValueLabel` do Charts ancora pela ESQUERDA no tick, entao o texto de linha saia deslocado meia largura para a direita (medido: 7 de 7 rotulos depois da correcao a 0..1 px). O texto sai do `chartOverlay` com `position(forX:)`, com `Aggregation.labelsInStride` (stride pela largura: sem o AxisValueLabel o Charts nao faz mais a contencao de colisao) e limite de meia largura nas PONTAS (o tick de linha cai na borda do dominio).
- Legenda do "Linhas por modelo" com o respiro de 16 pt (era o unico grafico temporal sem ele desde a 0.146).
- "Sobre TokenGraph" (sheet) com X de fechar + Esc.

## Rodada local 0.149

- O grafico de BARRA reserva a faixa dos rotulos do eixo (8 pt abaixo do plot, `ChartTimeAxis.respiroDosRotulos`): o Charts nao reserva essa faixa (nao ha `AxisValueLabel`) e o rodape "Periodo:  ..." — item seguinte do VStack do painel — caia DENTRO dela, na mesma linha dos dias. Grafico de linha nao precisa (o AxisValueLabel reserva por ele). Medido: rotulos em 5,5..14,0 pt abaixo do plot; rodape passou de topo ~10 pt para 22,5..32,0 pt (8,5 pt de folga). Guarda `graficoDeBarraReservaAFaixaDosRotulos` (479 testes).

## Rodada local 0.148

- Rotulo de barra centrado: `ChartProxy.position(forX:)` e `value(atX:)` sao relativos a AREA DE PLOTAGEM, nao a view do grafico. O rotulo do eixo X de barra soma a origem do plot (`geo[proxy.plotFrame].minX`) antes do `.position(x:)`, como o hover ja fazia. Sem a soma, TODO rotulo saiu 30% da barra para a esquerda (medido na 0.147: -96,5 px em barra de 320 px at 2x; depois: +-0,5 px). Deslocamento constante entre painel estreito e largo = geometrico; deslocamento proporcional ao dominio = outro bug. Medicao obrigatoria: desvio do rotulo contra o CENTRO da barra no app rodando, nao no print.
- Guarda `rotuloDeBarraSomaAOrigemDoPlot` (478 testes). Mesmo modifier serve os graficos de barra e o Exportar PNG (painel de 1400 pt).

## Rodada local 0.117

- Heatmap no modo `brand`: a rampa e SEMPRE a do tema (`settings.theme.heatmapSteps(for:)`), com qualquer numero de ferramentas. A rampa derivada da cor de UMA ferramenta (em opacidades) foi removida: ela ignorava o tema e deixava a grade na cor da ferramenta (verde-agua do mimo em gruvbox/dracula/catppuccin). Teste cobre 21 temas x 6 conjuntos de ferramentas; `Palette.ramp` (mesma cor em opacidades) foi deletada.

## Rodada local 0.116

- Origens customizadas: `UsageSources.stampRoots` descarta so raiz IGUAL ou DENTRO de outra (a que CONTEM a canonica fica), e `usageSources.coveredSubroots` marca as canonicas dentro de uma origem extra para `ExtraJSONLLoader.loadWithCoverage(..., skipInside:)` pular — ler a origem sem pular contaria o mesmo arquivo duas vezes. Guarda de politica cobre o fio (`skipInside: cobertas`).

## Rodada local 0.115

- Skills por ferramenta usa a paleta de FERRAMENTAS (`Palette.distinctToolHexes`), nao a de modelos. Evento de skill sem data valida e ignorado com log, nunca datado em "agora".
- Rodape da sidebar compara e conta com o numero DESENHADO (`min(total, maximum)`), nao com o ajuste cru.
- Doc alinhada ao codigo: celula do heatmap e de altura fixa com largura esticada (`AGENTS.md` e o handoff); percentual dos modelos e sobre o total do periodo e `modelGrandTotal` nao e denominador.

## Rodada local 0.114

- Nome da skill do Codex sai da acao de LEITURA (`codexSkillName`), nunca de varredura do `item_json`. Hermes deduplicado (`active=0`); modelo vazio fora de `statsByModel`.
- Fuso: qualquer cursor de dia passa por `startOfDay` depois de somar (virada de horario de verao a meia-noite), hora de bloco de 6/12 h e hora de RELOGIO, `mondayStart` normaliza, sequencia de dias compara DIA e nao instante. Testes em `FusoHorarioTests` (America/Santiago).
- Heatmap: TODA rampa (inclusive `brand`) passa por `Palette.heatmapDisplaySteps(..., surface:)`; `surface` e a superficie realmente pintada (cartao no app, fundo do tema no export). Guarda `heatmapNuncaUsaARampaCruaDoTema`.
- Export: o corpo do painel nao tem moldura/fundo/esquema proprios (quem decide e `ChartExport`); janela de export fixa o esquema no ambiente; guarda de politica cobre `PanelCard`.
- Lista completa de achados e pendencias: `docs/REVISAO_PROGRAMACAO_2026-10-02.md`.

## Rodada local 0.113

- Nome de skill: `validSkillName` exige identificador (alfanumericos e `. _ : -`); placeholder `<nome>` de texto de ajuda, caminho citado em transcricao, aspas e espaco sao recusados. Cache de skills na regra 6 (descartado na primeira abertura).

## Rodada local 0.112

- Nome de skill: `validSkillName` exige identificador (alfanumericos e `. _ : -`); placeholder `<nome>` de texto de ajuda, caminho citado em transcricao, aspas e espaco sao recusados. Cache de skills na regra 6 (descartado na primeira abertura). A extracao por acao de leitura do Codex ja excluia o placeholder; o caminho JSONL era a porta aberta.

- Export PNG com DUAS opcoes no menu do painel ("com o tema" e "sem o tema, transparente") e um seletor "Exportar com" na janela de exportar graficos. `ExportMode`/`ExportCanvas` (Core) resolvem o fundo (tema ou nil) e o esquema.
- O export fixa o esquema no AMBIENTE (`.environment(\.colorScheme, ...)`): o `ImageRenderer` nao herda o esquema da janela, entao titulo, eixos e legendas saiam na cor do tema CLARO sobre o cartao escuro. `.system` segue o esquema em uso no app. Nunca usar a preferencia de esquema da view no export.
- Largura UNICA do PNG (`ExportCanvas.width`, 1400): o desenho dos paineis no modo export e a moldura usam o mesmo numero. Com duas larguras (1160 dentro de 1200) o conteudo passava da moldura e as bordas saiam cortadas.
- Heatmap no export: os insights vao ABAIXO da grade. Lado a lado, com a grade ja ocupando a largura toda, o cartao ficava com a sobra e as palavras quebravam letra a letra.
- Contraste da grade do heatmap ancorado no fundo do PAINEL (`theme.card`), nao no fundo da janela: o painel pinta `theme.card` e, nos temas em que ele difere do fundo, o fio do quadrado ficava na cor do proprio painel. `.system` e resolvido para o tema concreto do esquema (`Palette.resolvedTheme`), porque cor dinamica do macOS nao converte para sRGB e escapava da garantia. Minimo de 0.09 de luminosidade, com teste por tema (agora incluindo `.system`) exigindo 0.075.

## Rodada local 0.111

- Seletor de periodo: ordem unica em `PeriodPreset.allCases` com a regra "quebrado antes do ultimos X" (Hoje, Ultimas 24 h, Semana atual, Ultimos 7 dias, Ultimas 2 semanas, Mes atual, Ultimos 30 dias, Ultimos 3 meses, Ultimos 6 meses, Ano atual, Ultimos 365 dias, Personalizado). `weeks2` substitui `fifteenDays` (janela movel de 14 dias) e `migrated` traduz o preset aposentado.
- "Semana atual" usa `calendar.mondayStart(of: now)` a `now`, como os demais correntes.
- Ancora de segunda-feira unica: `Calendar.mondayStart` (Core) e usada pelo preset Semana atual, por `SampleInterval.floor` (semanas) e pela grade diaria do heatmap. Nunca recalcular `(weekday + 5) % 7` no meio do codigo.

## Rodada local 0.110

- Mouse over do mapa de calor preso a celula: `HeatmapCell.hover` (modelos e ferramentas mais usados do bloco, teto `HeatmapHover.maximumEntries = 8`, ordem de uso) e `spanStart`/`spanEnd` mostram o bloco real. O cartao mede o proprio tamanho, escolhe abaixo ou acima da celula, fica preso a largura da grade e nao captura o ponteiro. Regra: o cartao nunca recalcula a janela por fora da grade.
- Semanas: o piso de 1/2/4 semanas e SEMPRE `SampleInterval.floor` ancorado na segunda; `Aggregation.blockFloor` memoriza por indice so nas grades que coincidem com o epoch (hora e dia). Usar o quociente do epoch para semana (uma quinta) juntava dois pisos no mesmo slot e jogava segunda a quarta para a semana anterior, no grafico por ferramenta e na serie por modelo.
- Skills do Codex: `codexSkillName` exige acao `type = read` em `commandActions` e tira o nome do `path`/`command` dela; o caminho citado no conteudo lido (ou no comando) nao conta. Sem `commandActions`, vale o campo `command`.
- Banco de terceiros: `SQLite.withDatabase` abre SOMENTE-LEITURA primeiro (leitura-escrita + `query_only` como reserva para WAL sem `-shm`). Em leitura-escrita, o fechamento como ultima conexao checkpointa o `-wal` dentro do banco do dono e apaga os auxiliares. `withSnapshot` so copia em falha de ABERTURA (erro de SQL nao dispara copia de centenas de MB).
- `UsageSources.extraRoots` e a fonte unica das extras (dedupe nos dois sentidos, sem repetir raiz canonica), usado pelo complemento do `collect`; a varredura de raiz explicita aceita `json`/`jsonl` mesmo em ferramenta de banco.
- Bancos com versao no nome (`state_N.sqlite`, `thread_history_N.sqlite`): vale o maior NUMERO (`maiorNumerado`), nao a maior string.
- Fila de recarga carrega `pendingRemoteRefresh` junto de `pendingForcedRefresh`; `UsageRefreshIO.beforeRun` e o ponto de suspensao para teste deterministico da fila.
- Cache de skills ilegivel/nao gravado e falha de migracao de pasta logam em `AppLog`; falha de carimbo por ferramenta e de fonte de skill usam nivel de erro.

## Rodada local 0.109

- Barra de bloco (`Aggregation.barSpan` + `Aggregation.drawnRange`): a barra e sempre a mesma (85% do intervalo, centrada no bloco do calendario) e e desenhada INTEIRA. Quando o primeiro ou o ultimo bloco nao caem inteiros dentro do periodo, quem cede e o EIXO X, que recua/avanca ate a borda da barra (`drawnRange`), com 8 pt de recuo visual na ponta esquerda (`xDomainWithPadding`, so desenho). A grade do calendario e restaurada com `SampleInterval.floor` antes de posicionar, porque a data do primeiro bloco chega limitada ao inicio do periodo. Cortar a barra na borda (aparecia pela metade) e deslocar o centro para dentro (encostava uma na outra) foram recusados pelo usuario.
- Cartoes de hover: bolinha na cor da serie (`SeriesDot`) e nome no texto do tema, o mesmo padrao das legendas. Nunca colorir o nome: nos tons escuros o contraste cai sobre o cartao escuro e o usuario le como fonte menor.
- Recuo visual de 8 pt na ponta esquerda do eixo X dos graficos de barra (`Aggregation.xDomainWithPadding`), para a barra do primeiro bloco nao encostar na calha do eixo Y. E so desenho: os dados e as larguras nao mudam.
- Legenda flutuante decide o lado livre pelo pico das barras DESENHADAS (`Aggregation.drawnPeaks`), nao pela data do bloco. Num periodo de quatro semanas com barra semanal o ultimo ponto tem data tres dias e meio antes do centro da barra, entao o ultimo quarto parecia vazio e a legenda ia justamente para cima da barra mais alta; com muitos itens, a ponta direita dela passava da borda da janela.
- Teto do eixo com folga para a legenda (`Aggregation.chartTop`): com a legenda flutuando dentro do plot, o pico fica em no maximo `1 - 2 * folga` da altura (folga = altura da legenda / 320 pt, hoje 24/320), deixando a caixa dela inteira livre acima da maior barra. Sem legenda flutuante o teto continua `max * 1.1` nas duas escalas; em log a folga entra no espaco dos logaritmos.
- Skills: fonte Codex entrou pela acao de LEITURA do `.../skills/<nome>/SKILL.md` no indice do proprio app (`~/.codex/thread_history_N.sqlite`, tabela `thread_items`, campo `commandActions` com `type = read`), sem varrer os 7 GB de rollout e sem heuristica de texto: `grep`, listagem e o eco do comando no historico nao contam. Validado contra os rollouts em 2026-09-29 (718 leituras em 1.545 sessoes; 663 itens na consulta do banco). O modelo vem da coluna `model` da tabela `threads` do banco de estado do Codex (`state_N.sqlite`), pela mesma `thread_id` (661 de 663 itens tem modelo; o da sessao e o rotulo, como nas outras fontes). A tela de uso do Codex mostra outros numeros: aquela contagem vem do servico remoto, nao do disco.
- Falha de origem e por FERRAMENTA: `UsageCache.scanStamps` devolve `failedTools`; a recarga preserva os eventos das que falharam e segue com as outras. `UsageCache.currentStamps` continua estrito (lanca) e e o caminho dos testes de permissao.
- Periodo: `store.range` e getter PURO. A reancoragem de Hoje/Mes/Ano acontece em `performRefresh` e no `scenePhase == .active`; nunca dentro do getter.
- Carimbo das fontes de skill inclui o `-wal` (e o banco de estado do Codex), senao gravacao sem checkpoint nao invalida o cache e o painel congela. Abertura de banco: SOMENTE-LEITURA primeiro; leitura-escrita com `PRAGMA query_only` só como reserva (banco em WAL sem `-shm`). Abrir em leitura-escrita como ultima conexao checkpointa o WAL dentro do banco do dono e apaga os auxiliares.
- Modo injetado (testes) neutraliza `detectionScan`, `unsupportedScan` e `skillEventsLoader`; o guarda confere cache de tokens e de skills. Suite roda em ~2,6 s.
- Semanas (`SampleInterval.weeks1/2/4`) ancoradas em SEGUNDA-feira pelo proprio dia: `deslocamento = (weekday + 5) % 7`. Nunca usar `dateInterval(.weekOfYear)` como inicio de bloco sem esse ajuste (dava grupo da semana anterior para segunda a sabado).
- Preferencias: decode TOLERANTE campo a campo (`tolerante(_:padrao:)` em Theme, `ChartPanel.init(from:)` para tipo e ferramentas). Valor desconhecido cai no padrao e loga; arquivo invalido vai para `settings.corrupt-<carimbo>.json` antes do reset.
- Cursor: export remoto so em pedido explicito (`force`/`refreshRemote`). `UsageCache.canReuse(..., requiresFreshCursor:)` aceita o cache do Cursor vencido na recarga de fundo.
- Origens customizadas entram em qualquer ferramenta via complemento no `collect`, lendo SO as raizes extras (`ExtraJSONLLoader.loadWithCoverage(tool, roots: extras)`) com `UsageSources.extraRoots` (mesmo dedupe do carimbo, nos dois sentidos). Raiz explicita e lida mesmo em ferramenta cujo catalogo nao tem `json`/`jsonl`.
- Mapa de calor: `heatmapHoverTop` (0 a 8, default 3) define quantos modelos e ferramentas aparecem no cartao do mouse over. O conteudo vem da PROPRIA celula (`HeatmapCell.hover`, calculado na mesma passada da grade, com `spanStart`/`spanEnd`): nunca refazer a janela por fora (dia + faixa) — dava os modelos da hora ao lado.
- Campo de titulo grava so ao sair do foco (`titleDraft`/`commitTitle`); guarda `acceptedTitle` devolve o nome do tipo para rabinho colado em minusculas.
- Itens exibidos: `VisibleLimits` (Core) e a fonte unica (`maximum = 12`; `tools`, `modelBars`, `modelSeries`; `skills` cresce com o botao de exibir mais). Sidebar, rodape, cabecalho, grafico e menu de fixar leem o mesmo acesso, e o menu "Adicionar modelo" usa o limite da familia do painel. Contadores do settings.json tem clamp na leitura e os steppers vao ate 12. Regra: nunca escrever `min(store.settings.toolVisibleCount, 12)` espalhado; use `VisibleLimits`.
- Skills seguem o periodo do painel via `UsageStore.skillStats(range:kind:)` (memoizado). A lista de eventos continua sendo carregada all-time; o recorte acontece na agregacao.
- Controle "Visivel: N" tambem no cabecalho dos paineis Empilhamento por modelo e Linhas por modelo, ligado no MESMO ajuste de "Modelos visiveis" (Settings, piso 5, teto 12). Os paineis que desenham pelo numero da sidebar (barras por modelo na horizontal e na vertical) seguem ligados na lista da sidebar.

## Rodada local 0.85

- Skills no ciclo normal: `performRefresh` chama `ensureSkillEvents(force: true)` — abrir, Atualizar dados e recarga de fundo releem as fontes (stamp por banco). Sem rotulo inventado: modelo desconhecido fica vazio, nunca "?".
- Fonte Hermes entrou (`~/.hermes/state.db`, `tool_calls` com `skill_view`). Codex ficou PENDENTE: filtro por `commandExecution` com `/skills/<nome>/SKILL.md` casou 965 itens contra ~24 validados (conta grep/listagem como chamada) — so entra com regra validada. Idem Cursor (~106 nomes), omp (~104), pi (~17), grok (~20): exigem heuristica de leitura de SKILL.md e dedupe por id.
- Heatmap: dia sem uso usa o tom mais baixo da ESCALA do tema a 32% + fio `secondary` 0.45. A tentativa anterior (tom vazio do tema a 55%) se confundia com o fundo e o usuario cobrou de novo.
- Toolbar "Paineis" ganhou Organizar paineis e Abrir graficos principais, no mesmo menu de Recolher/Expandir todos.

## Rodada local 0.84

- Fontes de skills por banco estruturado (`SkillUsageLoader.sources()`): zcode (`part` com `$.state.input.skill`), Devin (`tool_call_state.tool_call_json` com `rawInput.skill`, filtro pela chave `cognition.ai/inferenceToolName`, e `sessions.model`), mimocode (`part` com `$.state.input.name` + `message.model.modelID`) e opencode (idem). Uma fonte pode ter mais de um banco (Devin CLI + CLI Next) e o stamp e combinado. Resultado no dado real: 46 -> 135 invocacoes. Nada de varrer rollout de 23 GB nem de adivinhar leitura de SKILL.md.
- `SkillEvent.tool` passa a ser a FERRAMENTA de origem (o prefixo virou `bundle`), entao "Skills por ferramenta" mostra zcode/devin/mimocode/opencode.
- Cache com `stamps` por fonte (o campo antigo `stamp` segue opcional para o cache velho decodificar); fonte ausente ou com erro nao derruba as outras.
- Pesquisa de fontes com registro de skill (agente, 2026-09-28, ainda NAO integradas por exigirem heuristica de leitura de SKILL.md): Cursor (106 nomes unicos em ~/.cursor/projects/*/agent-transcripts), omp (~/.omp/agent/sessions, 104), Codex (~/.codex/thread_history_1.sqlite, 24), hermes (~/.hermes/state.db, 22), pi (17), grok (20), qwen (3). Claude Code, gemini, kimi, copilot, factory, kilocode, openclaude, windsurf e cc-switch NAO tem registro de skill.

## Rodada local 0.83

- `ChartKind.defaultOrganizationOrder` cobre TODOS os tipos (heatmap, toolsVertical, modelsVertical, models, tres skills, dois empilhamentos, line, modelLines, cumulative, bar). `ChartKind.mainPanels` = os quatro primeiros. Abrir todos (`ChartPanel.defaultLayout`) segue essa ordem.
- `UsageStore.organizationOrder` usa `settings.customPanelOrder` (Settings, persistido) completada com o que faltar; `organizePanels`, `openMainPanels`, `setCustomPanelOrder`, `movePanelKind` e `closedPanelsInOrganizationOrder` (menu Reabrir) moram em `UsageStoreOrganization.swift`.
- Skills: 12 por pagina nas tres variantes (`SkillUsageChart.pageSize`).

## Rodada local 0.82

- Painel de skills sem altura minima fixa: `ChartKind.isSkills` dispensa os 320 pt do PanelCard e `SkillUsageChart` dimensiona a lista por conteudo (passo 31 pt por linha, piso 120, teto 420; acima do teto rola).

## Rodada local 0.81

- Heatmap: dia sem uso e desenhado (cor vazia do tema a 55% + fio `secondary` a 28%); o preenchimento das pontas fora do periodo continua em 22% sem fio. Motivo: a cor vazia pura ficava igual ao fundo e o periodo parecia picotado.

## Rodada local 0.80

- Titulo de painel: `normalizePanelTitles` roda na carga E em `flushPanelLayout`, antes de gravar. Estado do print reproduzido no settings real (skillByTool com titulo "Skills por chamada"), reinjetado, app reaberto e conferido: sai "Skills por ferramenta".

## Rodada local 0.79

- Codex: o modelo da sessao vive no turn_context, que chega DEPOIS dos primeiros token_count; o modelo lido preenche tambem os eventos anteriores do arquivo. Sem isso, 36,5 bi de tokens do cache real ficavam fora dos paineis de modelo. `UsageSnapshot.currentVersion = 8` forca a releitura unica.
- Versoes do snapshot (`UsageSnapshot`): 8 = modelo Codex; 9 = rota/provedor; 10 = leitura sequencial; 11 = modelo Agy; 12 = chamadas Copilot, sessoes DSH e respostas modernas Codex. A versao corrente e 12; leitores alterados exigem releitura dos caches anteriores.
- Export de skills saia vazio: o ImageRenderer nao espera a carga assincrona nem renderiza ScrollView. Eventos de skill agora vivem no `UsageStore` (`ensureSkillEvents`, carga injetavel nos testes) e o grafico tem variante `isExport` sem rolagem, com a lista inteira e altura pelo conteudo. Os dois caminhos de export aguardam a carga antes de renderizar.
- Titulo: `normalizePanelTitles` corrige titulo automatico de OUTRO grafico (painel que trocou de tipo antes da guarda) e `acceptedTitle` rejeita titulo com uma ou duas letras.
- Menu Grafico com as tres variantes de skills.

## Rodada local 0.78

- Rosa/pink fora de TODA a paleta, em qualquer posicao: faixa de matiz 278 a 358 graus (magenta, rosa, rose) nao e gerada nem aceita. Vale para a tabela de modelos, para a escada de variantes do modelo e para as rotacoes de matiz das ferramentas (indigo rodado 66 graus caia exatamente no magenta, o "codex rosa").
- Hex rosa guardado na colecao de cores passa por `Palette.dePinked` no desenho e por uma migracao unica em disco (`migratedNoPinkColors`): a paleta das preferencias mostra a mesma cor do grafico.
- Chip do valor nas barras verticais nunca fica claro com texto branco: `chipColor` escurece por passos ate dar contraste (fim do "1.4M" ilegivel).
- Troca de tipo do painel renomeia o titulo automatico junto (`ChartPanel.isAutoTitle`); titulo escrito pelo usuario nao muda.
- Skills: lista paginada em 25 com "Exibir mais 25"; o grafico Skills por modelo usa o mapa canonico dos paineis de modelo (mesmo modelo, mesma cor).

## Rodada local 0.29

- 0.29.0, build 20: correcoes de DST, corte de modelos, fontes Gemini/Qwen e edicoes durante bootstrap. Relatorio: [VALIDACAO_0.29.md](VALIDACAO_0.29.md).
- Eventos do periodo aparecem no inventario; eventos no disco permanecem no tooltip. Contagem e totais compartilham o passe memoizado.
- Preservar acesso explicito ao historico de nao instaladas e permitir desligar ferramentas sem consumo. Aparencia esmaecida nao implica bloqueio do historico.
- Bootstrap Cursor conserva TTL de 300s da 0.20; refreshRemote=false nao proibe carregamento quando o cache expirou. Nao aplicar a sugestao dos bots que muda esse contrato.
- Usuario autorizou commits locais desta rodada, mas proibiu push ate nova autorizacao. Nenhum merge autorizado.

## O que é

App macOS (SwiftUI / SPM) para visualizar uso de tokens. Le historicos locais e consulta a API autenticada do Cursor. Mostra heatmap, linhas, barras, acumulado e modelos.

- Nome do produto: **TokenGraph**
- Pasta local do repo: `tokengrafos`
- Alvos: `TokenGraph` (app) e `TokenGraphCore` (núcleo)
- Branch padrão: **`master`** (nunca `main`)
- Versionamento: **`0.x` forever** (sobe minor por rodada; proibido 1.0)

## Remotes e publicação

- Todo pedido de push abrange GitHub e GitLab por SSH, salvo excecao explicita. Conferir o hash da branch nos dois remotos antes de concluir.
- GitHub: `git@github.com:mauriciomenon/tokengraph.git` (remoto `github`)
- GitLab: `git@gitlab.com:mauricio.menon/tokengrafos.git` (remoto `gitlab`)
- Push e tags **só por SSH**. Não usar `gh` nem `glab`. OAuth só como último recurso.

## Heatmap (ordens sem contradição)

Estas regras substituem qualquer interpretação antiga que as contradiga.

### Quadrado

- Tamanho de exibição: ALTURA fixa em `HeatmapLayout.maxCell = 24` em qualquer período e LARGURA que estica ate 2x (48 pt, `maxCellWidth`) para a grade usar a largura do painel; painel apertado volta ao quadrado. **Nunca** crescer a ALTURA (o crescimento do quadrado ate 40 pt foi rejeitado pelo usuário).

### Escalas são independentes

| Eixo | Papel | O que adapta | O que é proibido |
|------|--------|--------------|------------------|
| **X (colunas)** | Progresso no tempo do período | **1 dia**: colunas de **1 / 2 / 4… h** conforme a largura. **Multi-dia: coluna = DIA** (00h a 24h). Sempre na hora cheia, uma coluna por bloco que o período toca: o atual e o do início podem ser parciais (faixas fora do período vazias) | Forçar “1 coluna = 1 dia” em gráfico de **1 dia**. **Coluna de horas em multi-dia**: com a linha sendo a hora do dia, cada coluna só acende a própria faixa e o mapa vira DIAGONAL (erro da 0.17 à 0.241, corrigido em 21/10 a pedido do usuário) |
| **Y (linhas)** | Faixa da **hora do dia** | Em multi-dia: semana → faixas de **4 h** (`00h`…`20h`, 6 linhas); mês → faixas de **2 h** (12 linhas); o Intervalo escolhido (1/4/6/12 h) define a faixa. Em **1 dia**: o tempo vai no eixo X, Y tem 1 linha | **Multi-dia nunca vira uma única linha horizontal** de quadrados |

Resumo operacional:

1. **1 dia** → muitas colunas de **1 h** (não uma coluna).
2. **1 semana** → **7 dias de conteúdo**; coluna = dia (7, ou 8 quando o período móvel começa no meio de um dia: o primeiro e o atual parciais) + **6 linhas** `00h`…`20h`. A largura sobrando é usada pela célula que estica até 2x, nunca por colunas de horas.
3. Mês → coluna = dia, linhas = faixas de 2 h. Acima de ~3 meses: grade por semana (seg a dom) e dia.
4. Cabeçalhos de coluna: **`dd/MM`**, nunca nome de mês (“Ago.”).
5. Banner do heatmap: **IN / OUT / TOTAL** (só ali; sem duplicar a barra genérica de métricas).

API relevante: `heatmapContentDays`, `heatmapColumnHours`, `heatmapRowHours`, `heatmapPlan`, `HeatmapLayout.cell`.

### Insights do heatmap

- Sem “30 dias” fixo: `recentWindowDays = min(30, heatmapContentDays)`.
- Até **4** modelos em “Mais usados” e “Uso recente (N dias)”.
- `HeatmapInsights`: `topModels`, `recentModels`, `recentWindowDays` (`mostUsed` / `recentUsed` derivados).

## Período e UI gerais

- Período padrão do app: **1 semana**.
- Rótulos de tokens sempre **IN**, **OUT**, **TOTAL**.
- Formato de tokens: `180.5M` / `85.6B` / `1.0k` (ponto, uma casa, k/M/B).
- Totais do painel batem com ferramentas selecionadas (`totalsByTool` em passe único).
- Agregações só via métodos memoizados do `UsageStore` (nunca `Aggregation` direto com `store.events`).
- `store.range` estável (travado em `applyPreset`).
- `redraw()` só no botão Redesenhar e após `refreshFromDisk`.
- UI não trava em leitura de disco.
- **Não** usar AppleScript/`osascript` para controlar o TokenGraph em execução (dispara diálogo de permissão no macOS).

## Gráficos (não heatmap)

- Dominio Y linear `0...max*1.1`; Log por painel usa dominio positivo e barras agrupadas com base 1. Eixo X `chartXScale(domain: range)`. Com a legenda flutuando dentro do plot o teto ganha a folga da altura dela (o pico fica em ~85%), para a maior barra nao encostar na caixa da legenda.
- Hover: RuleMark + cartão via `chartOverlay` (nunca annotation).
- Eixo X de barra E de linha: rótulo desenhado por nós via `chartOverlay`, no pixel do centro do bloco (barra) ou do instante (linha), somando a origem da área de plotagem (`position(forX:)` e `value(atX:)` são relativos ao plot). `AxisValueLabel` do Charts ancora pela esquerda e nunca centra. Barra usa `barAxisTicks`; linha usa `axisTicks` + `labelsInStride` (stride pela largura). O gráfico RESERVA a faixa dos rótulos abaixo do plot (`ChartTimeAxis.respiroDosRotulos`, 8 pt): sem isso o rodapé "Período:" cai dentro da faixa. Testes `rotuloDeBarraSomaAOrigemDoPlot`, `graficoDeBarraReservaAFaixaDosRotulos`, `labelsInStrideCortaPelaLarguraSemPerderOFim`.
- Linhas com interpolação MONOTONE (curva suave que passa pelos mesmos pontos): reta entre amostras deixava o gráfico retilíneo e cheio de pontas (pedido do usuário). Monotone não cria extremo nenhum (nenhum pico falso acima do maior valor nem abaixo do zero). Buracos continuam virando 0 (sem diagonal falsa).
- Intervalo AUTOMÁTICO por família: BARRA usa a escada de largura de barra (`legivelParaBarras`, engrossa quando a barra ficaria fina); LINHA usa a escada fina de ponto (`automaticoParaLinha`, afina até caber na largura, nunca mais grosso que a regra por duração) — a linha LIGA ponto a ponto e um ponto por dia deixava o desenho anguloso. O seletor Intervalo é POR PAINEL; escolhido à mão, vale o escolhido. A legenda "Cada ponto/barra cobre X" sai da mesma decisão (`PanelCard.intervaloEfetivo`).
- Modelos: paleta propria de modelos; sem nulos; corte 1%; limite 5–12 em Settings.
- Cor nunca e rosa/magenta: `Palette.isPinkHex` (matiz 278 a 358) recusa o tom na tabela, na escada e nas rotacoes; `Palette.dePinked` corrige hex vindo de configuracao. Chip de valor sobre cor clara escurece ate o texto branco ficar legivel (`chipColor`).

## Ferramentas e Settings

- Ordem: uso no período / alfabética / personalizada.
- Visibilidade ligada só com dados no período; não instalada esmaecida (salvo Settings).
- Settings: padrões de painel, ordem, limite de modelos, zerados, cores por ferramenta.
- zcode: `~/.zcode/cli/agents/*/transcript.jsonl`, eventos `model_complete` com `payload.usage`.

## Dados no disco

- Ajustes/cache: `~/Library/Application Support/TokenGraph`
- Cópia portátil: `~/.tokengraph`
- Migração automática de `TokenGrafos` / `.tokengrafos`

## Fontes sem uso local (nao importar)

Levantado em 2026-10-04 com evidencia no disco. Nao criar loader para estas: ou
o dado nao existe local, ou ja esta contado por outra ferramenta.

- **Orca** (`~/Library/Application Support/orca`): e AGREGADOR dos outros. O
  `orca-codex-usage.json` tem `processedFiles` com 2162 caminhos, TODOS sob
  `~/.codex/sessions/...` (e o mesmo para claude e opencode). Importar conta duas
  vezes; o uso aparece em TokenGraph como Codex / Claude Code / Open Code.
- **Reasonix Studio**: na pasta so existe o perfil Chromium (`window-prefs.json`,
  caches). Nenhum arquivo de sessao/uso/token. O uso nao vive no disco.
- **Grok Bot** (`~/Library/Application Support/Grok Bot`): a persistencia e
  heartbeat/status do processo (`dune-reliability/sessions/*.clean.json`, sem
  tokens). Nada a ler; o uso passa pelo grok.
- **grok** (CLI, ja e ferramenta): o loader esta correto para o formato real
  (`_x.ai/session/update` + `sessionUpdate = turn_completed` + `update.usage` com
  `inputTokens`/`outputTokens`/`totalTokens`/`cachedReadTokens`), lendo
  `~/.grok/sessions/<cwd>/<session>/updates.jsonl`. So sessao com turn COMPLETO
  gera evento — sessao que terminou em 429 ("free-usage-exhausted") nao conta.
- **dsh** (DeepSeek Harness): o ledger vazio nao representava todas as fontes.
  A 0.158 importa consumo comprovado das sessoes `.jsonl.zstd` e do cache diario
  desktop, com dedup entre espelhos. Saldo em USD continua separado de tokens.
- **agy** (CLI do Antigravity, JA com loader desde a 0.153): consome
  `~/.gemini/antigravity-cli/conversation_summaries.db` como indice e le
  `brain/<conversa>/.system_generated/logs/transcript.jsonl` por caminho (pasta
  oculta). Detalhe operacional: ferramenta desabilitada nas preferencias nao
  entra na sidebar — conferir `disabledTools` antes de investigar o loader.

## Testes e build

```bash
export DEVELOPER_DIR=/Applications/Xcode-beta.app/Contents/Developer   # se aplicável
swift test
Scripts/package_app.sh
open TokenGraph.app
```

- Testes **nunca** leem `settings.json` real: sempre `UsageStore(settings: AppSettings())`.
- SwiftUI: skill `swiftui-expert-skill`.
- Referência visual do heatmap: slopmeter.

## Processo para agentes

1. Não implementar pedido pela metade; fechar todos os itens antes de parar.
2. Não fazer alterações não solicitadas.
3. Ao corrigir um bug, varrer o app pelo mesmo padrão.
4. Não contradizer este handoff: se duas frases parecerem opostas, aplicar a tabela de escalas acima.
5. Commit/push somente com autorizacao; SSH na branch autorizada. Branch padrao master; rodada atual autorizada em dev. Nunca criar branch ou PR por inferencia.

## Estado da rodada documentada

- Heatmap com eixos X/Y independentes, quadrado fixo, 7 dias na semana, insights com janela do período e até 4 modelos.
- Preferências espelhadas em `AGENTS.md`.

## Estabilizacao 0.18

- Periodos que atravessam dias usam origem no inicio do intervalo para as colunas; as linhas continuam representando horas civis. Horas repetidas no DST compartilham a faixa, sem duplicar tokens.
- Todos os eventos do intervalo fechado entram uma vez na grade; o limite final entra na ultima coluna.
- Janela recente: ancora menos N dias civis, limitada pelo inicio selecionado.
- Carimbos de bancos incluem tamanho/data do WAL; backup tem prazo monotonicamente limitado a 5 segundos.
- Falhas de gravacao do cache aparecem em lastError; dados lidos continuam na memoria.
- Pendencias de formato OpenCode e desempenho em RECOVERY_BACKLOG.md.

## Estabilizacao 0.19

- X fecha o painel e conserva sua configuracao durante a sessao; menu permite reabrir. Lixeira remove configuracao, nunca dados de uso. Recolher/expandir e desfazer disponiveis.
- Ao reabrir, periodo relativo usa o instante atual; intervalo personalizado permanece fixo. Filtros compartilhados atuais prevalecem se houver outro painel aberto. Layouts nao persistem entre execucoes.
- Sidebar destaca TOTAL do periodo; eventos em disco ficam na ajuda. Modelos horizontais compactos usam denominador total, cobertura desconhecida e corte de 1% explicitos. O percentual dos paineis de modelo e sobre o TOTAL DO PERIODO (`totals.total`), o mesmo numero do banner: modelo desligado continua no denominador.
- Heatmap conserva celulas de 24 pt e seis faixas na semana; viewport determina colunas e permite rolagem horizontal. Insights adaptam disposicao.
- Cursor valida autenticacao, formato e integridade do CSV. Campos ausentes nao viram estimativas; detalhes informam cobertura. Prazo global de rede 30 segundos.
- Na 0.19, cache v6 por ferramenta; comportamento de atualizacao substituido pela 0.20 abaixo. Falha de fonte preserva dados anteriores com aviso.
- Leitor JSONL limita registros a 16 MiB e reporta leitura/UTF-8 invalidos. Arrays nao possuem limite arbitrario de 4000 eventos.
- Disponibilidade instalada e series densas memoizadas; filtros de periodo personalizado nao dependem da disponibilidade no periodo global.
- Relatorio: [VALIDACAO_0.19.md](VALIDACAO_0.19.md). Pendencias explicitas em RECOVERY_BACKLOG.md.

## Estabilizacao 0.20

- Cache v7 em memoria, com intervalos absolutos por arquivo Codex no vetor unico de eventos. Rebase dos intervalos quando fontes anteriores mudam; sem duplicar eventos na persistencia.
- Atualizar consulta Cursor e le fontes locais alteradas. Reler todas as fontes ignora cache. Inicializacao respeita TTL Cursor de 300 segundos; falha nao renova TTL nem stamps.
- Codex inclui sessions e archived_sessions, ignora corpos response_item/compacted durante streaming e rejeita mudanca de arquivo enquanto le.
- Zcode le db.sqlite, model_usage e transcripts. Com ID explicito, deduplica mensagens preservando subchamadas. Sem ID comum, maior TOTAL por sessao; empate prioriza banco. Pode omitir chamadas complementares: cobertura explicitada.
- Hermes usa state.db; agregados sao atribuidos ao encerramento da sessao ou inicio quando ausente. Nao equivalem a horarios individuais de chamadas.
- Qwen CLI mede cliente, inclusive modelos de outros provedores; API prevalece sobre chat da mesma sessao. Grok CLI usa prompt concluido. Kimi CLI e Cursor Agent sem schema reconhecido nao significam consumo zero.
- OpenCode inclui bancos opencode*.db e storage/message, com IDs para deduplicacao. Raciocinio separado soma ao OUT assinado da fonte; TOTAL explicito preservado.
- Relatorio: [VALIDACAO_0.20.md](VALIDACAO_0.20.md). Branch de trabalho autorizada permanece dev; sem merge ou PR.

## Estabilizacao 0.21

- Persistencia em usage-cache.plist binario; schema v7 preservado. Procura primeiro as duas copias binarias e depois as duas JSON antigas. JSON nao e apagado automaticamente e entra no tamanho de cache exibido.
- Falha de decodificacao/versao gera log e tenta a proxima copia. Gravacoes continuam atomicas e falha de qualquer destino continua visivel.
- activeEvents compartilha o vetor original quando nao ha ferramentas desabilitadas. Seu cache depende de eventos e disabledTools; caches de agregacao continuam invalidados por periodo/selecao.
- Agregacoes usam filtro preguicoso compartilhado. API publica filtered conserva retorno em array. Totais usam uma passagem; trimLeadingEmpty busca minimo sem ordenar.
- Relatorio: [VALIDACAO_0.21.md](VALIDACAO_0.21.md). Probes e capturas com dados locais ficam fora do repositorio.

## Estabilizacao 0.22

- isToolInstalled exige executavel/aplicativo; isToolAvailable inclui historico, eventos e status para preservar acesso aos dados sem programa instalado.
- ToolDetection consulta PATH, locais comuns de executaveis, Applications e raizes conhecidas. Scan fora da thread principal; nao executa ferramentas nem le historicos. Settings usa o mesmo inventario.
- Sidebar e seletor: compactado, instaladas, todas. Numero de Mais conta somente instaladas recolhidas. Nao restaurar showNotInstalled: foi substituido por expansao local.
- Defaults de cores/bestFit/hideZeroTools aplicados na abertura e novos paineis; paineis abertos preservam seus ajustes. hideZeroTools padrao true, false persistido respeitado.
- Cores de modelos usam paleta propria; seu seletor sem efeito removido. Cortar inicio vazio independente de periodo proprio. Selecao compartilhada vazia permitida.
- Avisos e detalhes ficam na sidebar, recolhidos por padrao; expandir fontes e detalhes sob demanda. Ordem customizada se chama Personalizada. HEX so aplica no Enter apos validacao.
- Series mantem zeros e interpolacao monotone (ver Graficos; substituiu a linear na 0.152), com pontos positivos e unidade temporal. Nao suavizar agregados de sessao inventando consumo entre horarios.
- Relatorio: [VALIDACAO_0.22.md](VALIDACAO_0.22.md). Perfil de vazamentos com achados ainda sem origem conclusiva; ver backlog.

## Densidade visual 0.23

- Configuracoes: titulo unico, navegacao segmentada baixa e deteccao em colunas. Nome da ferramenta aparece uma vez; Programa e Dados ficam ao lado de seus caminhos, nunca em blocos verticais separados quando ha largura.
- Sidebar: nome e TOTAL na primeira linha, IN/OUT na segunda. Preservar contagem do periodo e ajuda com eventos no disco.
- Seletor expandido usa altura proporcional ao numero de linhas, com limite e rolagem. Nao reservar 300 pt quando o conteudo ocupa menos.
- Antes de entregar UI, comparar captura com largura usada, duplicacao de rotulos, hierarquia, alinhamento e espaco vazio. Usar skills de SwiftUI/layout; nao basta compilar nem presumir que o componente nativo ficou adequado.
- Relatorio: [VALIDACAO_0.23.md](VALIDACAO_0.23.md). Capturas confirmam layout largo; automacao nao concluiu redimensionamento nesta rodada.

## Fechamento visual 0.24

- Avisos: uma linha secundaria com contagem, fontes recolhidas e detalhes completos selecionaveis. Falha na leitura permanece identificavel em controle proprio.
- Sidebar com botoes em ate duas linhas; seletor expandido com fundo opaco do tema e camada compacta oculta, sem interceptar cliques ou duplicar acessibilidade.
- Renderizacao nativa: Settings em 640/900 pt; seletores em 640/1120 pt; paineis em 1100/1600 pt; sidebar em 300 pt. Caminhos longos completos com quebra.
- Relatorio: [VALIDACAO_0.24.md](VALIDACAO_0.24.md). Ensaio de layout encerrado; arraste da janela pelo sistema nao foi validado pela automacao.

## Estabilizacao 0.25

- SwiftLint estrito deve permanecer sem erros ou avisos. `.swiftlint.yml` inclui codigo do projeto e exclui gerados; nao usar supressoes para ocultar divida.
- Aggregation, HeatmapAggregation, ModelAggregation e AxisAggregation separam calculos. UsageStore conserva estado observado; extensoes separam agregacoes memoizadas, paineis e leitura assincrona.
- TokenTotals e HeatmapResult mantem campos nomeados dos retornos anteriores. UsageLoadResult transporta eventos, status e intervalos Codex. ToolID.piCLI continua codificando como `pi`.
- Chave do heatmap usa heatmapColumnHours no modo horario e uma constante no diario. Nao voltar a usar maxColumns bruto: capacidades diferentes podem produzir a mesma grade.
- Views de graficos separadas em HeatmapView, TimeCharts, ModelCharts e ChartSupport. Preservar controles e identidade dos paineis.
- AGENTS.md e configuracoes de assistentes sao locais, ignorados; contratos do produto e validacoes continuam em docs.
- Validacao Intel excluida por pedido do usuario. Relatorio: [VALIDACAO_0.25.md](VALIDACAO_0.25.md).

## Correcao de recarga 0.26

- A coleta de stamps omite somente fontes comprovadamente removidas apos a enumeracao. Falhas reais de metadados continuam visiveis e preservam o snapshot anterior.
- Quando um snapshot legado nao possui status, bootstrap e resultado da recarga derivam contagens e totais dos eventos preservados.
- Poda de diretorios deve usar a mesma politica de selecao nos stamps e carregadores genericos, sem excluir diretorios aceitos por carregadores dedicados.
- Heatmap diario associa buckets ao inicio do dia no calendario usado. Buckets dos outros graficos continuam recortados ao inicio efetivo do periodo.
- Novos testes devem continuar isolando cache, preferencias e fontes reais. Nao ocultar erros para tolerar rotacao de arquivos.
- Parecer do PR deve considerar todo o diff de `master` para `dev`, alem dos testes do ultimo patch. Relatorio: [VALIDACAO_0.26.md](VALIDACAO_0.26.md).

## Deteccao de aplicativos 0.27

- ZCode.app e evidencia de instalacao de zcode em /Applications ou ~/Applications, mesmo sem comando no PATH.
- OpenCode.app corresponde a opencode; Devin.app e Devin - Next.app correspondem a devin, apesar do identificador legado de Windsurf no bundle atual.
- MiniMax Code.app corresponde a minimax; reconhecer instalacao nao implica cobertura adicional dos historicos.
- Historico e consumo continuam separados da deteccao do programa. A ausencia de tokens no periodo nao remove um programa instalado do seu grupo.
- Correspondencias de bundles devem respeitar a identidade da ferramenta; nao inferir instalacao de CLI apenas pelo nome parecido de outro aplicativo.
- Relatorio: [VALIDACAO_0.27.md](VALIDACAO_0.27.md).

## Cards de hover e segmentos por uso do dia 0.47

- Criterio unico tambem DENTRO do dia: segmentos das barras empilhadas (ferramenta e modelo) e TODOS os cards de hover em ordem de uso do dia (tokens desc, desempate por nome), via `Aggregation.dayUsageOrder` (data e o criterio primario da serie temporal). Antes: segmentos e cards de ferramenta em ordem alfabetica (buckets ordena por rawValue); card do Linhas por modelo sem ordenacao. Card do empilhado por modelo ja era uso (o de referencia do usuario).
- Nome da ferramenta/modelo no card colorido com a cor da serie (alem do circulo); valores e percentuais ficam neutros.
- TimeHoverOverlay: card abre ao LADO da linha de hover (gap 10; direita por padrao, esquerda quando nao couber, preso dentro do plot), topo do gráfico com folga de 10, nao cobre a barra nem o eixo 0. Antes: card de 300pt CENTRALIZADO na linha de hover.
- Validacao ao vivo (computer use, arvore de acessibilidade da janela real) e obrigatoria para TODOS os tipos de painel, nao so os visiveis na selecao corrente, a pedido explicito do usuario.
- Relatorio: [VALIDACAO_0.47.md](VALIDACAO_0.47.md).

## Legendas por ordem de uso 0.46

- Toda legenda automatica agora em ordem de UTILIZACAO (tokens decrescente no periodo do painel): Linha, Barras por ferramenta, Empilhado por ferramenta (SeriesChart/StackedToolChart via dominio da `chartForegroundStyleScale` com cores recalculadas na ordem alfabetica e apenas reordenadas por titulo -> cor por ferramenta inalterada) e Linhas por modelo + Empilhado por modelo (dominio por `modelBars`, "Outros" no fim).
- Model line/stacked ganharam escala explicita com `Palette.distinctHexes` por modelo: cor deterministica por modelo em qualquer painel, antes cores automaticas do Charts.
- Barras por modelo (horizontal) e Barras verticais por modelo intocados por ordem explicita do usuario. Ordem de desenho das series (ForEach) e cards de hover tambem intocados.
- Relatorio: [VALIDACAO_0.46.md](VALIDACAO_0.46.md).

## Ordem de uso no grafico vertical de modelos 0.45

- Barras verticais por modelo agora em ORDEM DE UTILIZACAO (tokens decrescente, igual ao painel horizontal): sem dominio explicito, o Swift Charts ordena eixo categorico ALFABETICAMENTE e ignorava a ordem dos dados. Fix: `chartXScale(domain: rows.map(\.name))` com `rows` direto de `modelBars`; legenda segue a mesma ordem.
- Licao registrada a pedido do usuario: criterio de ordenacao de modelo e USO; cronologia so no eixo de tempo (linhas, acumulado, empilhados). Nao introduzir outra ordem sem pedido explicito.
- Relatorio: [VALIDACAO_0.45.md](VALIDACAO_0.45.md).

## Periodo no painel e no export 0.65

- PanelCard: linha "Período: X → Y" CENTRALIZADA no rodape de cada painel (fora do plot, caption secundaria), usando o resolvedRange do painel. Exportacao: exportBody agora mostra titulo + periodo CENTRALIZADOS sob o titulo antes do grafico — o PNG exportado se autodescreve (dor do usuario: exportava sem saber o periodo). Avaliacao: colocacao no rodape evita poluir o plot em TODOS os tipos, entao nao ha caso "somente export" (se surgir, virar flag por kind).
- Painel recolhido nao mostra a linha (o grafico tambem nao). Formatador igual ao da sidebar (dateStyle/timeStyle .short).
- Relatorio: [VALIDACAO_0.65.md](VALIDACAO_0.65.md).

## Legenda alinhada ao zero 0.64

- Os 4 graficos com legenda automatica inferior (SeriesChart, StackedToolChart, ModelLineChart, StackedModelChart) usam ChartZeroLegend (ChartSupport): HStack de chips (circulo 9 + caption) com padding .leading 48 — a legenda comeca ABAIXO DO ZERO do eixo Y, nao no canto esquerdo. Inset 48 calibrado por print; ajustar la se a calha variar muito. Os verticais mantem legenda manual propria (nao mexer sem pedido).
- Relatorio: [VALIDACAO_0.64.md](VALIDACAO_0.64.md).

## swe-2 com familia 0.75 (b78)

- normalizedModel: base "swe-2" vira "swe-2 (kimi k3)" (anotacao de familia pedida pelo usuario; apos stripping de esforco, variantes somam no rotulo anotado). Vale em TODA superficie (um ponto so). Migracao: disabledModels (Theme.decode) e pinnedModels (ChartPanel.decode) trocam a chave antiga pela nova.
- Padrao para futuras anotacoes de familia: tabela em normalizedModel, nunca espalhado na UI.

## Legenda flutuante: leitura 0.75 (b77)

- ChartInlineLegend: font .footnote (um ponto acima de caption), fundo em VIDRO DO TEMA (LinearGradient card 0.5 -> background 0.78 + strokeBorder cardBorder 0.5 — SEM material: export-safe) e contorno ultrafino de texto por contraste do tema (escuro: preto 0.55; claro: branco 0.9; quatro micro-shadows 0.6 pt) preservando a cor interna. Cor do texto: theme.text.
- LICAO de processo: pedido enviado no meio de outra rodada NAO pode ser engolido por ela — registrar em todo e fechar antes de trocar de assunto.

## Empilhamento 0.75

- Graficos que EMPILHAM tem nome "Empilhamento" em toda superficie (decisao do usuario: evita confundir com barras de verdade): .stackedTools = "Empilhamento por ferramenta" (Era: Empilhado por ferramenta; painel padrao era "Tokens por ferramenta"), .stackedModels = "Empilhamento por modelo" (era: Tokens por modelo). shortTitle: "Ferramenta (E)" e "Modelo (E)" (E = Empilhamento; B e B.v. ficam para barras). defaultPanelTitle agora e sempre kind.title (case especial do stackedTools removido).
- Migracao: ChartKind.renamedLegacyTitles (["Empilhado por ferramenta", "Tokens por ferramenta"] e ["Tokens por modelo"]) aplicada no restore ao lado do legacyDefaultTitle; titulos personalizados NAO sao tocados (verificado ao vivo: painel "um" do usuario preservado).
- Menu Grafico: "Novo empilhamento por ferramenta/modelo".
- Relatorio: [VALIDACAO_0.75.md](VALIDACAO_0.75.md).

## Skills v2: 3 graficos, cache persistente, cores 0.77 (b94)

- REESCRITO SkillUsageLoader: cache persistente em ~/.tokengraph/skill-usage-cache.json (stamps por arquivo + eventos); primeira varredura integral (assincrona em .utility), subsequentes SO leem arquivos novos/alterados (soft start). Leitura em chunks de 10 MB via FileHandle (nao forEachJSONL).
- SkillEvent (Codable): skill, model (extraido do model.modelId do rollout), date. Ferramenta derivada do prefixo (superpowers:xxx = superpowers; sem prefixo = zcode).
- TRES graficos no menu Grafico: Skills por chamada (puro), Skills por ferramenta (agregado por prefixo), Skills por modelo (agregado por modelId). Todos com cores por item (Palette.distinctHexes + degradue).
- Nunca dois paineis do mesmo tipo (ordem do usuario, 12/10, reafirmada): `addPanelOnce` rola ate o existente; o seletor Tipo usa `kindsAvailable(for:)` e `editPanel` recusa trocar para tipo ja aberto. Tentou-se um aviso "adicionar mesmo assim" e foi revertido a pedido.
- Organizador automatico nos tres pontos do painel: `PanelOrganization` (`.settings`, `.form`, `.data`), ordens explicitas `ChartKind.formOrder` e `ChartKind.dataOrder` (cada tipo uma vez, teste). Seta para baixo: `movePanelDown`. O item de excluir agora e "Excluir este painel" (`removePanel`: apaga o painel e a configuracao dele, nao os dados; o X so fecha e o Reabrir do menu Paineis traz de volta).
- Controles de painel escondidos para os 3 tipos de skill (sem Cores/Periodo proprio/Log/Esconder zerados/metricas IN-OUT-TOTAL).

## Skills chart: assincrono e com limite 0.76 (b92)

- CAUSA do painel vazio: rollouts do zcode tem ARQUIVOS DE 9.3 GB e 7 GB; o loader original leia arquivo inteiro com forEachJSONL e o chart chamava sincronamente no body — main thread travava por minutos e o try? escondia o problema.
- FIX: leitura com FileHandle.read(upToCount: 5MB) por arquivo (skills aparecem no inicio das trocas; 5 MB captura o essencial); chart usa @State + .task para carregar em background; cachedStats() para o export (ImageRenderer nao roda .task). ProgressView enquanto carrega.
- 340 testes, lint 0 novas, b92 instalada.

## Auditoria externa aplicada 0.76 (b90)

- Fix 1 (COLISAO EXPORT): batch export com duas linhas do mesmo tipo no mesmo segundo sobrescrevia o primeiro arquivo. Agora suffixo sequencial (-2, -3...) quando o nome repete; filter com efeito colateral removido (loop for explicito).
- Fix 2 (PRESET DESTROI CUSTOM): persistPeriod() gravava customPeriodFrom/To mesmo com preset corrente (Hoje, Mes atual...), destruindo as datas personalizadas salvas. Agora so grava custom quando preset == .custom.
- Fix 3 (setToolsOnAllPanels): faltava pushUndo() — o undo de outra acao revertia a mudanca em massa silenciosamente.
- Fix 4 (MiMoLoader): ORDER BY p.time_created no SQL e events.sorted por data; teste nao depende mais da ordem de varredura do SQLite.
- Fix 5 (refreshToolDetection): guarda de reentrada (isRefreshingDetection) + seedPanelsIfNeeded() apos deteccao standalone (ferramenta detectada fora do refresh agora plota imediatamente).
- Fix 6 (oldStatus!): force unwrap substituido por if let chain com continue.
- Refutados/desatualizados do relatorio: swe-2 hardcode (pedido do usuario), 4 shadows (pedido), hasSuffix (pedido), Hermes (refutado com dado), race deteccao/seed (atenuado com re-seed), paleta nao-brand (by-design).

## Itens 1-7 da auditoria 0.75 (b87/b88)

- Item 1 (commit/push/release): commit db16436, tag v0.75, tres upstreams, release GitHub 397837563 com dmg.zip.
- Item 2 (OpenCodex): OpenCodexLoader le ~/.opencodex/usage.jsonl (por request; IN=input+cache, OUT=output+reasoning; dedup por requestId; usageStatus!=reported ignorado com log). ToolID.opencodex NOVO (roxo 0xA78BFA, raiz ~/.opencodex, accepts usage.jsonl na raiz). 398 eventos / 39M tokens (glm-5.3 e grok-4.6). Agrupado com mimo em databaseBackedEvents() no UsageLoaders. defaultHex movido para extension (limite de linhas do enum).
- Item 3 (dsh-home): a conclusao antiga de raiz extra desnecessaria foi corrigida na 0.158. Sessoes e cache diario do desktop possuem consumo e complementam as fontes CLI; espelhos precisam dedup por identidade, sem somar ledger agregado.
- Item 4 (CCAssist): usage.db tem api_usage_snapshots + cumulative_usage_stats mas AMBAS VAZIAS (0 rows) — ferramenta instalada sem uso ainda. Sem loader ate popular.
- Item 5 (Bito): llm_request_tracking tem 35 requests com tokens (kimi-k2.5 e 4 sem modelo), timestamps ago-mar/2026, dado do outro laptop. Formato perfeito para loader futuro quando houver demanda.
- Item 6 (dsh ledger): days=0, nao populou. Aguardar uso real do dsh.
- Item 7 (variantes): kimi-code/cu/work, minimax-agent/code, qoder-cli/cn/sec tem estruturas DIFERENTES do principal (config.toml vs user-history, projects vs agents, etc) — NAO somar na ferramenta principal. Se um dia tiverem historico proprio com tokens, viram deteccao de alias ou loader separado.

## Atualizacao automatica e grupo com sugestoes 0.75 (b87)

- Auto-refresh: AppSettings.autoRefreshMinutes (10-1440; nil = padrao 60 min, 0 = desligada); ContentView .task(id:) dispara refreshFromDisk(force:false, refreshRemote:false); piso efetivo = max(10, ceil(lastScanDuration*6/60)) min. Settings: Picker com passos [10,15,30,60,120,360,1440], label em h acima de 60 min (autoRefreshLabel), mostra piso efetivo.
- Menu Grupo: grupo1/2/3 SEM cabecalho "Sugestoes" (pedido era nao exibir o TEXTO, nao remover os grupos); Nenhum/Grupo/Personalizado com maiusculas; minimumScaleFactor 0.8 no rotulo para nao croppar.
- Sidebar: Modelos ANTES de Ferramentas neste Mac.

## Exportador: colunas e menu de grupo 0.75 (b81)

- Larguras FIXAS na janela (200/135/85/165 + checkbox 22 + menos 26): Grupo era maxWidth .infinity e croppava os pickers. Grupo agora e Menu (nenhum | Em uso | Sugestoes grupoN livres | Outro nome... com TextField por linha via editingGroup: UUID?). groupsInUse/suggestedGroups derivam das proprias linhas.

## Exportador em lote 0.74

- Edit > "Exportar graficos..." abre a Window id "exports" (ExportChartsWindow, ChartExportBatch.swift). Linhas: ChartExportRow (Core, ChartExportRow.swift) = enabled/kind/preset/grouped/group; persistidas em AppSettings.exportRows (decode sem a chave semeia factoryDefault de 6: heatmap+stackedModels+models no Mes atual, line+modelsVertical+stackedTools em 7d, todas habilitadas como Arquivo).
- Colunas: checkbox incluir | Picker kind (kind.title por extenso) | Picker preset (sem .custom) | Picker destino Arquivo/Grupo | TextField grupo (desabilitado fora de grupo) | botao menos. Header: Marcar/Desmarcar todos, Adicionar linha, Exportar… (borderedProminent). Tamanho minimo 760x420 com ScrollView (mesmo padrao da janela de Ferramentas).
- Export: NSOpenPanel escolhe a pasta UMA vez; singles = 1 arquivo por linha; grupos (mesmo nome) = 1 imagem vertical com todos os graficos (ChartExportItemView: titulo + periodo + chart nas variantes isExport). Nome: ExportNaming.batchName — grupo saneado ou kind.rawValue, carimbo ISO (curto, sem espaco). O switch de chart foi extraido para PanelChartBody (PanelCard usa o mesmo).
- Refinamentos futuros aceitos pelo usuario ("podemos posteriormente refinar"): preview, ordenar grupos, mais colunas.
- Relatorio: [VALIDACAO_0.74.md](VALIDACAO_0.74.md).

## Vertical por ferramenta na paleta separada 0.75 (b84)

- VerticalToolBarChart: REMOVIDO dicionario sombra com Palette.color cru — barras/chips/legenda consomem o distinctSeriesColors(alphabetical, panel.colorMode) que ja existia no corpo (o edit 0.67 tinha deixado a computacao morta). REGRA: nenhuma superficie de grafico usa Palette.color direto; editor (Settings/ToolsWindow) mostra o configurado de proposito.

## Cores por ferramenta: separacao global + rotacao de matiz 0.75 (b82)

- distinctToolHexes: separacao contra TODAS as usadas (era janela de 3) e escada de candidatos = luminosidade do proprio tom x rotacoes de matiz (0, ±22, ±44, ±66 graus) — a cor CONFIGURADA vence enquanto ha espaco (primeira ferramenta inalterada, teste cobre); rotacao so entra quando luminosidade nao abre. REGRA agora vale para modelos E ferramentas: nenhuma dupla da mesma lista fica a menos de ~70 de distancia RGB.
- Print do usuario que motivou: Linha por ferramenta com Codex e Qwen CLI quase iguais (mesmo matiz configurado, so luminosidade differente). Pos-fix com as cores reais: 257 de distancia.

## Cores por modelo: separacao global 0.73

- CAUSA das cores iguais de novo (print do usuario): distinctHexes antigo tinha tabela de 12 tons, janela de apenas 3 vizinhos e desempate por sal que voltava SEMPRE as mesmas 12 cores — com 30+ modelos, pomboeiros garantiam repeticao (claude-opus-5-5 repetia ao sair da janela).
- NOVO resolvedor (Palette.distinctHexes): cada modelo recebe o tom natural (hash na tabela de 12); se preciso, escolhe entre ESCADA de variantes HSL do proprio tom (luz em 6 passos x matiz em 7 rotacoes = 42 alternativas + base) a cor que MAXIMIZA a distancia minima a TODAS as ja atribuidas; cores exatamente iguais sao descartadas. Deterministico (ordem fixa da escada; max com primeiro-melhor). Conversores hex<->HSL em structs (HSL/RGB) para o lint.
- REGRA: separacao e GLOBAL (qualquer dupla da mesma lista), nao mais por vizinhanca. Teste listasGrandesNaoRepetemCorENemFicamPerto (24 nomes reais: sem repeticao, distancia minima >= 40, deterministico). Verificado ao vivo no vertical por modelo (12 cores distintas).
- Relatorio: [VALIDACAO_0.73.md](VALIDACAO_0.73.md).

## Varredura do sistema, qwen record e legenda interna 0.72

- UsageDeepScan (Core): BFS com limite de profundidade (home 3, App Support 2, XDG 2/3) sobre assinaturas de nomes (mimocode.db, dsh-usage, usage_record.jsonl, spend-ledger, bito-wingman.db, sessionIndex...); pruned node_modules/Caches/logs/runtimes etc. Resultado em store.deepScanFindings; menu Grafico > Procurar fontes de uso no sistema + secao na janela Ferramentas (caminho selecionavel). So nomes: nada aberto. Report-only (adicionar como origem segue manual pela secao Origens adicionais).
- Qwen usage_record.jsonl: totalTokens = input + output (thoughtsTokens e informativo, somar duplica — verificado no dado real); sessoes cobertas pela API prevalecem (as 9 do usuario ja estavam cobertas: nada foi perdido). CUIDADO com accepts: arquivo na raiz da ferramenta = relative.count == 1 (relative.isEmpty so quando a RAIZ e o arquivo) — bug que silenciou o stamp por 2 builds.
- Legenda interna: ChartInlineLegend + ChartInlineLegendPlacement.forSeries (pico < 60% do max na 1a/ultima quarta decide topLeading/topTrailing; senao .none -> ChartZeroLegend embaixo). Aplicado nos 4 graficos de serie via chartLegend(position: .overlay). Verticais/heatmap fora (sobreposicao).
- Pesquisa web de fontes: agente Explore caiu por LIMITE 5h (reset 2026-09-28 01:36); docs/PESQUISA_FONTES_2026-09-27.md traz o inventario do DISCO (verificado) e a lista web fica pendente.
- Relatorio: [VALIDACAO_0.72.md](VALIDACAO_0.72.md).

## MiMoCode com uso real 0.71

- FONTE (fornecida pelo usuario apos eu garimpar no lugar errado): SQLite `~/.local/share/mimocode/mimocode.db` — tabela `part`, registros `step-finish` em `data` (JSON) com tokens {input, output, reasoning, cache{read,write}, total} e custo; datas em ms; modelo efetivo na ultima `message` role=user anterior (`$.model.modelID`). CLI mimo e Xiaomi MiMo AI compartilham o banco (desktop = Electron sem dados uteis no Application Support).
- MimoLoader (MimoLoader.swift): withSnapshot 30s como o Devin; IN = input + cache.read + cache.write; OUT = output + reasoning; modelo por-registro via subconsulta (regra 0.43); passos sem consumo ficam fora. Registry: sessionRoot ~/.local/share/mimocode (mantidos ~/.mimo e ~/.mimocode para deteccao), extensions mimo = ["db"], accepts = mimocode.db direto na raiz (stamps cobrem o -wal pelo checkedStamp).
- Verificado com dado real: 550 eventos / 76,8M tokens; Mimo em primeiro na sidebar por uso; mimo-pro nos graficos de modelo.
- Licao: antes de declarar "sem fonte legivel", perguntar/verificar onde a ferramenta GRAVA (o usuario mostrou o caminho em 1 mensagem).
- Relatorio: [VALIDACAO_0.71.md](VALIDACAO_0.71.md).

## Composicao do export do heatmap 0.70

- Export do heatmap (isExport): HStack(top, 24) { gridBody | heatmapModelsOverlay } — grade e cartao Mais usados LADO A LADO (antes o overlay flutuava no vazio a direita; a grade de celulas fixas 24pt nao preenche a largura do canvas). Largura efetiva do export fixa em 1160 (GeometryReader/onAppear nao alimenta @State no ImageRenderer). Quadrado continua FIXO em 24 (regra do produto preservada tambem no export).
- VERIFICADO com PNG real (~/Downloads, 00:46): grade completa + cartao ao lado + titulo/periodo centrados.
- Relatorio: [VALIDACAO_0.70.md](VALIDACAO_0.70.md).

## Export com conteudo completo 0.69

- CAUSA do PNG do heatmap vazio: ImageRenderer NAO laid-outiza ScrollView (a grade inteira do heatmap vivia dentro de ScrollView(.horizontal)) e nao renderiza materiais (.ultraThinMaterial do cartao Mais usados). Saida: titulo/periodo/legenda apareciam, grade e cartao nao.
- FIX: views ganham isExport (HeatmapView, VerticalModelBarChart, VerticalToolBarChart). No export: grade solta (Group sem ScrollView), cartao de modelos com fundo solido (settings.theme.card em vez de material), legendas dos verticais via legendScroll(scrolls:) sem ScrollView. PanelCard.exportChart (extension) monta as variantes isExport; demais tipos seguem com `chart`. exportBody: heatmap sem altura fixa (nil), outros 360.
- REGRA: nada essencial ao grafico dentro de ScrollView/material na arvore do export; se um grafico novo usar ScrollView na tela, fornecer variante isExport.
- VERIFICACAO REAL: PNG exportado pelo menu (arquivo do usuario em ~/Downloads) inspecionado — grade, cabecalhos, faixas, banner, cartao presentes.
- Relatorio: [VALIDACAO_0.69.md](VALIDACAO_0.69.md).

## Legendas dos verticais alinhadas ao zero 0.68

- As legendas MANUAIS dos dois verticais (por modelo e por ferramenta, VerticalCharts.swift) ganharam o mesmo recuo das automaticas: .padding(.leading, 48) no HStack dentro do ScrollView — comecam sob o zero do eixo Y. Na 0.67 elas tinham ficado sem recuo (colavam a esquerda) porque o ChartZeroLegend so cobria as legendas automaticas.
- REGRA consolidada: TODA legenda inferior (automatica via ChartZeroLegend ou manual dos verticais) comeca no recuo do zero (48 pt da borda do card).
- Relatorio: [VALIDACAO_0.68.md](VALIDACAO_0.68.md).

## Cores consistentes nos toggles 0.67

- CAUSA do "3 toggles da mesma cor": SidebarModelsSection usava Palette.modelColor (cor BRUTA por hash — glm-5.3-flash/swe-2/gpt-6-astra colidem no mesmo slot 0x64748B) enquanto os graficos usam distinctHexes (desempate por vizinho com sal). FIX: sidebar de MODELOS usa distinctHexes(for: models.map(\.name)) (lista em ordem de uso, mesma cabeca dos graficos) e sidebar de FERRAMENTAS usa distinctSeriesColors(for: lista alfabetica, mode: .brand) — mesma resolucao das series. VerticalToolBarChart tambem migrou de Palette.color para distinctSeriesColors (alfabetica, panel.colorMode). modelColor REMOVIDO da Palette (era a armadilha; distinctHexes e o caminho).
- REGRA: cor de modelo/ferramenta em QUALQUER superficie vem do resolvedor com desempate (distinctHexes/distinctSeriesColors), nunca do hash/configurado bruto. Teste modelosDaColisaoDeBaseRecebemCoresProprias cobre a tripla reportada.
- Relatorio: [VALIDACAO_0.67.md](VALIDACAO_0.67.md).

## Titulo da barra 0.70 (b68)

- "TokenGraph" volta como TITULO DE JANELA (navigationTitle na detail): texto simples na esquerda, SEM capsula — e assim que o sistema renderiza o navigationTitle. A capsula de vidro do macOS 26 so ocorre em itens customizados de toolbar (ToolbarItem .principal com Text ou Button .plain: TODOS ganham bolha). NAO usar ToolbarItem para titulo em nenhuma forma; sempre navigationTitle. (b67 ficou sem titulo nenhum por um build, a pedido.)

## Titulo centralizado e textos curtos 0.63 (corrigido na 0.66)

- Titulo "TokenGraph" CENTRALIZADO via ToolbarItem(placement: .principal) envolto em Button com .buttonStyle(.plain) — o macOS 26 desenha uma capsula de vidro em volta de QUALQUER item da barra; o .plain remove a capsula e o texto fica puro no meio. O navigationTitle da detail foi REMOVIDO (com navigationTitle o titulo aparecia DUPLICADO: um na esquerda e o centralizado na bolha). NAO restaurar navigationTitle na detail nem trocar o .plain.
- Botao de recolher a sidebar intacto; par Desfazer/Refazer permanece com .navigation (esquerda). NAO mover o recolher nem desalinhavar o principal sem pedido.

- Titulo "TokenGraph" CENTRALIZADO via ToolbarItem(placement: .principal) (headline). Botao de recolher a sidebar intacto; par Desfazer/Refazer permanece com .navigation (esquerda) — com o titulo centralizado eles deixam de encostar no titulo. NAO mover o recolher nem desalinhavar o principal sem pedido.
- Textos encurtados com confirmacao por AskUserQuestion: botao "Mais N" (era "Mais N com consumo") e avisos "Nenhuma ferramenta." / "Nenhum modelo." (eram "... com consumo neste periodo"). As dicas "Mostra as demais..." e o restante NAO mudaram (usuario marcou so avisos de lista vazia).
- Regra da sessao: qualquer texto/escopo ambiguo passa por pergunta antes de implementar (usuario explicito).
- Relatorio: [VALIDACAO_0.63.md](VALIDACAO_0.63.md).

## Abreviacoes no Adicionar e vertical por ferramenta 0.62

- Grade Adicionar 5x2 na ORDEM confirmada pelo usuario: Heatmap | Modelo (B.v.) / Token (mod.) | Ferramenta (B) / Acumulado | Modelo (B) / Ferramenta (B.v.) | Linha (mod.) / Linha (F.) | Barras (F.). Rotulos curtos via ChartKind.shortTitle; mouse over = kind.title completo; sem celula largona. Ordem explicita em `ChartKind.sidebarAddOrder` (NAO eh allCases). Desde a 0.204 sao 12 botoes (6 linhas): entram Skills por chamada ("Skills chamada") e Skills por ferramenta ("Skills ferram."); Skills por modelo fica so no menu do app porque 13 botoes perderiam o ultimo na grade de 2 colunas. Proximo item combinado: Acumulado por modelo (por ultimo).
- Titulos com dimensao descrita: .line = "Linha por ferramenta", .bar = "Barras por ferramenta", .stackedTools = "Empilhado por ferramenta" (decisao do usuario no AskUserQuestion). defaultPanelTitle mantem o painel empilhado como "Tokens por ferramenta". Migracao no restore (normalizePanelTitles): paineis com titulo padrao antigo (Linha/Barras/Barras por ferramenta) migram por kind; titulos personalizados nao sao tocados.
- NOVO ChartKind.toolsVertical "Barras verticais por ferramenta" (Ferramenta (B.v.), symbol chart.bar.fill, logScale default ON como o vertical de modelo, usesModels false): VerticalToolBarChart em VerticalCharts.swift — coluna por ferramenta em ordem de uso (plottedTools + totalsByTool), cor por ferramenta (color.gradient), chip de valor, legenda manual; sem corte de 1% nem limite de modelos.
- Nao reordenar a grade nem voltar aos rotulos longos sem pedido.
- Relatorio: [VALIDACAO_0.62.md](VALIDACAO_0.62.md).

## Personalizada removida da ordenacao 0.61

- "Personalizada" SAIU das opcoes de ordenacao das ferramentas (sidebar e Configuracoes, que agora oferecem so Total e Alfabetico, iguais aos modelos). Persistida com toolSort=custom migra para .usage no decode. O bloco de ordem manual com setas (customTools/moveCustomTool) e o onChange que sembravam customToolOrder sairam de SettingsViews. O caso .custom permanece no enum/toolOrder (maquina preservada, sem entrada na UI) e customToolOrder continua no settings para eventual volta.
- Relatorio: [VALIDACAO_0.61.md](VALIDACAO_0.61.md).

## Visivel nos rodapes e Indicadores em janela 0.60

- Rodape dos seletores (SidebarListFooter): rotulo "Visível:" FORA da caixa (caption secundaria) e a caixa segue mostrando so o numero. Quantidade padrao e PERSISTIDA em AppSettings: toolVisibleCount=5 e modelVisibleCount=6 (0...50, clamp); mudar no rodape grava settings; nova secao em Configuracoes "Linhas visíveis na barra lateral" com steppers para os dois.
- Secao "Indicadores" SAIU da sidebar: mesma informacao na janela "Indicadores" (IndicatorsView, id indicators), aberta por Ajuda > Indicadores (CommandGroup replacing .help). Nao voltar a duplicar indicadores na sidebar sem pedido.
- Relatorio: [VALIDACAO_0.60.md](VALIDACAO_0.60.md).

## Desfazer/Refazer e + como menu 0.59

- Store ganha REDO de verdade: redoStack + canRedo + redo(); pushUndo limpa o redo (acao nova invalida); undo/redo compartilham applySnapshot (restaura paineis, ferramentas, modelos, periodo e persiste). Teste desfazerERefazerComNovaAcaoInvalidaRefazer.
- Toolbar: Desfazer (arrow.uturn.backward) + Refazer (arrow.uturn.forward) com placement .navigation — ficam na regiao esquerda, IMEDIATAMENTE ao lado do botao de recolher a sidebar (o sistema fixa o recolher como primeiro item; nao ha API para inserir ANTES dele). Mouse over simples: "Desfazer"/"Refazer".
- Atualizar dados com arrow.triangle.2.circlepath (duas setas em circulo), mesma posicao, help simples "Atualizar dados"; contextMenu Reler preservado.
- Botao "+" SEM acao no clique: Menu com os 9 ChartKind + submenu Reabrir (paineis fechados). NAO restaurar primaryAction no + (usuario detestou o painel aleatorio); escolher o tipo no menu e obrigatorio.
- Relatorio: [VALIDACAO_0.59.md](VALIDACAO_0.59.md).

## Ordenar padronizado e explicado 0.58

- Os DOIS Ordenar da sidebar usam rotulos "Total" e "Alfabetico"; "Personalizada" PERMANECE so em Ferramentas (usuario pediu para deixar ate decidir) e o help do Ordenar explica as tres: Total (mais tokens no periodo), Alfabetico (A a Z) e Personalizada (ordem manual montada em Configuracoes > Ordem das ferramentas, setas subir/descer). Picker do models segue com 2 opcoes.
- Relatorio: [VALIDACAO_0.58.md](VALIDACAO_0.58.md).

## Contador de linhas nos seletores 0.57

- Rodape compartilhado SidebarListFooter (SidebarSections.swift): Mais/Recolher a esquerda e, a DIREITA, Picker da quantidade exibida (0...total) — pedido do usuario para os DOIS seletores (Ferramentas e Modelos). visibleCount e @State por secao (default 6, sem persistencia); escolher N volta ao modo compacto com N (0 esconde a lista); Mais N = total - N. Ferramentas e Modelos viraram SidebarSections.swift para caber no limite de 400 linhas por arquivo.
- Relatorio: [VALIDACAO_0.57.md](VALIDACAO_0.57.md).

## Texto Total na ordenacao 0.56

- Opcao do Ordenar na sidebar (ferramentas): "Total do período" (era "TOTAL do periodo"); helps das duas secoes (Ferramentas e Modelos) em "Total". Rotulos de tokens IN/OUT/TOTAL (banners, linhas da sidebar e cabecalhos de paineis) PERMANECEM maiusculos — a convencao so mudou para a palavra em prosa.

## Toolbar padronizada 0.55

- Barra com 4 controles uniformes: Desfazer (icone), Atualizar dados (icone arrow.clockwise com help; contextMenu Reler todas as fontes preservado), Paineis (menu com SO Recolher todos e Expandir todos) e Novo painel = botao "+" (Menu com primaryAction addPanel; clique e segure abre Reabrir, que saiu do menu Paineis a pedido do usuario). Borda azul borderedProminent removida (mais discreto).
- Redesenhar NAO volta para a toolbar: fica so no menu Grafico da barra do sistema (ja existia la). isRedrawing segue na store para o estado interno.
- Relatorio: [VALIDACAO_0.55.md](VALIDACAO_0.55.md).

## Seletor de modelos na sidebar 0.54

- Nova secao "Modelos" na sidebar (Logo abaixo de Ferramentas neste Mac, mesmo gate showSidebarTools), copiada do seletor de ferramentas: Ordenar com DUAS opcoes (Por uso no periodo = padrao; Alfabetico; SEM Personalizada), linhas de 2 faixas (nome + TOTAL em cima; eventos a esquerda e IN/OUT a direita embaixo), toggle na cor do modelo (Palette.modelColor), compact prefix(6) + "Mais N com consumo" + Recolher.
- TODOS os modelos nascem LIGADOS (pedido explicito). `AppSettings.disabledModels: [String]` (normalizados) e `modelSort: ToolSortMode` persistidos; `setModelEnabled`/`isModelEnabled` na store; undo via UISnapshot.disabledModels.
- Desligar um modelo FILTRA eventos por nome cru (mapeamento raw->normalizado memoizado em disabledRawModelSet) ANTES das agregacoes: modelBars, allModelStats, modelBuckets e insights do heatmap ("Mais usados"/"Uso recente") perdem o modelo e suas variantes de esforco. Modelos fixados (pinned) desligados tambem saem: desligar vence. Inventario da sidebar (inventoryByModel) usa activeEvents: desligado continua listado, apagado; desligar FERRAMENTA tira os modelos dela da lista.
- Agregacao nova: `Aggregation.inventoryByModel(events:range:tools:)` (passe unico, [String: TokenTotals] com eventCount) memoizada como store.inventoryByModel; `sidebarModels(range:)` ordena por modelSort. ToolSortMode reutilizado; .custom cai em uso para modelos.
- Nao adicionar "Personalizada" ao seletor de modelos sem pedido (usuario questionou o que ela faz; la nas FERRAMENTAS ela usa a ordem manual de Settings > Ordem das ferramentas, com setas subir/descer).
- Testes em SeletorModelosTests (nascem ligados; desligar tira de bars/insights/grandTotal e undo restaura; inventario soma variantes com eventCount/IN/OUT e respeita ferramenta desligada; ordem uso/alfabetica). 320 testes.
- Relatorio: [VALIDACAO_0.54.md](VALIDACAO_0.54.md).

## Faixa personalizada recolhida na sidebar 0.53

- Secao Periodo da sidebar mostra por padrao SO o picker de preset e a linha de status (caption do intervalo). De/Até saem da vista default e aparecem automaticamente quando o preset e Personalizado (unico caso em que sao editaveis — antes ficavam visiveis, desativados e esmaecidos). Trocar para outro preset recolhe de novo. Sem estado persistido: todo launch nasce recolhido.
- Nao restaurar os DatePickers permanentes sem pedido explicito.
- Relatorio: [VALIDACAO_0.53.md](VALIDACAO_0.53.md).

## Linha de ferramenta da sidebar em 2 faixas 0.52

- toolRow (SidebarToolsSection): linha UNICA com nome + TOTAL em cima e, embaixo, "N eventos" grudado a esquerda e "IN ... | OUT ..." colados a direita (mesmo HStack com Spacer). PEDIDO EXPLICITO: sem mudar fontes, textos, cores ou espacamentos — so a disposicao. Nao voltar a 3 faixas nem mexer na tipografia.
- O espaco ganho e convertido em mais linhas visiveis: compact mostra prefix(6) (era 4; 4x3 linhas = 6x2 linhas na mesma altura) e o botao "Mais N com consumo" conta a partir de 6.
- Relatorio: [VALIDACAO_0.52.md](VALIDACAO_0.52.md).

## Barra de ferramentas do painel removida 0.51

- O ToolPicker (chips com toggle e IN/OUT) que aparecia acima do primeiro painel aberto foi EXCLUIDO a pedido do usuario: ele "pulava" de grafico em grafico (mostrava no primeiro painel nao recolhido, via showToolPicker no ContentView) e era redundante com a sidebar. Lig/desligar vive na sidebar (Ferramentas neste Mac) e na janela Ferramentas, que cobre inclusive ferramentas sem programa instalado (isToolAvailable inclui historico).
- Codigo morto removido junto: ToolPicker.swift, AppSettings.showPanelTools (setting e toggle "Exibir seletor acima do primeiro grafico" em Settings), UsageStore.selectableTools(range:), beginChipEdit/chipUndoOpen (agrupamento de undo exclusivo dos chips) e o teste selecionaveisExigemConsumoNoPeriodo, que cobria a API removida. ToolExpansion migrou para SidebarView.swift (uso da sidebar). sharedTools/setToolsOnAllPanels continuam (regra de reabrir painel e newcomers).
- Nao restaurar o seletor no painel nem o setting sem pedido explicito do usuario.
- Relatorio: [VALIDACAO_0.51.md](VALIDACAO_0.51.md).

## Periodo persistente e titulo sem slop 0.50

- O periodo escolhido pelo usuario agora persiste: `AppSettings` ganha `periodPreset`, `customPeriodFrom` e `customPeriodTo`; `applyPreset`, `setCustomPeriodFrom/To` (novos setters usados pela sidebar) e `undo()` chamam `persistPeriod()`. O init restaura o preset e reancora correntes no instante atual; custom restaura as datas gravadas. Sem isto, cada abertura voltava a `last7d` e o heatmap trocava de formato (diario 24x1h para semanal 6 faixas de 4h) so porque os dados foram atualizados. Janelas moveis continuam deslizando a cada recarga (contrato da 0.36 preservado); o que persiste e a escolha do preset, nao o instante.
- Titulo de painel e um NOME curto: `ChartPanel.acceptedTitle(_:kind:limit:)` rejeita texto que enche o limite de 80 (colagem de resposta de IA) ou vazio e devolve o titulo padrao do tipo do grafico (ex.: "Mapa de calor"). Vale na edicao (`editPanel`) e no carregamento do layout (abertos e fechados), e a limpeza e gravada de volta no settings na mesma abertura. SUBSTITUI a politica da 0.49 (sanitizar e manter o texto truncado), que deixava o slop reportado como titulo do primeiro grafico. `sanitizedTitle` continua como limpador interno (travessao, quebras, espacos).
- Init do UsageStore dividido em `restorePersistedLayout()` e `restorePersistedPeriod()`; migracao 0.42 e normalizacao de titulos gravam settings de volta somente quando mudam.
- Testes em TituloEPeriodoTests: colagem real (edicao, carregamento, gravacao da limpeza, fechados), periodo que sobrevive a reabertura (today e custom) e undo do periodo gravando a escolha. Suite: 317 testes.
- Relatorio: [VALIDACAO_0.50.md](VALIDACAO_0.50.md).

## Temas novos e heatmap a prova de compilacao 0.49

- AppTheme ganha paper, mint e win98 (todas as 8 superficies + rampa do heatmap): paper claro de papel (fundo 0xF7F5F0, acento azul-tinta 0x3B6EA5), mint claro (fundo 0xF0FAF5, acento esmeralda 0x10B981), win98 retrô (fundo teal 0x008080, cartao cinza 0xC0C0C0, acento navy 0x000080). Extras anteriores mantidos por decisao do usuario; seletor em 24 opcoes.
- Ponto fragil eliminado: heatmapColors era dicionario com force unwrap (tema sem entrada crasharia no primeiro heatmap e o compilador nao pega); heatmapSteps agora e switch exaustivo de expressao — tema novo sem rampa NAO compila. Caso .system dentro do switch (o if anterior nao dispensava exaustividade).
- Testes novos em PaletteModelTests: rampa de 4 passos distintos para TODOS os temas, politica de colorScheme (nil so no system) e nome de exportacao (ExportNaming.fileName: prefixo TokenGraph-, sem espacos, ASCII, carimbo ISO basico ate segundos). O teste pegou de imediato um bug do primeiro rascunho (interpolacao de [Character]).
- Exportacao de PNG via ExportNaming.fileName (Core, testavel): `TokenGraph-<titulo saneado>-<yyyy-MM-ddTHHmmss>.png` — o arquivo salvo NUNCA tem espaco (doc usa placeholder entre sinais de menor/maior).
- Seletor de tema na sidebar (Section Aparencia, acima de Ferramentas neste Mac): dropdown com Sistema no topo, grupo Escuros alfabetico, grupo Claros alfabetico (SidebarView: darkThemes/lightThemes ordenados por title).
- Lista de modelos do heatmap DENTRO da grade (overlay top-trailing, material 240pt, estilo slopmeter, pedido do usuario; revertivel): insightModelsBlock reutilizado, dados completos (Mais usados + Uso recente nao-redundante); streakInsights permanece abaixo do grafico. modelInsights removido (sem codigo morto).
- Guardas de titulo de painel (slop de IA colado no campo virou titulo real, pego pelo usuario): ChartPanel.sanitizedTitle (trim, \\n/\\t como espaco, em/en dash como hifen, espacos colapsados, limite 80 + ellipsis), aplicado em UsageStore.editPanel (keyPath == \\.title) e no carregamento do PanelLayout (painéis abertos e fechados). Teste colagemAcidentalNaoViraTituloDePainel usa o slop real reportado. (Politica substituida na 0.50: colagem que enche o limite volta ao titulo padrao do tipo, veja secao 0.50.)
- Campos de texto auditados: titulo do painel (guardado), caminho em ToolsWindow (contexto de caminho, baixo risco), nome de colecao e HEX em Settings (nome renomeavel e visivel so no seletor; HEX ja validado) — sem guarda adicional por decisao de escopo.
- Relatorio: [VALIDACAO_0.49.md](VALIDACAO_0.49.md).

## Auditoria externa aplicada 0.48

- Auditoria de bugs por agente externo foi VERIFICADA item a item antes de aplicar (2 confirmados, 2 refutados com prova, 2 com severidade derrubada): nunca aplicar findings de terceiros sem validar no codigo e no dado real.
- #1: warning "Dados anteriores preservados" so quando `events.count > offset` (ha dado preservado); falha sem historico mostra so o erro. Teste `falhaSemDadoAnteriorNaoAlegaPreservacao`.
- #6: aviso "Uso nao medido na fonte local" generalizado para todo o catch-all presente no disco (era hardcoded [.kimi, .cursorAgent]); cobre Claude Code Desktop (nao grava usage local, ver memoria claude-desktop-sem-usage-local) e Amp.
- #8: withSnapshot reporta as duas falhas quando divergem (`SnapshotFallbackError`); falha identica preserva o erro original com o tipo (teste `withSnapshotReportaFalhaOriginalEFallback`).
- REFUTADOS e arquivados: #2b (knownAvailableTools nasce com allCases em UsageStore.swift:135-136), #7 Hermes (sessao EXCLUI task usage: s.input == soma das task-vazias; nao subtrair task-filled e correto), Amp "dado em ~/.config/amp" (so plugins/ vazio), Kilo loader (kilo.db schema estilo OpenCode obtido, mas 0 linhas de mensagem — guardado para quando houver dado).
- Relatorio: [VALIDACAO_0.48.md](VALIDACAO_0.48.md).

## Borda de cabelo nos paineis e export Cursor direta 0.44

- PanelCard ganha overlay `strokeBorder(theme.cardBorder, lineWidth: 1)` sobre o card inteiro (cabecalho, seletores e grafico), por pedido do usuario: linha branca/cinza fina separando cada unidade.
- `AppTheme.cardBorder` (Theme.swift) dirige a cor por tema: `separatorColor` do sistema no tema automatico; branco 14% nos temas escuros e preto 10% nos claros. Borda nao entra no PNG exportado (exportBody nao e o card).
- CursorLoader: exportacao tenta primeiro `directSession` (URLSessionConfiguration.ephemeral com `connectionProxyDictionary = [:]`, conexao direta), depois `URLSession.shared` (proxy do sistema) como fallback; 3 variantes de cabecalho por sessao, 10 s por tentativa e 45 s de prazo total, para a passada direta nunca consumir sozinha o fallback. Motivo: WPAD/PAC ativo com host `wpad` insolvente travava todas as tentativas ate o prazo; direto confirma 200 em ~2 s.
- Insights do heatmap: `HeatmapInsights.recentIsRedundant` (recentModels == topModels) esconde a secao "Uso recente" quando a janela recente cobre o periodo inteiro (sempre em periodos de ate 30 dias); antes as duas secoes exibiam listas identicas.
- Relatorio: [VALIDACAO_0.44.md](VALIDACAO_0.44.md).

## Modelo efetivo por resposta do Devin 0.43

- DevinLoader le `metadata.generation_model` de cada mensagem; `sessions.model` e apenas fallback. O seletor do Devin troca o modelo no meio da conversa SEM atualizar sessions.model, e o consumo inteiro ficava rotulado como o modelo de criacao da sessao (swe-2-high na pratica): 2.389 respostas e 456M de tokens re-rotulados no historico do usuario, incluindo claude-opus-5-5-medium e gemini-3-8-flash-medium.
- Passos auxiliares do Devin (compactor, summarizer; lista fechada em `DevinLoader.auxiliaryGenerators`) contam no modelo padrao da sessao, por decisao do usuario. O detail do loader informa quantas respostas usaram auxiliar.
- Regra geral para qualquer fonte, valida para futuras ferramentas: modelo efetivo POR REGISTRO vence modelo de sessao/conversa; o da sessao e so fallback quando o registro nao traz o proprio. Codex, Zcode, OpenCode (por mensagem), Hermes (session_model_usage), Cursor (CSV por linha), Grok (modelUsage) e Qwen (registro de API) ja seguem; so o agregado por sessao do OpenCode mantem session.model como fallback residual.
- Re-rotulagem e automatica e sem migracao: devin e recarregado inteiro a cada varredura.
- Relatorio: [VALIDACAO_0.43.md](VALIDACAO_0.43.md).

## Guardas de texto, cores vizinhas distintas e ordem de paineis 0.42

- Barras por modelo (horizontal): o texto `valor | percentual` fica em linha unica (`fixedSize` + `lineLimit(1)`), com guarda (`Spacer(minLength: 12)`) entre nome e valor; o espacamento entre as linhas do bloco NAO muda (spacing 4 preservado por pedido do usuario).
- Vertical por modelo: dominio proprio `verticalValueDomain` (ChartSupport.swift); a maior barra ocupa ~87% da altura em linear E em log. Em log a folga tem que ser resolvida no espaco dos logaritmos (`exp(log(pico)/0.87)`); multiplicar o teto nao resolve porque log comprime o ganho relativo.
- Log default no vertical: `addPanel` e `defaultLayout` criam paineis `.modelsVertical` com `logScale: true`; migracao unica via `settings.migratedVerticalLog` ticka paineis verticais existentes no primeiro carregamento e persiste flag + layout; releituras respeitam o toggle do usuario.
- Cores por modelo: `modelHexes` refeita com 12 matizes separados (minimo ~53 de distancia RGB entre pares) e `Palette.distinctHexes(for:)` desempata na ordem de exibicao (janela de 3 vizinhos, distancia RGB < 72 gera troca por candidato derivado do nome com sal). Horizontal, vertical, legenda e chip usam o mesmo mapa: mesma ordem de exibicao => mesmas cores nos dois graficos.
- Cores por ferramenta: `Palette.distinctToolHexes`/`distinctSeriesColors` aplicam variantes de luminosidade (fatores 0.3/-0.3/0.5/-0.5/0.65/-0.65, escolhendo a mais distante dos vizinhos recentes) do tom configurado pelo usuario quando vizinhos ficam a menos de 72; usadas por SeriesChart, StackedToolChart e ToolHoverCard (mesma ordem alfabetica de ferramentas nos tres).
- Seta para cima ao lado do X no cabecalho: `movePanelUp` com undo e persistencia do layout; no primeiro painel o botao fica desativado e com opacidade 0.3.
- Relatorio: [VALIDACAO_0.42.md](VALIDACAO_0.42.md).

## Escala cheia e degradê do zero 0.41

- Plot do painel Barras verticais por modelo usa maxHeight infinita: a maior barra preenche a area disponivel, com o respiro do dominio (max*1.1) apenas para o chip do valor.
- Capsula do painel Barras por modelo e relativa ao maior modelo do periodo (nao ao TOTAL; o percentual do texto segue do TOTAL).
- Degrade: cor pura na ponta do valor e tom escuro no zero, nos dois sentidos (vertical: topo puro, base escura; horizontal: inicio escuro, ponta pura).
- Relatorio: [VALIDACAO_0.41.md](VALIDACAO_0.41.md).

## Valor do modelo acima da barra 0.40

- O valor do painel Barras verticais por modelo fica ACIMA do topo da barra (annotation position .top), em chip na cor do modelo com texto branco; nunca overlay dentro da barra, que em barras baixas colidia com os rotulos do eixo X.
- Relatorio: [VALIDACAO_0.40.md](VALIDACAO_0.40.md).

## Degrade, valor e legenda nos graficos de modelo 0.39

- Paleta deterministica por nome de modelo em Palette.modelColor/modelGradient (hash estavel, 12 cores): mesmo modelo, mesma cor em qualquer painel; vertical e horizontal compartilham as cores.
- Barra vertical: degrade do tom base no topo para a versao escurecida na base, valor compactado em branco no topo da coluna e legenda manual abaixo com linha extra de respiro entre o eixo e a legenda (legenda automatica desligada).
- Barra horizontal: capsula com o mesmo degrade no sentido da barra e track na cor do modelo a 12%.
- Relatorio: [VALIDACAO_0.39.md](VALIDACAO_0.39.md).

## Barras verticais com cor por modelo 0.38

- O painel Barras verticais por modelo usa foregroundStyle(by: Modelo), a mesma mecanica de cor por modelo de Linhas por modelo e Tokens por modelo; rotulo do eixo X na fonte padrao dos demais graficos (nunca reduzir a fonte do rotulo para caber).

## Agrupamento de variantes de esforco 0.37

- normalizedModel remove sufixos terminais de esforco em lista fechada (low, medium, high, xhigh, fast, slow, max, thinking, rapido), iterativamente e sem esvaziar o nome: variantes do mesmo modelo base somam numa linha (cursor-grok-4.5, swe-2, kimi-k3, claude-opus-5).
- Nomes de produto ou modelo distinto da familia NUNCA entram na lista de sufixos: flash, pro, mini, luna, sol, terra, astra, sonnet, opus e versoes (swe-1-6 vs swe-2) seguem separados. Ferramentas diferentes tambem seguem separadas (cursor-grok-4.5 vs grok-4.5).
- A lista de sufixos e fechada de proposito: nova variante de esforco so entra com evidencia de uso real e teste.
- Relatorio: [VALIDACAO_0.37.md](VALIDACAO_0.37.md).

## Periodos correntes e deteccao ampliada 0.36

- Periodos tem duas semanticas: correntes (Hoje, Semana atual, Mes atual, Ano atual ancorados a 0h local; a semana comeca na SEGUNDA) e janelas moveis (Ultimas 24 h fixas em 86400 s; 7 dias; 2 semanas = 14 dias; 30 dias; 3 e 6 meses; 365 dias, contados de agora). Ordem do menu = `allCases`: o valor QUEBRADO do calendario vem antes da janela movel equivalente (Hoje, 24 h, Semana atual, 7 dias, 2 semanas, Mes atual, 30 dias, 3 meses, 6 meses, Ano atual, 365 dias, Personalizado) e Personalizado fecha. `PeriodPreset.migrated` traduz valores antigos (day/week/month/year, e `fifteenDays` para `weeks2`) e loga valor desconhecido; nunca lancar erro em raw desconhecido. Correntes reancoram sozinhos na virada do dia via `slideCurrentPeriodIfNeeded`.
- Bug do Devin corrigido em duas camadas: UsageSources.extensions(for: .devin) inclui db/vscdb com accepts de sessions.db e state.vscdb na raiz; e UsageCache.currentStamps trata raiz-arquivo como stampavel pela extensao (json, jsonl, db, sqlite, vscdb), sem depender do catalogo da ferramenta. Regra: raiz-arquivo declarada e fonte canonica, sempre stampavel. Sem stamp o canReuseTool compara vazio com vazio e reusa para sempre (foi o congelamento do Devin).
- Ferramentas novas: antigravity (raiz ~/.gemini/antigravity, leitura alvo em conversations), dsh (comando dsh, apps DSH Desktop e Open DeepSeek Harness Desktop, dados ~/.dsh, ledger de uso em ~/.dsh/dsh-usage), codeamp e freeamp (raizes convencionais, sem instalacao na maquina). Qoder ganhou apps Qoder/Qoder IDE, comando qoder e leitura real em ~/.qoder/projects (nesta maquina o transcript registra usage zerado: 0 eventos e o valor correto da fonte); mimo ganhou o app Xiaomi MiMo AI. MiMo desktop e Electron sem banco de tokens legivel: deteccao de instalacao apenas.
- scanForTools no menu Grafico (Procurar ferramentas instaladas): marca pendingDetectionRefresh e recarrega por stamps, sem consulta remota; bootstrap e refreshFromDisk semeiam paineis apos a deteccao completar (seed pos-deteccao), para ferramenta descoberta entrar nos paineis na propria passada.
- Novo painel Barras verticais por modelo (ChartKind.modelsVertical): mesma agregacao de modelos (variantes do mesmo nome somadas por normalizedModel; familias distintas como flash nunca agrupadas), toggle Log.
- pinnedModels por painel (ChartPanel, persistido): modelos fixados entram em modelBars/modelBuckets mesmo abaixo do corte de 1% ou do limite; menu Adicionar modelo lista o levantamento completo (allModelStats) com acao Fixar e solta qualquer fixado, inclusive sem evento no periodo. Cache de agregacao inclui os fixados na chave (separador fora do alfabeto de nomes). Painel de modelo nao mostra seletor de Cores (nao tinha efeito).
- Revisao externa read-only do diff (Devin CLI) em 2026-09-24: 3 achados P2 (reancoragem, leitura do Qoder, corrida deteccao/seed) corrigidos no mesmo round, alem dos P3 aceitos (ordem do menu, 24 h fixas, log de raw desconhecido, plural do heatmap, comandos qoder, guard de usesModels). Relatorio: [VALIDACAO_0.36.md](VALIDACAO_0.36.md).

## Sidebar enxuta e Tokens por modelo 0.35

- Menu da esquerda usa sidebarTools: instaladas e com consumo no periodo. Instaladas sem uso e nao instaladas ficam somente na janela Ferramentas. O seletor de chips (selectableTools) exige consumo; historico com consumo segue selecionavel mesmo sem programa.
- Novo painel "Tokens por modelo" (ChartKind.stackedModels): barras empilhadas por dia por modelo de topo, com serie "Outros" que fecha a barra no TOTAL do dia. Mesmos controles e forma do Tokens por ferramenta; cores e limite seguem as regras de modelos.
- Relatorio: [VALIDACAO_0.35.md](VALIDACAO_0.35.md).

## Abertura verificada e cache a prova de corrupcao 0.34

- Nenhum dado do usuario em teste: store com preferencias injetadas neutraliza leitura e escrita do cache; `persistsUserData` expoe o modo. Teste compara a data do cache real antes e depois de uma recarga.
- Listas com chave repetida nao podem derrubar a interface: `uniqueByTool()` sanitiza status na carga e na recarga; sidebar e heatmap usam construcao segura. Cache com status repetido dispara releitura completa e e regravado.
- Empacotamento passa a verificar a abertura: app copiado para pasta temporaria, aberto, vivo por 12 s e sem relatorio de falha novo; caso contrario o empacotamento falha. SMOKE_TEST=0 desliga.
- Falha de fontes, falha ao gravar cache e status repetido registram em log do sistema.
- Relatorio: [VALIDACAO_0.34.md](VALIDACAO_0.34.md).

## Origens adicionais e disparos 0.33

- Disparos: titulo de painel grava settings com debounce de 400 ms e flush ao sair de cena; ligar ferramenta persiste o layout; denseCumulative e memoizado (hover nao recalcula a serie densa); a varredura de programas roda na abertura, em recarga forcada, ao mudar origens e no botao de Settings, nunca em recarga leve.
- Origens: CustomSource (ferramenta + caminho) em AppSettings, validado como a varredura (existe, legivel, arquivos reconhecidos) e com a pasta inicial como padrao. UsageSources.stampRoots leva as raizes customizadas a leitura, aos stamps e a reutilizacao de cache. Adicionar ou remover origem relê na hora.
- Sidebar: somente instaladas. A lista completa vive na janela "Ferramentas" (menu Grafico e Settings), com nao instaladas esmaecidas e o gerenciador de origens. O seletor do painel usa instaladas mais as com historico/uso.
- Relatorio: [VALIDACAO_0.33.md](VALIDACAO_0.33.md).

## Layout de paineis entre sessoes 0.32

- PanelLayout (panels, closedPanels, knownAvailableTools) persiste em AppSettings; chave opcional, retrocompativel. Nil significa nunca personalizado e o layout padrao volta a ser semeado.
- O init do UsageStore restaura o layout antes de qualquer semeadura; bootstrap nao ressuscita painel retirado. userChangedPanels e didSeedPanels nascem travados no restore.
- Toda mutacao de layout chama persistPanelLayout: editPanel, addPanel, closePanel, reopenPanel, removePanel, replacePanels, setToolsOnAllPanels, setPanelsCollapsed e undo.
- knownAvailableTools viaja no layout; newcomers continuam somando aos paineis restaurados, sem depender da sessao em que apareceram.
- Relatorio: [VALIDACAO_0.32.md](VALIDACAO_0.32.md).

## Deteccao e coleta confiaveis 0.31

- Registro unico no ToolID: commandNames, applicationNames e directoryAliases moram junto de sessionRoots. Novas ferramentas se declaram em um lugar; o scan consome o registro e o teste barra colisao de nomes.
- Deteccao roda junto de bootstrap e refreshFromDisk, alem do botao de Settings. Sem timer; a recarga e o gatilho.
- discoveryRoots (deteccao e disponibilidade) = sessionRoots mais variantes ~/.<alias>, ~/.local/share/<alias> e ~/.config/<alias>. Leitura e stamps seguem em sessionRoots.
- Agentes conhecidos sem integracao (lista curada em ToolDetection.unsupportedAgents) aparecem em Settings quando instalados; sem ferramenta ficticia nem totais inventados.
- withSnapshot aceita timeout; o banco do Devin usa 30 segundos para copia consistente apos tentar leitura direta. Banco aberto em WAL e legivel durante escrita, coberto por teste.
- Relatorio: [VALIDACAO_0.31.md](VALIDACAO_0.31.md).

## Devin com uso real 0.30

- Roots do devin apontam para os dados que existem de fato: `~/.local/share/devin/cli/sessions.db` e os state.vscdb de Devin e Devin - Next em Application Support. O antigo `~/.devin` so guarda configuracao de extensoes, sem uso.
- DevinLoader le, por resposta do agente em message_nodes, o JSON de metrics com input_tokens, output_tokens, cache_read_tokens e cache_creation_tokens. Cache entra no IN, conforme a convencao de OMP/Pi e Claude. Data e o created_at da mensagem; modelo vem da sessao correspondente via LEFT JOIN, que preserva contadores de sessao removida.
- As GUIs Devin.app e Devin - Next.app compartilham o mesmo banco do CLI; os vscdb delas nao guardam tokens.
- Bancos em escrita sao lidos por snapshot readonly; json_valid isola linhas malformadas sem derrubar a importacao. Schema incompativel falha alto com erro claro.
- Relatorio: [VALIDACAO_0.30.md](VALIDACAO_0.30.md).

## Recarga e revisao final 0.28

- Tolerancia a fonte removida cobre tanto a enumeracao quanto a coleta posterior de stamps. Omitir somente inexistencia comprovada; erros reais continuam propagados.
- Snapshots sem status devem ser normalizados na tarefa de fundo, antes de chegar ao MainActor. Nao voltar a percorrer eventos ou consultar presenca em disco no fallback da interface.
- Testes de remocao usam operacoes reais em diretorios temporarios, com ponto de leitura injetado para evitar corridas aleatorias.
- Relatorio: [VALIDACAO_0.28.md](VALIDACAO_0.28.md).

- 0.224: `ChartKind.leaderModel` ("Modelos mais utilizados", `LeaderModelChart.swift`): `Aggregation.leaderPerBucket` escolhe o modelo com mais tokens por bloco (empate: ordem alfabetica) sobre `store.modelBuckets` com limite maximo; barra com cor do modelo, mesmo intervalo automatico (`barInterval`) dos empilhados. Grade Adicionar da barra lateral aceita numero impar de tipos. Auto-refresh vem ligado em 60 min (0 = desligado; ver 0.223). Claude medido: ~2 s por recarga em 1,2 GB/824 arquivos; os maiores custos sao Devin (~10 s) e finalizar (~10 s), nao o Claude.
- 0.225: `SampleInterval.hours4` e `leaderDefault(for:)` (padrao do leaderModel por periodo; mes de calendario nao existe na escada, 365 dias usa 4 semanas). Rotulo do modelo acima de cada barra (annotation .top) e legenda inline no topo como nos demais. Paineis ja salvos mantem o titulo antigo "Modelo lider por intervalo" (titulo e dado do usuario).
- 0.226: legenda unica de rodape (`PanelChartLegend` sem `placement`; `ChartZeroLegend` e os verticais usam `FittingLegendRow`: ViewThatFits 14/8 pt de espaco, fonte 9 e 8 pt, quebra centrada so por ultimo). `ChartInlineLegend`/`ChartInlineLegendPlacement` e o parametro `inlineLegend` de `chartYDomain` removidos. No macOS `.caption2` = `.caption` (10 pt): reduzir com tamanho explicito.
- 0.227: cabecalho do painel com 3 degraus (`ViewThatFits`: tudo em uma linha; seletores + alternancias abaixo; Tipo/Adicionar numa linha e Visivel/Intervalo na seguinte). Rotulos "Visível:" com `.fixedSize()` (guarda em `GuardaDePoliticaSourcesTests.rotuloVisivelNuncaEspremido`).
- 0.228: revisao externa (Codex gpt-6-astra max, Cursor, Hermes, Devin, BitoReview; Grok sem cota, pi falhou ao carregar extensoes; saidas em `.build/revisoes/*-0227.txt`). Lider sobre `UsageStore.allModelBuckets` (todos os modelos ligados, memoizado). `leaderDefault(for:preset:)` e `efetivo(preset:)`: periodo corrente usa o preset (painel com periodo proprio usa `scalePreset`, senao `store.preset`; lote usa o preset da linha). `legivelParaBarras` aceita escolhido fora da escada (4 h). leaderModel sem Visivel e sem menu de fixar. Removidos `drawnPeaks`, `legendGuard`, `isExport` dos verticais e `LegendaFlutuanteTests`. Pendentes da revisao: varias janelas criam varios lacos de auto-refresh (pre-existente); nome de modelo maior que o painel inteiro na legenda.
- 0.229: `ChartPanel.init(from:)` troca o titulo provisorio "Modelo líder por intervalo" (so em leaderModel) por `defaultPanelTitle`. "Modelo líder" fica so no botao curto da barra lateral, como pedido.
- 0.230: skills. Fontes em arquivo (`SkillFileSources.swift`, carimbo por arquivo em `SkillCache.fileStamps`, leitura paralela em `importFiles`): Claude/CC Mirror/Qoder (`tool_use` Skill), Copilot (`tool.execution_start` skill), Grok (leitura de SKILL.md em updates.jsonl), DSH (zstd, `tool/call` skill, argumentos em texto), MiniMax (`toolResult` skill), Antigravity (pasta oculta `.system_generated`, via `listFiles`), pi/omp (`read` de SKILL.md ou `skill://`). Bancos (`SkillDatabaseSources.swift`, `extractNames` no lugar de `requiresRead`): Codex le todas as skills do item e `cat` multiplo (`codexSkillNames`), identidade thread+turno; Devin com CTE (data e modelo da chamada); Hermes `json_each`; OpenCode `session_message`; Mimo sem `external_import`; Cursor IDE (`state.vscdb`, data ISO) e Cursor Agent (`~/.cursor/chats/*/*/store.db`). Nome pelo caminho: `skillName(fromSkillFile:)` com prefixo de plugin. Regra 8 do cache (`currentRule`) rele tudo e troca os eventos de codex/devin/hermes/opencode/mimocode so no trecho que a fonte ainda cobre. Seletor dos paineis de skill por ferramenta/modelo: `ChartPanel.skillFocus` + `skillStats(focus:)` (`SkillUsageChart.focusOptions`). Origem regra 2: Hermes `session_source=oneshot`, Copilot `client_name` (CopilotClients.swift), Claude `sessionKind=bg`; leitores Hermes e Copilot versao 1 (releitura). Titulo do painel: `Text` ate o clique (`PanelCard.editingTitle`); titulo provisorio em `ChartKind.renamedLegacyTitles`. Sonda: `TG_SKILL_PROBE=1 swift test --filter realSkillProbe`. Banco conferido contra `.build/backup/2026-10-20T221525-usage-antes-0.230.sqlite3` com `.build/compara_backup.sh`: nenhuma ferramenta perdeu linhas ou tokens.
- 0.231: skill injetada inteira conta como uso (`SkillInjection.swift`). Claude/CC Mirror/Qoder: `hookInjection` le `hook_success` (stdout) ou `hook_output` (output) de SessionStart, exceto `SessionStart:compact`; nome por "full content of (your|the) 'x' skill" ou marca em `injectionMarkers` (so ponytail); modelo da primeira resposta real depois (`fillModels`, segunda passada so por `"type":"assistant"`, para cedo), injecao sem resposta real sai. pi: prompt de sistema (`content` + `sections`, `systemInjections`) com modelo do `model_change`. Filtro de linha aceita varios textos (`forEachJSONL(requiring: [Data])`, `FileSkillSource.needles`). Nomes com e sem prefixo de plugin juntados so na exibicao (`unifyingPluginPrefixes`, aplicado em `UsageStore.loadSkillEvents`; cache guarda o nome cru). Regra 9 do cache rele todos os arquivos. Zcode (rollout de 46 GB) e Cursor (1 transcricao) ficam fora. Banco conferido contra `.build/backup/2026-10-21T095552-usage-antes-0.231.sqlite3`: nenhuma ferramenta perdeu linhas ou tokens; cache de skills: claude 11 -> 349, pi 26 -> 69, qcoder 1 -> 2, demais iguais.
- 0.232: mapa de calor decide se o cartao "Mais usados" cabe ao lado (`HeatmapLayout.fits` com a celula minima); se nao cabe (3 meses = 92 colunas de dia na grade de horas), o cartao desce e a grade usa a largura toda; cartao em `.fixedSize()`, titulos com `lineLimit(1)` e linha das datas com altura fixa (o `Color.clear` crescia na vertical). Prazos de SQLite e do historico usam `SuspendingClock` (o `ContinuousClock` contava o sono: gravacao iniciada em DarkWake estourava no despertar seguinte, erros de 20/10 19:25 e 21/10 01:20 batem com o `pmset -g log`). `UsageArchive.save` tem segunda tentativa por `withTimeoutRetry` (transacao unica, rollback). Qwen: `usage_record.jsonl` tem uma linha por execucao; ao retomar, o Qwen reconstroi as metricas pela telemetria da conversa e perde os extras; resto por registro (`aggregateIdentity`, primeira linha mantem a identidade antiga, carimbo repetido nao conta de novo).
- 0.233: Leitura completa de skills (`SkillDeepScan.swift`): `deepScan` zera `stamps`/`fileStamps`, rele fontes normais e as pesadas de `heavySources` (Zcode `rollout/model-io-*.jsonl`: so ate 20 linhas, injecao do primeiro pedido, data `completedAt`, modelo `model.modelId`; Cursor `projects/*/agent-transcripts`: injecao por conversa, data de criacao do arquivo) e grava `SkillCache.leituraCompleta`. `SkillUsageLoader.carga` (NSLock) serializa `load()` e `deepScan()`. Store: `runSkillDeepScan`/`loadLastSkillDeepScan`; UI no fim de `SettingsDetectionView`. Sonda: `TG_DEEP_PROBE=1 swift test --filter realDeepScanProbe` (38 s, Zcode +18, Cursor +1). PNG: skills respeitam o Visivel; `PanelCard.usaAlturaPropria` (heatmap, models, skills) vale na tela e no PNG.
- 0.234: Exportar todos os graficos (`ExportAllCharts.swift`, menu Grafico): `PanelExportView` (`PanelExport.swift`) e o corpo unico do PNG (painel e lote); tema por ambiente `temaDoGrafico` (graficos leem `temaDoGrafico ?? store.settings.theme`; heatmap usa `ajustes`) e `exportTransparente`; pasta `ExportNaming.folderName`/`defaultBase` (Downloads, senao home). Varredura de conferencia: `TG_VARREDURA_EXPORT=<pasta>` (todos os periodos) e `TG_VARREDURA_TEMAS=1` (todos os temas) ao abrir o build; instrucao para IA em `docs/VERIFICACAO_VISUAL.md`. Desempenho: `blockFloor` com cache por dia civil para semanas (0,38 s -> 0,08 s em 265 mil eventos; antes o `sample` da rolagem mostrava 65% da thread principal em agregacao semanal). Heatmap: `HeatmapLayout.fitsBeside` (cartao ao lado so com celula >= 16 pt). Tentativa de alinhar colunas do mapa por hora a hora cheia foi desfeita (quebrava a regra de 42 colunas na semana); fica como decisao do usuario.
- 0.235: `CivilOffsets` e `DayStarts` (`CivilOffsets.swift`): fuso e inicio do dia por dia UTC, consulta direta so no dia da troca de horario; `Aggregation.FloorCache` usado por `blockFloor` (todos os agregadores), mapa diario/por hora e insights. `cachedNormalizedModel` sem `lowercased()` por evento. `ensureSkillEvents` so troca `skillEvents` se mudou (a troca limpa todo o memo). `withConnection` escala prazo explicito na segunda tentativa. `SkillUsageLoader.load` usa `carga.try()` e devolve o cache durante a leitura completa. `ExportChartsWindow.render` usa `ExportAllCharts.png`. Abertos (revisao de 21/10): varios lacos de auto-refresh por janela; legenda de rodape nao trunca nome longo; Devin recalcula impressao de todas as linhas a cada recarga (2-12 s); rotulo das barras verticais corta o sufixo do modelo sem hover; grafias glm-5-3/grok-4-7 do Devin nao unificadas; cores Pi/OMP sem contraste em tema escuro; rotulos sem acento na UI; desempenho: resolvedModelSelection sem memo, passes duplicados em modelBars/allModelBuckets, hover recalcula series sem memo (LeaderModelChart, ModelCharts, StackedModelChart), ChartExportItemView duplica PanelExportView.
- 0.236: series dos graficos com hover memoizadas no UsageStore: `leaderModelBuckets` (LeaderModelChart), `cumulativeModelBuckets` (ModelLineChart acumulado), `stackedModelPoints` com `Aggregation.otherModelPoints` (StackedModelChart). Sonda opt-in `TG_HOVER_PROBE=<copia do banco fora do WAL>` (`RealHoverProbeTests.swift`) mede conta direta contra cache.
- 0.237: `Aggregation.cachedNormalizedModel` cacheia por `event.model` (marca `contextualMark` para nomes DeepSeek, que seguem com a chave composta por data e provedor). `UsageStore.modelBars` usa `Aggregation.modelBars(from: allModelStats...)`; `modelBuckets` filtra `allModelBuckets`. Sonda `TG_HOVER_PROBE` imprime tambem o custo frio (`FRIO|...`).
- 0.238: `Aggregation.dottedVersion` no fim de `normalizedModel` (so exibicao; `identityModel` intacto): familia de uma palavra + `N-N` vira `N.N` (`glm-5-3` -> `glm-5.3`, `swe-1-6` -> `swe-1.6`); `claude-opus-5-5` e `gpt-4-1106` ficam. `runAutoRefresh(now:)` pula se outra janela recarregou ha menos de 90% do intervalo. Legenda: `fixedSize` nas linhas do `ViewThatFits`, item do `WrapLayout` limitado a largura da linha.
- 0.239: Exportar graficos (lote, `ExportChartsWindow.render`) monta `ChartPanel.novo` por linha e desenha com `PanelExportView(presetGlobal: row.preset)`; `ChartExportBatch.swift` ficou so com `PanelChartBody`. Guardas de politica do export apontam para `ExportAllCharts.swift` (render) e `PanelExport.swift` (intervalo).
- 0.240: cores de ferramenta nos temas escuros por `Palette.drawnToolHexes` -> `darkToolHexes`: parte das cores do claro (identidade), quem ja passa de 3:1 contra `darkReferenceBackground` (0x2D353B, o fundo escuro mais claro) fica exata e entra primeiro; as demais clareiam ate 3:1 e, se colidem, so clareiam mais (matiz nunca muda; girar matiz deixava o Claude Code amarelo). Distancia minima medida: 50 no claro, 19 no escuro (Copilot x CC Mirror). `SkillUsageChart` e `ToolsWindow` pela mesma regra. Calendario no Modelos mais utilizados: casos `months1/months3/months6/years1` em `SampleInterval` (`seconds` e a media; piso/fim por `floor`/`next`), `SampleInterval.options(for:)` no seletor, `efetivo` descarta bloco de calendario fora do leaderModel, `Aggregation.barSpan` usa o fim real, `calendarBlockLabel` no eixo e no hover.
- 0.241/0.242 (regras do usuario): mapa de calor por hora (`hourlyHeatmap`) na hora cheia, uma coluna por bloco tocado (`floor(inicio/bloco)` ate `ceil(fim/bloco)`, segundos civis via `civilDate`); multi-dia com coluna = dia (`heatmapColumnHours` devolve 24 quando ha faixas de hora), o que tirou a diagonal; `heatmapRowHours(escolhido:)` faz o Intervalo definir a faixa; cada celula tem `spanStart`/`spanEnd` da propria faixa e faixa fora do periodo fica -1. Chave do cache inclui a faixa. Teste `colunasDoMapaNaHoraCheiaComOBlocoAtualParcial`.
- 0.243 (usuario: "nada de pegajoso, algo simples"): bloco parcial nas barras por `Aggregation.isPartialBlock` (bloco que comeca antes do periodo ou termina depois). `ChartTimeAxis(periodo:)` poe `*` no rotulo (`barAxisLabel(period:)`), `PanelChartLegend(nota:)` mostra `partialNote` em texto simples no fim da legenda, mouse over por `barHoverLabel`. A barra nao muda.
- Continuidade (21/10): rotina de verificacao (custo por evento, medicao com `sample`, invalidacao de cache, revisao independente, varredura visual) e lista de abertos com arquivo:linha em RECOVERY_BACKLOG.md, secao "Continuidade". Plano de "Modelos mais utilizados" (variante com periodos rigidos; melhorias graficas so com aprovacao) no mesmo lugar.
