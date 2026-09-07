# TokenGraph — handoff e ordens do produto

Documento canônico para agentes e humanos. Em caso de dúvida, **este arquivo manda** sobre improvisação. Interface em pt-BR. Sem travessão (em dash) em UI ou títulos.

## O que é

App macOS (SwiftUI / SPM) que lê uso de tokens das ferramentas de código **neste Mac** e mostra heatmap, linhas, barras, acumulado e gráficos por modelo. Leitura local. Sem nuvem.

- Nome do produto: **TokenGraph**
- Pasta local do repo: `tokengrafos`
- Alvos: `TokenGraph` (app) e `TokenGraphCore` (núcleo)
- Branch padrão: **`master`** (nunca `main`)
- Versionamento: **`0.x` forever** (sobe minor por rodada; proibido 1.0)

## Remotes e publicação

- GitHub: `git@github.com:mauriciomenon/tokengraph.git` (remoto `github`)
- GitLab: `git@gitlab.com:mauricio.menon/tokengrafos.git` (remoto `gitlab`)
- Push e tags **só por SSH**. Não usar `gh` nem `glab`. OAuth só como último recurso.

## Heatmap (ordens sem contradição)

Estas regras substituem qualquer interpretação antiga que as contradiga.

### Quadrado

- Tamanho de exibição **fixo**: `HeatmapLayout.maxCell = 24`. **Nunca** crescer o quadrado para “preencher” a tela.

### Escalas são independentes

| Eixo | Papel | O que adapta | O que é proibido |
|------|--------|--------------|------------------|
| **X (colunas)** | Progresso no tempo do período | Duração de cada coluna: **1 / 2 / 4 / 6 / 8 / 12 h** (e 24 h = 1 dia só quando o período é longo), conforme duração do range e largura disponível (`maxColumns`) | Forçar “1 coluna = 1 dia” em gráfico de **1 dia** (ficaria uma coluna só). Colapsar o tempo do período numa única coluna por dia quando dá para usar blocos menores e ocupar a largura com o **mesmo** tamanho de quadrado |
| **Y (linhas)** | Faixa da **hora do dia** | Em multi-dia: semana → faixas de **4 h** (`00h`…`20h`, 6 linhas); mês → faixas de **2 h** (12 linhas). Em **1 dia**: o tempo vai no eixo X (colunas de 1 h), Y pode ter 1 linha | **Multi-dia nunca vira uma única linha horizontal** de quadrados. Não misturar: não mover a faixa horária do dia para o eixo X no lugar das colunas de duração |

Resumo operacional:

1. **1 dia** → muitas colunas de **1 h** (não uma coluna).
2. **1 semana** → **7 dias de conteúdo** (duração, não 8 por calendário inclusivo) + colunas de **~4 h** para aproveitar largura **sem** mudar o tamanho do quadrado + **6 linhas** `00h`…`20h`.
3. Período longo → coluna = dia, linhas = faixas de 2 h.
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

- Domínio Y `0...max*1.1`; Log por painel; eixo X `chartXScale(domain: range)`.
- Hover: RuleMark + cartão via `chartOverlay` (nunca annotation).
- Linhas com interpolação linear; buracos viram 0 (sem diagonal falsa).
- Modelos: cores neutras/theme.accent; sem nulos; corte 1%; limite 5–12 em Settings.

## Ferramentas e Settings

- Ordem: uso no período / alfabética / personalizada.
- Visibilidade ligada só com dados no período; não instalada esmaecida (salvo Settings).
- Settings: padrões de painel, ordem, limite de modelos, zerados, cores por ferramenta.
- zcode: `~/.zcode/cli/agents/*/transcript.jsonl`, eventos `model_complete` com `payload.usage`.

## Dados no disco

- Ajustes/cache: `~/Library/Application Support/TokenGraph`
- Cópia portátil: `~/.tokengraph`
- Migração automática de `TokenGrafos` / `.tokengrafos`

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
5. Commit/push só quando o usuário pedir; publicação usa SSH em `master`.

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
