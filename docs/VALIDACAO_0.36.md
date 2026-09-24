# Validacao 0.36

Rodada de 2026-09-24. Motivo: totais do Codex caindo ao longo do dia, Devin sem
atualizar e pedidos de periodos correntes, ferramentas novas e grafico vertical
de modelos.

## Metodo

- Suite completa com `DEVELOPER_DIR=/Applications/Xcode-beta.app/Contents/Developer swift test`.
- App de desenvolvimento (build debug do repo) executado com os dados reais do
  usuario; leitura do log unificado (`/usr/bin/log show`, subsystem
  `br.menon.tokengraph`) e conferencia do cache gravado em
  `~/Library/Application Support/TokenGraph/usage-cache.plist`.
- Consultas diretas nos bancos das ferramentas em modo somente leitura
  (`file:...?mode=ro`), sem escrever neles.

## Periodos: confirmacao do sintoma e semantica nova

- Causa dos totais do Codex caindo: todos os presets eram janelas moveis
  (`Models.swift` gravava `day = DateComponents(day: -1)`); "1 dia" media as
  ultimas 24 h e eventos de ontem a noite saiam da janela ao longo do dia. Nao
  ha bug de leitura do Codex.
- Novo conjunto em PeriodPreset, validado por testes: correntes começam a 0h
  local (`currentPeriodsStartAtLocalMidnight`, `todayRangeKeepsMidnightWhenDayAdvances`)
  e janelas moveis continuam contando para tras a partir de agora.
- Migracao de valores salvos validada (`legacyPresetRawValuesMigrate`):
  day, week, month e year viram last24h, last7d, last30d e last365d; raw
  desconhecido cai em last7d sem lancar erro. Painel legado sem
  pinnedModels decodifica com conjunto vazio.

## Devin: bug de cache eterno corrigido e validado no runtime

- Sintoma: cache com 13.756 eventos devin, ultimo em 16/09, enquanto o banco
  real tinha 23.472 linhas com metricas e escritas no proprio dia.
- Diagnostico: `UsageSources.extensions(for: .devin)` caia no default
  (`json`, `jsonl`), o `sessions.db` nunca recebia stamp e
  `UsageCache.canReuseTool` comparava conjunto vazio com conjunto vazio,
  reusando os eventos da primeira leitura para sempre. A leitura direta do
  banco (com WAL) sempre funcionou.
- Evidencia de apoio: copia do `.db` junto com o `-wal` le as 23.472 linhas;
  sem o `-wal` o arquivo nem abre; leitura direta ve tudo.
- Correcao: extensoes `db` e `vscdb` para devin e aceite de `sessions.db` e
  `state.vscdb` na raiz. Teste de regressao `devinStampsInvalidamCacheAnterior`.
- Validacao no app rodando apos o fix: cache com 269.619 eventos totais, devin
  com 23.457 (ultimo em 2026-09-24) e, na ultima semana, devin 7.525, codex
  3.630, omp 834, zcode 481, pi 283, opencode 121, cursor 37.

## Ferramentas: o que existe na maquina e como foi registrado

- Antigravity: dados em `~/.gemini/antigravity` (pasta `conversations` ainda
  vazia nesta maquina). Raiz registrada; leitura quando houver formato.
- DeepSeek Harness: comando `dsh` em `~/.local/bin`, apps DSH Desktop e Open
  DeepSeek Harness Desktop, dados em `~/.dsh`. Sessoes comprimidas em zstd e
  `usage-ledger.json` vazio: registro e deteccao agora, leitura quando a
  fonte publicar uso legivel.
- Qoder: dados reais em `~/.qoder` (a raiz `.qcoder` anterior nao existe);
  apps Qoder e Qoder IDE registrados, alias `qoder` adicionado.
- MiMo: CLI ja coberto (`~/.bun/bin/mimo`, `~/.mimocode`); app Xiaomi MiMo AI
  registrado. Bancos do app (`rolechat.db`, `session-review.db`) estao vazios
  e sem colunas de tokens; dados vivos em caches Electron sem formato estavel:
  deteccao de instalacao apenas, sem leitura inventada.
- CodeAmp e FreeAmp: registrados com raizes convencionais; nao instalados
  nesta maquina, aparecem somente quando detectados.
- Gemini, agy, cursor-agent, codex, claude, grok, codewhale, devin e devin
  next ja cobertos por registro ou loader dedicado; conferido no levantamento
  do cache (codex 225.598, devin 23.457, opencode 3.576, omp 2.819 eventos).

## Graficos e menu

- Barras verticais por modelo (ChartKind.modelsVertical): mesma agregacao do
  painel horizontal, com variantes do mesmo modelo somadas por normalizedModel
  e familias distintas (ex.: glm-5.3 e glm-5.3-flash) sempre separadas, teste
  existente de normalizacao preservado. Validacao visual abaixo.
- Menu Adicionar modelo: `allModelStats` devolve o levantamento sem corte;
  `modelBars`/`modelBuckets` incluem os fixados (`pinnedModels`) mesmo abaixo
  do corte de 1% ou do limite, coberto por
  `modelBarsPinnedIncludeModelsBelowCutoffAndLimit` e
  `pinnedModelsToggleAndLegacyPanelDecode`.
- Menu Grafico: Procurar ferramentas instaladas chama `scanForTools`, que
  marca `pendingDetectionRefresh` e recarrega por stamps; coberto por
  `scanForToolsRodaDeteccaoEmRecargaLeve`.

## Validacao de UI por acessibilidade e captura

Executada no app de desenvolvimento com os dados reais, lendo a arvore de
acessibilidade da janela principal (sem AppleScript; sem roubar foco) e
captura de tela da janela por id:

- Seletor de periodo abre com os 11 itens; a leitura em execucao ocorreu com
  a ordem da primeira build (Mês atual antes de Últimos 365 dias) e a ordem
  final, com correntes agrupadas antes de Personalizado, e garantida pelo
  teste ordemDoMenuAgrupaCorrentesAntesDoPersonalizado, pois o seletor e a
  escala propria seguem PeriodPreset.allCases.
- Ao aplicar Hoje, o range exibido foi 24/09/26, 00:00 ate 24/09/26, 14:41
  (0h local ate o momento) e o heatmap mudou de "7 dias . 6h" para
  "1 dias . 1h"; ao voltar para Ultimos 7 dias, range 17/09 as 14:43 ate
  24/09 as 14:43.
- Devin no topo da sidebar com 23.457 eventos no disco, a frente do Codex
  (225.598 eventos no total historico); indicadores IN 1.6B / OUT 7.3M /
  TOTAL 1.6B no periodo.
- Painel Barras verticais por modelo criado pelo botao da sidebar: captura
  confirmou 7 colunas com rotulos legiveis no eixo X (swe-2-high,
  deepseek-v4-flash, gpt-6-sol, gpt-6-astra, glm-5.3-flash, gpt-6-luna,
  glm-5.3). glm-5.3-flash e glm-5.3 renderizaram como colunas separadas,
  conforme a regra de nao agrupar modelos distintos da mesma familia. O
  unico texto elidido na captura foi o rotulo do proprio botao da sidebar,
  truncado com reticencias pela largura de 340 px, sem sobreposicao.
- Menu Adicionar modelo abriu listando os modelos fora do corte
  (auto | 3.0M, swe-2-max | 1.9M); apos fixar swe-2-max ele saiu da lista
  e surgiu a opcao "Soltar swe-2-max", que devolveu o estado anterior. O
  painel de teste foi excluido ao final, restaurando o layout do usuario.
- Limites desta inspecao: o CommandMenu Grafico da barra e o menu Novo
  painel da toolbar nao abrem com o app em segundo plano (menus de barra do
  macOS exigem app ativo), entao os itens "Novas barras verticais por
  modelo" e "Procurar ferramentas instaladas" desses menus ficaram
  cobertos pelo codigo e por teste, sem leitura da arvore. A janela
  Ferramentas tambem so abre por esse menu e nao foi inspecionada.

## Redimensionamento e tamanhos de janela

- A janela principal aceita tamanhos diferentes: o frame autosave do
  WindowGroup foi gravado em 1600x1000 e em 1100x720 (minimo declarado) e o
  app abriu exatamente nos dois, lidos por CGWindowList. A coluna lateral
  tambem aceita larguras dentro do intervalo declarado (300 a 400): o
  autosave do splitview gravado com 300 foi respeitado e voltou a 340. O
  splitter que a arvore de acessibilidade reporta como disabled e leitura do
  valor, nao travamento: a largura muda de fato.
- Captura no tamanho minimo (1100x720) inspecionada: pickers Tipo/Cores,
  checkboxes e heatmap sem sobreposicao ou corte. Unicos pontos: o titulo
  "da" do primeiro painel e o nome real dado pelo usuario (nao truncamento),
  e o rotulo do botao Barras verticais por modelo na sidebar elide com
  reticencias na largura menor, truncamento padrao de botao largo.
- Estado original do usuario restaurado ao final (frame 1280x840 e coluna
  340 gravados de volta nos defaults).

## Empacotamento

- `Scripts/package_app.sh` executado apos as correcoes da revisao externa:
  TokenGraph.app, TokenGraph-0.36.0.zip, TokenGraph-0.36.0.dmg e
  TokenGraph-0.36.0.dmg.zip gerados, e o smoke test aprovou: copia temporaria
  aberta, viva por 12 s, sem novo relatorio de falha.

## Revisao externa e correcoes do mesmo round

Revisao read-only do diff completo (commit a3005f1) pelo Devin CLI
(claude-opus-5-high, permission-mode smart, sem skills/subagents, ~20 min),
cobrindo os seis focos pedidos. Achados aceitos e corrigidos na mesma rodada:

- P2 periodos correntes nao reancoravam na virada do dia com o app aberto
  (Hoje mostraria ontem ate recarga manual): range agora chama
  slideCurrentPeriodIfNeeded, testado com now injetado.
- P2 Qoder era anunciado com dados reais mas sessionRoots continuava em
  ~/.qcoder (so o alias mudou): sessionRoots passou a ler ~/.qoder/projects,
  confirmado no disco como ~/.qoder/projects/<projeto>/<sessao>.jsonl no
  formato message/usage. Nesta maquina os 9 registros de usage do Qoder estao
  zerados na fonte, portanto 0 eventos e o valor correto; leitura fica pronta
  para quando a fonte publicar contagens.
- P2 corrida entre deteccao e seedPanelsIfNeeded: bootstrap e
  refreshFromDisk semeiam paineis novamente apos a deteccao completar;
  scanForTools deixou de consultar a API remota do Cursor.
- P3 aplicados: 24 h como janela fixa de 86400 s (nao dia civil afetado por
  DST), log de raw value desconhecido no decode de PeriodPreset, ordem do
  menu com correntes agrupadas antes de Personalizado, plural do heatmap
  ("1 dia"), comandos qcoder/qoder no registro, guarda de usesModels no
  toggle de fixados, chave de cache com separador fora do alfabeto de nomes,
  menu Adicionar modelo com acao "Fixar" explicita e secao "Soltar" cobrindo
  fixados sem evento no periodo.
- P3 reconhecidos e mantidos sem mudanca: raizes convencionais de codeamp e
  freeamp (sem instalacao para validar), conversation_summaries.db do
  Antigravity sem formato validado, eixo X do painel vertical sem truncamento
  proprio (o Charts elide automaticamente; comportamento conferido na
  captura com 7 modelos), mensagem de vazio igual ao painel horizontal.
- Mecanismo geral de stamps endurecido alem do devin: raiz-arquivo declarada
  e stampavel pela extensao em UsageCache.currentStamps, sem depender do
  catalogo de accepts da ferramenta; teste com banco temporario real. A
  sugestao de endurecer canReuseTool para stamp vazio (releitura de fontes
  ausentes a cada recarga leve) ficou registrada como pendencia de custo
  beneficio, pois trocaria o congelamento silencioso por dezenas de leituras
  vazias por recarga.

## Suite

- 294 testes em 20 suites, todos passando (eram 275 na rodada anterior).
  Novos: semanticas de periodo, reancoragem na virada do dia, janela fixa de
  24 h, migracao de raw values, ordem do menu, pinned models, levantamento
  completo, registro das ferramentas novas, regressao do stamp do devin,
  stamps de raiz-arquivo e varredura manual (scanForTools).

## Limites

- Menus da barra de menus e a janela Ferramentas nao foram inspecionados por
  acessibilidade (exigem app em primeiro plano); ver secao de validacao de UI.
- MiMo desktop, Qoder e DSH continuam sem leitura de tokens por ausencia de
  fonte local legivel; o registro nao inventa consumo.
- Commits locais no branch `dev`; sem push nesta rodada (pendencias de PR
  continuam aguardando decisao do usuario).
