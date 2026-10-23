## Learned User Preferences

- Backups internos do projeto ficam em `.build/backup/` (ignorado pelo Git), sempre com timestamp ISO no nome (ex.: `2026-10-07T103400-usage-antes-0.178.sqlite3`). Nunca apagar dados externos ao repositorio (/tmp, Application Support, fontes das ferramentas) sem pedido explicito.
- Erros de leitura: tratamento e fallback internos obrigatorios (ex.: segunda tentativa); o que restar aparece so como erro, em linguagem de gente, no registro circular aberto pelo titulo da barra. Nunca avisos.
- O banco SQLite deve guardar tudo o que for necessario e mais, por seguranca: o usuario pretende apagar as fontes originais.

- README, About e descricoes de PR devem ser diretos, profissionais e centrados no produto ou na mudanca. Evitar frases promocionais, linguagem robotica, historico da conversa e regras internas de agentes. Usar titulos concretos como Locais dos arquivos; explicar testes pelo que verificam, sem expor receitas internas de implementacao.
- Todo pedido de push significa publicar em GitHub e GitLab por SSH, salvo excecao explicita do usuario. Conferir o hash nos dois remotos antes de considerar concluido. Durante o trabalho, fechar uma versao (testada, versao nova) e publicar nos dois remotos pelo menos a cada 30 minutos; nunca publicar trabalho pela metade.
- Branch padrão é sempre `master`. Nunca criar, assumir ou pedir para trocar para `main` (agentes anteriores geraram confusão pushando `main`).
- Período padrão do app é `1 semana` (não 1 ano). Versionamento permanece 0.x para sempre; cada rodada sobe o minor e é proibido ir a 1.0.
- `gh` e `glab` estao liberados pelo usuario (13/10/2026) para releases com binario; git, push e tags continuam por SSH. OAuth só como último recurso. Rótulos de tokens sempre em maiúsculas: IN, OUT e TOTAL. Nunca usar travessão (em dash) na interface ou em títulos.
- Nada sem modelos externos: desenho e implementação passam por 3 a 4 modelos externos (ex.: `codex exec -m gpt-6-astra -s read-only`, `cursor-agent -p --mode ask`, `qwen --approval-mode plan`, `opencode run --agent plan`) antes de commit; achados listados em tópicos com arquivo:linha. Verificar desempenho, vazamento de memória, código morto e leitura/cache/redesenho sem necessidade em toda mudança.
- Não implementar um pedido pela metade; concluir todos os itens pendentes antes de parar. Não fazer alterações não solicitadas. Ao corrigir um problema, varrer o app inteiro atrás do mesmo padrão.
- Heatmap (ver também `docs/HANDOFF.md`): celula de ALTURA FIXA (`maxCell=24` de altura) e largura que estica ate 2x (48 pt) para a grade usar a largura do painel; painel apertado volta ao quadrado. Nunca crescer a ALTURA (o crescimento ate 40 pt foi rejeitado). X e Y independentes. X = colunas 1/2/4/6/8/12 h conforme período/largura (1 dia → 24×1h; semana → ~4h). Y = faixas da hora do dia no multi-dia (semana: 00h…20h, 6 linhas); multi-dia NUNCA vira 1 linha. Colunas na hora cheia, a última é o bloco atual parcial (0.241). Multi-dia NÃO vira coluna = dia (0.242 revertida a pedido do usuário, 22/10). Semana = 7 dias de conteúdo. Cabeçalhos dd/MM. Banner IN/OUT/TOTAL.
- Insights do heatmap: não usar "30 dias" fixo; `recentWindowDays = min(30, heatmapContentDays)` (duração, não inclusivo); mostrar até 4 modelos em "Mais usados" e "Uso recente (N dias)". `HeatmapInsights` tem `topModels`, `recentModels`, `recentWindowDays` (`mostUsed`/`recentUsed` derivados).
- Testes nunca leem o settings.json real: `UsageStore(settings: AppSettings())` em todos. Formato de tokens: `180.5M` / `85.6B` / `1.0k` (ponto, uma casa, k/M/B). IN/OUT/TOTAL não duplicados no mesmo painel (heatmap só no banner). Totais batem com ferramentas selecionadas via `totalsByTool` em passe único.
- Agregações só pelos métodos memoizados do UsageStore (`buckets`/`totals`/`totalsByTool`/`modelBars`/`heatmapCells`/`insights`/…), nunca Aggregation direto com `store.events`. `store.range` é estável (travado em `applyPreset`). Cache de floor: chave `(timeInterval + secondsFromGMT) / divisor`. `refreshFromDisk` com guarda de reentrância.
- Gráficos: domínio Y `0...max*1.1`; toggle Log por painel; eixo X `chartXScale(domain: range)`; hover com RuleMark + cartão via `chartOverlay` (nunca annotation). Modelos: paleta própria de modelos, sem nulos, corte 1%, limite 5–12 em Settings; cartões/legenda só no primeiro gráfico. Linhas com interpolação monotone (passa pelos pontos reais, sem pico falso).
- Ferramentas: ordem por uso do período / alfabética / personalizada; visibilidade ligada só com dados no período; não instalada esmaecida/fora da sidebar (salvo Settings); chips compactos com toggle colorido; sidebar inventário do Mac com "N eventos" e IN/OUT.
- Tema (AppTheme) dirige heatmap, sidebar e Settings. `redraw()` só no botão Redesenhar e após `refreshFromDisk`. UI não pode travar em leitura de disco; conferir contra prints com alinhamento constante. Não usar AppleScript/osascript para controlar o TokenGraph em execução (dispara diálogos de permissão no macOS).
- Settings concentra padrões de painel (tipo, cores, best fit), ordem, limite de modelos, zerados e cores por ferramenta. zcode: `~/.zcode/cli/agents/*/transcript.jsonl`, eventos `model_complete` com `payload.usage`.

## Learned Workspace Facts

- O produto se chama TokenGraph; a pasta local do repo continua `tokengrafos`.
- App macOS SwiftUI via Swift Package Manager, alvos TokenGraph e TokenGraphCore.
- Handoff canônico (ordens sem contradição): `docs/HANDOFF.md`.
- Cache e settings em `~/Library/Application Support/TokenGraph` e `~/.tokengraph` (migrados de TokenGrafos / `.tokengrafos`).
- Conta GitHub principal: `mauriciomenon`; remoto privado pretendido `github.com/mauriciomenon/tokengraph`.
- Conta GitLab: `mauricio.menon`.
- Interface em português do Brasil.
- Ferramentas locais relevantes: omp, agy, hermes, grok, mimo, codewhale, zcode, vscode, cursor-agent, qcoder, devin, minicode, kimi, ccswitch e variantes de proxy Codex/Claude.
- Referência visual do heatmap: slopmeter.
- Trabalho em SwiftUI deve usar a skill `swiftui-expert-skill`.
- `HeatmapInsights` expõe `topModels`/`recentModels` (até 4) e `recentWindowDays`; caption do heatmap horário segue `heatmapColumnHours`/`heatmapRowHours`/`heatmapPlan`.

## Autoria de commits

- Autoria e responsabilidade pertencem ao usuario. Proibido atribuir autoria ou coautoria a IA, agentes ou ferramentas em qualquer grau.
- Preservar a identidade Git do usuario. Nunca inserir trailers Co-authored-by de IA. Conferir autor, committer e mensagem antes de cada push.
