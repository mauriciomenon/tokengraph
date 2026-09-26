# TokenGraph — handoff e ordens do produto

Documento canônico para agentes e humanos. Em caso de dúvida, **este arquivo manda** sobre improvisação. Interface em pt-BR. Sem travessão (em dash) em UI ou títulos.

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

- Dominio Y linear `0...max*1.1`; Log por painel usa dominio positivo e barras agrupadas com base 1. Eixo X `chartXScale(domain: range)`.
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
- Sidebar destaca TOTAL do periodo; eventos em disco ficam na ajuda. Modelos horizontais compactos usam denominador total, cobertura desconhecida e corte de 1% explicitos.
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
- Series mantem zeros e interpolacao linear, com pontos positivos e unidade temporal. Nao suavizar agregados de sessao inventando consumo entre horarios.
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

- Periodos tem duas semanticas explicitas: correntes (Hoje, Mes atual, Ano atual comecam a 0h local) e janelas moveis (Ultimas 24 h fixas em 86400 s, 7, 15, 30, 365 dias, 3 e 6 meses contados a partir de agora). PeriodPreset decodifica valores antigos (day, week, month, year) para os equivalentes novos e loga valor desconhecido; nunca lancar erro em raw desconhecido. Correntes reancoram sozinhos na virada do dia (slideCurrentPeriodIfNeeded, chamado pelo getter de range) e o menu agrupa correntes no fim, antes de Personalizado.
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
