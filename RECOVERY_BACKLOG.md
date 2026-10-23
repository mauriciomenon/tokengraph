# Pendencias de recuperacao

- Leituras completas que restam por recarga: Claude (cerca de 2 s), Zcode (cerca de 9 s com os transcripts), Cursor (3,7 s, vem da API) e, quando Devin ou Zcode mudam, o historico para reconciliar (cerca de 2,4 s). OpenCode e Hermes leem o banco no lugar, sem copia (0,3 s cada). O banco do Zcode (`~/.zcode/cli/db/db.sqlite`, modo de diario `delete`) nao abre em somente leitura (CANTOPEN, tambem no `sqlite3 -readonly`) e cai na copia de ~350 MB; investigar o motivo antes de pensar em `immutable`, que nao e seguro com o Zcode gravando.
- Leitura completa de skills (Ajustes): os transcripts do Cursor sao lidos inteiros, em fluxo, com filtro por marca e cancelamento por bloco. Neste Mac sao 296 arquivos, 14 MB, o maior 1,8 MB; teto por arquivo so com medicao de caso real maior, e sem gravar carimbo de leitura parcial (o arquivo seria pulado depois).
- XDG_DATA_HOME/XDG_CONFIG_HOME: os leitores (OpenCode, MiMo, Hermes e afins) usam caminhos padrao proprios em vez de `sessionRoots`; para honrar o XDG, as raizes efetivas tem de ser compartilhadas entre leitores, carimbos, deteccao e skills. Ate la a deteccao tambem ignora o XDG.
- Procura de fontes: assinaturas genericas (`usage.db`, `telemetry`, `db.sqlite`) geram candidatos falsos; ficam so como sugestao. Historicos do Claude e do Codex fora das raizes conhecidas nao tem assinatura propria ainda.
- Claude, pi e Gemini releem todos os arquivos quando um muda. Reaproveitar por arquivo, como o Codex, nao e seguro no Claude: a fusao das respostas e entre arquivos (sessao retomada copia o historico para outro JSONL) e guardar os registros por arquivo custaria centenas de MB. O cache de respostas ja evita refazer a fusao; pi e Gemini sao pequenos e precisam de medicao antes.
- Codex: a copia do historico do pai segue a janela de 1 s. Uma copia futura maior que 1 s passaria sem sinal; `Scripts/codex_replay_window.py` repete a medicao nas sessoes reais.
- Devin: leitura completa de seguranca a cada 24 h; a edicao de linha antiga e detectada a cada recarga pela impressao digital do conteudo.
- Eixo e rotulos de barra: nenhuma pendencia aberta.

- Reviews 0.29: alertas estruturais Qlty (SidebarView, AxisAggregation, HermesLoader, JSONSupport), API/cache modelGrandTotal sem consumidores no app e organizacao de AggregationSettingsTests ficam para avaliacao focada. Nao justificam refatoracao transversal sem beneficio demonstrado.
- Avaliacao Qlty: priorizar cobertura de saldo parcial, excesso e agregados orfaos no Hermes, e de ticks na volta do horario de verao. A complexidade nesses fluxos aumenta o risco de manutencao, mas nao demonstrou defeito ou gargalo. Sidebar e JSONSupport nao precisam ser divididos apenas para reduzir a pontuacao. Avaliacao por leitura de codigo e testes existentes.
- Integracoes: Bito staging habilitado, revisao efetiva ainda nao comprovada; Sourcery privado e CodeRabbit detalhado dependem do plano. Revisar controle do Qodo Fixer, que criou/fechou PR #2 automaticamente. Nao aplicar patch integral: altera contratos e pode introduzir crash. Qlty com acesso corrigido e resultados publicados.

- Revisao completa preparatoria 0.28 concluida; os dois caminhos de falha confirmados foram corrigidos. Sugestoes nao bloqueantes de reutilizacao de DateFormatter e centralizacao do caminho Cursor ficam para avaliacao focada, com evidencia de custo/risco antes de refatorar. Alertas de estilo e estados nao alcancaveis foram triados no relatorio 0.28.

- Validacao visual 0.23 encerrada na 0.24 por renderizacao nativa das views nas larguras minima/larga, incluindo caminhos longos e seletor expandido. Arraste real de janela continua sem evidencia por limitacao da automacao; nao foi contado como aprovado.

- Perfil de memoria executado na 0.25: 1.000 ciclos de agregacao com 500 mil eventos e amostragem do app. Cache de largura do heatmap corrigido. leaks ainda aponta ciclos NSXPCConnection/AppKit no macOS 27 beta: 35.872 bytes na abertura e 48.592 apos interacoes. Restricoes do processo limitam inspecao; nao afirmar ausencia de vazamentos nem atribuir todos ao app. Confirmacao em macOS estavel depende de ambiente disponivel; nao remover acessibilidade para esconder o achado.

- Deteccao de instalacao 0.22 cobre executaveis e aplicativos nos locais conhecidos. Extensoes de editores, comandos com outros nomes e diretorios externos precisam cobertura dedicada; ausencia no inventario nao prova desinstalacao. Historicos continuam disponiveis no segundo nivel.
- Omissao de ZCode.app, OpenCode.app, Devin.app e MiniMax Code.app corrigida na 0.27, com zcode validado visualmente. Correspondencias de outros bundles com CLIs e historicos precisam evidencia de identidade; instaladores e atalhos nao devem ser tratados como programa instalado sem validar o destino.

- Pico de persistencia reduzido na 0.21 com plist binario e agregacoes sem vetores temporarios; evidencias documentadas na rodada. Ensaio repetido executado na 0.25; limite de inspecao dos ciclos do sistema descrito acima. Primeira leitura do JSON legado ainda tem custo elevado; arquivos antigos permanecem como alternativa e ocupam disco.
- Fontes locais alem do Codex reutilizam cache por ferramenta; um banco SQLite alterado ainda exige sua releitura. Inicializacao precisa decodificar o snapshot persistido uma vez.
- Zcode sem IDs comuns usa maior TOTAL por sessao, informando divergencias. Uniao exata de fontes complementares exige identidade confiavel fornecida pelo produtor.
- Hermes e Grok possuem agregados por sessao/prompt, sem horarios de chamadas individuais. Nao inferir distribuicao diaria ausente na fonte.
- CodeWhale grava o uso so em sessoes interativas, ao fechar a sessao (cerca de 1 min depois), e so o TOTAL por sessao: sem IN/OUT nem horario por chamada. `codewhale exec` (com ou sem `--auto`) nao grava nada em disco; esse uso nao e medido. O registro fica na data da ultima atualizacao da sessao.
- Skills: o Cursor Agent nao grava horario nem modelo por chamada (vale o inicio da conversa, modelo vazio); o Antigravity nao grava modelo por passo; CC Mirror, CodeWhale, Qwen, Gemini, Kimi, Freebuff e WorkBuddy nao registram uso de skill no disco. Skills digitadas como comando de barra no Claude Code nao sao contadas (nenhuma no historico atual). Skill injetada por hook so conta quando o texto do hook cita o nome ("full content of ... skill") ou tem marca conhecida (`injectionMarkers`, hoje so o ponytail); no Zcode a injecao so aparece no rollout de 46 GB e no Cursor nas transcricoes; os dois entram so pela Leitura completa de skills (Ajustes > Deteccao). Sessoes do Copilot abertas pelo autopilot nao gravam consumo local, entao nao aparecem na origem.
- Kimi CLI e Cursor Agent sem contador local reconhecido: uso nao medido. Cursor Agent inclui armazenamento binario com schema nao decodificado. Nao inventar tokens a partir do texto dos transcripts.
- Pi usa as raizes padrao; diretorios externos configurados por variaveis do CLI precisam selecao explicita de fonte no app. Gemini JSONL de versoes mais recentes ainda nao tem leitor dedicado; formato JSON existente corrigido na 0.20.
- Redesenho semantico dos eixos do heatmap depende de proposta visual aprovada. Grade completa preserva a distribuicao temporal atual, inclusive celulas sem intersecao horaria.
- Gravacao de settings corrigida e testada. Falhas de leitura/migracao ainda precisam tratamento explicito em rodada especifica.
- SwiftLint continua zerado na 0.26. Semgrep sem achados, com parsing parcial de macros em AggregationHeatmapTests, CodexLoaderTests, SourceSelectionTests e SurfaceLoaderTests; nao contar linhas nao analisadas como verificadas. Testes de permissao exigem usuario sem privilegios de root; foram executados sob UID 501.
- Empacotamento seleciona motor native do SwiftPM com scratch separado por arquitetura em .build/package-ARCH. Esse motor esta depreciado no toolchain atual; migrar para produtos isolados do swiftbuild antes de sua remocao.
- Build release e 227 testes da 0.26 validados em macOS arm64. Intel fora do escopo por pedido do usuario; Windows/Linux nao suportados pela interface SwiftUI atual.

## Pendencias da importacao 0.161 a 0.177

Nao apagar registros incertos nem atribuir versao ou horario sem evidencia. Cada item comeca por um caso reproduzivel: fonte, SQLite, agregacao e GUI, com teste focado.

| ID | Pendencia | Proxima verificacao |
| --- | --- | --- |
| P01 | 175 registros Devin (TOTAL 21.840.364) sem identidade ou horario proprio | Exigir evidencia individual; nao redistribuir. |
| P24 | 58 eventos DeepSeek Flash em 10/09 e um alias sem versao unica provada (TOTAL 14.515.584) | Falta hora da troca e prova da rota na epoca. |
| P26 | Diario DSH cuja fonte foi removida | Criar fixture sem fonte antes de decidir patch; reimportacao ja corrige quando a fonte existe. |
| P02 | 103 requests Zcode ausentes e reconciliacoes Codex antigas | Confrontar fonte individual e SQLite antes de mudar soma. |
| P06 | DSH: tentativas, variantes de schema e cobertura diaria ambigua | Fixtures por variante. |
| P21/P05 | Pi/OpenCodex e gooeypi: camadas cliente e gateway | Falta identidade compartilhada para deduplicar. |
| P03/P04/P14 | Claude Desktop LevelDB, Kimi Desktop/CLI, MiniMax Agent, PISource, Gemini JSONL, Cursor Agent binario | Shell Electron ou tabela vazia nao prova ausencia de consumo. |
| P09/P10/P13/P15 | Desempenho e concorrencia da importacao | Sem repro propria; medir em Release. |
| P25/P20 | About durante a carga e redimensionamento real da janela | Sem causa isolada. |
| P12 | Empacotamento usa o motor native do SwiftPM (depreciado) | Migrar em mudanca separada. |

## Continuidade (21/10/2026): rotina de verificacao e proximos passos

Rotina a repetir a cada rodada (foi o que achou os problemas de 0.231 a 0.235):
1. Custo por evento: procurar calendario, fuso, `lowercased`, `String(...)` ou dicionario novo dentro de lacos sobre os ~265 mil eventos (`grep -rnE "(calendar|timeZone)\.[a-zA-Z]+\(.*(event|evento)\.date" Sources`). Usar `CivilOffsets`/`DayStarts`/`Aggregation.FloorCache` e `cachedNormalizedModel`. Teste de guarda: `AggregationFloorCacheTests`.
2. Medir de verdade: `sample TokenGraph 10 -file <arq>` enquanto rola ou passa o mouse (rolagem pelo kimi-cu com recorte minimo de tela) e somar as amostras da thread principal por funcao do app; repetir depois da correcao.
3. Invalidacao de cache: quem chama `clearAggregationCaches` ou incrementa `dataVersion`; reatribuicao com o mesmo conteudo (como `skillEvents`) refaz todos os graficos.
4. Revisao de codigo independente do diff da rodada (agente so leitura): regressao, codigo morto, duplicacao, comentario desatualizado, `try?` que engole cancelamento, prazo que nao cresce na segunda tentativa.
5. Varredura visual: `docs/VERIFICACAO_VISUAL.md` (`TG_VARREDURA_EXPORT`, `TG_VARREDURA_TEMAS`), agentes de 2 a 3 periodos cada; reconferencia focada so no que mudou.
6. Antes de publicar: suite inteira em serie, lint estrito nos arquivos alterados (comparar com o lint da versao anterior), backup com carimbo ISO, `compara_backup.sh`.

Abertos (conferidos em 21/10, 0.235):
- Feito na 0.236: lider, acumulado e "Outros" do hover saem do cache do UsageStore (`leaderModelBuckets`, `cumulativeModelBuckets`, `stackedModelPoints`). Sonda `TG_HOVER_PROBE` (banco real, 6 meses): por troca de bloco 0,72 ms -> 0,06 ms (dia) e 0,19 -> 0,06 ms (semana).
- Hover ainda refaz no body do empilhado `stackedOrder` + `stackedSegments` + datas (StackedModelChart/StackedToolChart): 0,67 ms por troca de bloco (dia, 369 pontos). `stackedSegments` depende do vao (altura do plot); memoizar com o vao na chave.
- Feito na 0.237: `cachedNormalizedModel` guarda o nome por nome cru (a busca de "deepseek" sem caixa rodava por evento): passe de modelo 0,24 s -> 0,07 s no banco real. `modelBars`/`modelBuckets` recortam `allModelStats`/`allModelBuckets` (um passe por periodo e intervalo, nao por limite e fixados). `resolvedModelSelection` normaliza por nome. `resolvedModelSelection` sem memo so roda em clique (desenho usa `disabledModelSet`/`displayPinnedModels`).
- `modelHex`/`originHex` montam chave e fazem cast por linha.
- Devin: `captureState` recalcula a impressao de todas as linhas a cada recarga (DevinDelta.swift:110-152); 2 a 12 s. O custo e a impressao digital de todas as linhas, que e o que pega edicao em linha antiga sem mudanca na sessao. Reduzir (ex.: so linhas de sessoes alteradas, completa na leitura de seguranca de 24 h) enfraquece essa garantia: decisao do usuario.
- Feito na 0.238: varias janelas recarregam uma vez por intervalo (`runAutoRefresh` com `lastAutoRefreshStart`); legenda corta nome maior que o painel (`WrapLayout.limitado`, `fixedSize` nas linhas do `FittingLegendRow`) com `.help`; eixo das barras verticais com `.help`; grafia com hifen do Devin vira ponto na exibicao (`Aggregation.dottedVersion`).
- Feito na 0.240 (decisao do usuario: clarear so no escuro): `Palette.darkToolHexes`, matiz preservado; ver HANDOFF.md 0.240.
- Feito na 0.238: acentos nos textos da interface (alvo TokenGraph). Mensagens do Core ficam sem acento de proposito: so aparecem como detalhe tecnico no registro de erros, que deduplica por `origem + detalhe` (`ErrorLogEntry.key`); trocar o texto de um aviso ativo ou de alerta da auditoria ja registrado o faria reaparecer como erro novo.
- Feito na 0.239: export em lote desenha por `PanelExportView` (sairam `ChartExportItemView` e `ChartExportSwitch`).
- Resto do hover no empilhado (`stackedOrder` + `stackedSegments`, 0,67 ms por troca de bloco) e `modelHex`/`originHex` por linha: desprezivel perto do desenho do Swift Charts; sem acao.

Modelos mais utilizados (depois das correcoes):
- O grafico atual confunde: a altura e o total do bloco e a sequencia parece crescimento. Manter como opcao avancada (intervalos livres).
- Feito na 0.240 (decisao do usuario: opcoes no seletor Intervalo so desse painel, Automatico continua padrao): `SampleInterval.months1/months3/months6/years1` (`calendarMonths`, `options(for:)`), piso e fim de calendario, barra no bloco real, rotulo do bloco. Dia e semana ja existiam (1 dia, 1 semana).
- Melhorias graficas so por proposta aprovada uma a uma e faceis de desfazer. Candidatas: altura igual (faixa) com o nome e a parcela do bloco; rotulo do periodo em cada barra ("semana de 13/10"); legenda fixa "modelo mais usado em cada <intervalo>"; barra como parcela (%) do bloco.

Decidido em 21/10 e feito na 0.241: colunas do mapa sempre na hora cheia, bloco atual parcial conta como coluna (mesmo numero de colunas; trecho antes da primeira hora cheia na primeira coluna).
Feito na 0.242: diagonal do mapa (coluna de horas com faixa de hora do dia) era erro; multi-dia passou a coluna = dia (usuario, 21/10).
Feito na 0.243 (usuario, 21/10): barra parcial fica como esta, com `*` no eixo, "* semana parcial" ao lado da legenda e no mouse over (`Aggregation.isPartialBlock`/`partialNote`).
Decisoes pendentes do usuario: pacotes/skills a remover ou desligar (tabela entregue na conversa de 21/10).
