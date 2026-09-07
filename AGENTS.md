## Learned User Preferences

- Branch padrão é sempre `master`. Nunca criar, assumir ou pedir para trocar para `main` (agentes anteriores geraram confusão pushando `main`).
- Período padrão do app é `1 semana` (não 1 ano). Versionamento permanece 0.x para sempre; cada rodada sobe o minor e é proibido ir a 1.0.
- Nunca instalar nem usar `gh` ou `glab`; git, push e tags só por SSH. OAuth só como último recurso. Rótulos de tokens sempre em maiúsculas: IN, OUT e TOTAL. Nunca usar travessão (em dash) na interface ou em títulos.
- Não implementar um pedido pela metade; concluir todos os itens pendentes antes de parar. Não fazer alterações não solicitadas. Ao corrigir um problema, varrer o app inteiro atrás do mesmo padrão.
- Heatmap (ver também `docs/HANDOFF.md`): quadrado FIXO (`maxCell=24`). X e Y independentes. X = colunas 1/2/4/6/8/12 h conforme período/largura (1 dia → 24×1h; semana → ~4h). Y = faixas da hora do dia no multi-dia (semana: 00h…20h, 6 linhas); multi-dia NUNCA vira 1 linha. Semana = 7 dias de conteúdo. Cabeçalhos dd/MM. Banner IN/OUT/TOTAL.
- Insights do heatmap: não usar "30 dias" fixo; `recentWindowDays = min(30, heatmapContentDays)` (duração, não inclusivo); mostrar até 4 modelos em "Mais usados" e "Uso recente (N dias)". `HeatmapInsights` tem `topModels`, `recentModels`, `recentWindowDays` (`mostUsed`/`recentUsed` derivados).
- Testes nunca leem o settings.json real: `UsageStore(settings: AppSettings())` em todos. Formato de tokens: `180.5M` / `85.6B` / `1.0k` (ponto, uma casa, k/M/B). IN/OUT/TOTAL não duplicados no mesmo painel (heatmap só no banner). Totais batem com ferramentas selecionadas via `totalsByTool` em passe único.
- Agregações só pelos métodos memoizados do UsageStore (`buckets`/`totals`/`totalsByTool`/`modelBars`/`heatmapCells`/`insights`/…), nunca Aggregation direto com `store.events`. `store.range` é estável (travado em `applyPreset`). Cache de floor: chave `(timeInterval + secondsFromGMT) / divisor`. `refreshFromDisk` com guarda de reentrância.
- Gráficos: domínio Y `0...max*1.1`; toggle Log por painel; eixo X `chartXScale(domain: range)`; hover com RuleMark + cartão via `chartOverlay` (nunca annotation). Modelos: cores neutras/theme.accent, sem nulos, corte 1%, limite 5–12 em Settings; cartões/legenda só no primeiro gráfico. Linhas com interpolação linear.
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
