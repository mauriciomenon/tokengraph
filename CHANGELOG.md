# Changelog

Formato baseado em [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).
Versionamento `0.x`: cada rodada sobe o minor. Não vai a 1.0.

## [0.48.0] - 2026-09-26

### Corrigido

- O aviso "Dados anteriores preservados" só aparece quando de fato havia dados anteriores preservados; numa falha sem histórico, a mensagem mostra apenas o erro da fonte (antes alegava preservação em vão).
- O aviso "Uso nao medido na fonte local; nao equivale a consumo zero" vale para todas as ferramentas sem loader dedicado que estejam presentes no disco (antes restrito a Kimi e Cursor Agent); cobre, por exemplo, apps que inferem no servidor sem registrar uso local, como o Claude Code Desktop.
- Quando a leitura direta e o snapshot de segurança falham com erros diferentes, o diagnóstico agora informa as duas causas (antes o erro do snapshot era descartado); falhas idênticas preservam o erro original e seu tipo.
- Amp: raiz adicional `~/.config/amp` no inventário (XDG), além de `~/.amp`.

## [0.47.0] - 2026-09-25

### Alterado

- Cards de mouse over e segmentos das barras empilhadas por dia em ordem de utilização do dia (maior consumo primeiro, desempate por nome), unificando com o comportamento do card do painel Tokens por modelo; valia para modelos, mas os cards das ferramentas (Linha, Barras, Acumulado, Barras por ferramenta) e os segmentos internos de cada barra vinham em ordem alfabética.
- O nome da ferramenta ou modelo no card de mouse over ganha a cor da própria ferramenta/modelo, além do marcador circular, para identificação imediata.
- Card de mouse over passa a abrir ao lado da linha de hover (à direita por padrão; à esquerda quando não couber), sem cobrir a barra sob o cursor, com altura presa ao topo do gráfico para não encostar no eixo 0 nem estourar o fim do gráfico.
- Tipografia do card de mouse over unificada: nome, valor e percentual na mesma fonte e corpo (a data permanece em destaque como título); os números deixam de usar fonte monoespaçada, que aparentava corpo maior que o resto da linha.

## [0.46.0] - 2026-09-25

### Alterado

- Legendas por ordem de utilização nos gráficos com legenda (Linha, Barras por ferramenta, Barras empilhadas por ferramenta, Linhas por modelo e Barras empilhadas por modelo); antes vinham em ordem alfabética. A cor de cada ferramenta permanece exatamente a mesma: só a ordem dos itens da legenda muda. Os painéis Barras por modelo e Barras verticais por modelo não foram tocados.
- Linhas por modelo e Barras empilhadas por modelo passam a usar a paleta determinística por modelo (a mesma família dos painéis de barras), em vez das cores automáticas do sistema de gráficos; a cor de cada modelo passa a ser a mesma em qualquer painel.

## [0.45.0] - 2026-09-25

### Corrigido

- Barras verticais por modelo: as colunas passam a seguir a ordem de utilização (tokens decrescente), a mesma do painel horizontal; antes o eixo era ordenado alfabeticamente pelo Swift Charts, que ignora a ordem dos dados sem um domínio explícito. Nenhum outro critério de ordenação do app foi alterado.

## [0.44.0] - 2026-09-25

### Adicionado

- Borda de cabelo ao redor da unidade completa de cada painel (título, seletores e gráfico), em cinza claro discreto que acompanha o tema: cor de separador do sistema no tema automático, branco translucido nos temas escuros e cinza nos claros.

### Corrigido

- Cursor: a exportação de uso passa a tentar primeiro uma conexão direta, imune a travar na resolução de PAC/WPAD do sistema (host `wpad` sem resposta), com a sessão do sistema como fallback para redes que exigem proxy; prazo total de 45 s e 10 s por tentativa, garantindo janela para o fallback.
- Insights do heatmap: a seção "Uso recente" fica oculta quando a janela recente cobre o período inteiro (por exemplo, em 1 semana), situação em que ela repetia a lista de "Mais usados" com os mesmos valores.

## [0.43.0] - 2026-09-25

### Corrigido

- Devin: o modelo de cada resposta passa a vir do campo efetivo `metadata.generation_model` da própria mensagem, com fallback para o modelo da sessão. Trocar de modelo pelo seletor no meio da conversa não deixa mais o consumo todo rotulado como o modelo com que a sessão nasceu (por exemplo, Claude Opus 5.5 e Gemini 3.8 Flash usados numa sessão criada como SWE-2 passam a aparecer com o próprio nome).
- Passos auxiliares do próprio Devin (compactor, summarizer) contam no modelo padrão da sessão: são consumo real da conversa, não modelo escolhido.

Validação: [relatório 0.43](docs/VALIDACAO_0.43.md).

## [0.42.0] - 2026-09-24

### Adicionado

- Botão de seta para cima ao lado do X no cabeçalho de cada painel: move o gráfico uma posição para cima, com Desfazer; no primeiro painel o botão fica desativado.

### Corrigido

- Cores por modelo: paleta com famílias de matiz bem separadas e desempate de vizinhança; colunas vizinhas não recebem mais tons quase iguais nos gráficos de barras por modelo, e o vertical e o horizontal mantêm as mesmas cores entre si.
- Cores por ferramenta nos gráficos de séries (Linha, Barras e Barras por ferramenta): ferramentas vizinhas com cores configuradas quase iguais recebem uma variante de luminosidade do próprio tom, preservando o matiz escolhido; o cartão de hover acompanha a cor exibida.
- Barras por modelo: o texto de valor fica sempre em uma linha, com espaço de guarda entre o nome do modelo e o valor; o espaçamento entre as linhas do bloco permanece o mesmo.
- Barras verticais por modelo: espaço de guarda no domínio do gráfico para o chip de valor não encostar na linha de seletores, tanto em escala linear quanto logarítmica.

### Alterado

- Barras verticais por modelo passam a abrir com a escala Log marcada por padrão; painéis já existentes recebem a mudança uma única vez e escolhas posteriores do usuário são preservadas.

Validação: [relatório 0.42](docs/VALIDACAO_0.42.md).

## [0.41.0] - 2026-09-24

### Corrigido

- Barras verticais por modelo: o gráfico ocupa toda a altura disponível do painel; antes o plot tinha altura fixa e a maior barra preenchia menos da metade da área visível.
- Barras por modelo: a cápsula passa a ser relativa ao maior modelo do período (a linha do topo preenche a largura; antes usava o TOTAL como denominador e ficava em menos da metade). O percentual do texto continua relativo ao TOTAL.
- Degradê da cápsula horizontal invertido: tom escuro no zero e cor pura na ponta do valor, demarcando a transição; o vertical mantém a cor pura no topo do valor e o escuro no zero.

Validação: [relatorio 0.41](docs/VALIDACAO_0.41.md).

## [0.40.0] - 2026-09-24

### Corrigido

- Valor do painel Barras verticais por modelo posicionado acima do topo da barra, em chip na cor do modelo com texto branco; antes o número ficava dentro da barra e, em valores baixos, descia e sobrepuña os rótulos do eixo X.

Validação: [relatorio 0.40](docs/VALIDACAO_0.40.md).

## [0.39.0] - 2026-09-24

### Adicionado

- Barras verticais por modelo: linha extra de respiro entre os rótulos do eixo e a legenda de cores, degradê em cada barra (tom base no topo, versão escurecida na base) e valor do modelo em texto branco no topo da coluna.
- Paleta determinística por nome de modelo: o mesmo modelo tem a mesma cor em qualquer painel e sessão; o painel horizontal de barras por modelo passa a usar as mesmas cores, com o mesmo degradê no sentido da barra e o trilho da cápsula na cor do modelo.

Validação: [relatorio 0.39](docs/VALIDACAO_0.39.md).

## [0.38.0] - 2026-09-24

### Corrigido

- Painel Barras verticais por modelo: rótulos do eixo X na fonte padrão dos demais gráficos (antes encolhiam demais, mesmo com espaço de sobra) e cada barra com a sua cor, pela mesma mecânica de cor por modelo de Linhas por modelo e Tokens por modelo.

Validação: [relatorio 0.38](docs/VALIDACAO_0.38.md).

## [0.37.0] - 2026-09-24

### Adicionado

- Variantes de esforço do mesmo modelo somam numa linha só nos gráficos de modelo e nos insights: sufixos terminais `low`, `medium`, `high`, `xhigh`, `fast`, `slow`, `max`, `thinking` e `rapido` são removidos de forma iterativa (Cursor com `cursor-grok-4.5-low/high/medium-fast` vira `cursor-grok-4.5`; Devin com `swe-2-high` e `swe-2-max` vira `swe-2`; `claude-opus-5-thinking-high` vira `claude-opus-5`).
- Modelos distintos da mesma família continuam sempre separados, como `glm-5.3` e `glm-5.3-flash`, `gpt-6-luna`, `gpt-6-sol` e `gpt-6-astra`, `claude-4.5-sonnet`, e versões como `swe-1-6` e `swe-2`.

Validação: [relatorio 0.37](docs/VALIDACAO_0.37.md).

## [0.36.0] - 2026-09-24

### Corrigido

- Devin volta a atualizar: o stamp do `sessions.db` não era coletado (extensão `db` fora da lista do devin) e o cache reusava para sempre os eventos da primeira leitura, parados em 16/09. Stamps agora cobrem `sessions.db` e os `state.vscdb`; raiz-arquivo declarada passou a ser stampável pela extensão, sem depender do catálogo da ferramenta, fechando a classe do bug para qualquer banco futuro. Validado no app rodando, de 13.756 para 23.457 eventos com o último no próprio dia.
- Preferências e layout salvos migram os períodos antigos (`day`, `week`, `month`, `year`) para os equivalentes novos, sem descartar nada; valor desconhecido deixa rastro no log do sistema.
- Períodos correntes reancoram sozinhos na virada do dia, mês ou ano com o app aberto; sem isto, Hoje exibiria o dia anterior até uma recarga manual.
- Últimas 24 h passou a ser janela fixa de 86.400 segundos, não o dia civil que encolhe ou cresce na virada de DST.
- A varredura manual semeia painéis depois que a detecção termina: ferramenta recém-descoberta entra nos painéis na própria passada, e a varredura não consulta mais a API remota do Cursor.
- Legendas do heatmap no singular com um dia ("1 dia · 1h", "Uso recente (1 dia)").

### Adicionado

- Períodos em duas semânticas no seletor e na escala própria dos painéis: correntes começando a 0h local (Hoje, Mês atual, Ano atual) e janelas móveis (Últimas 24 h, Últimos 7 dias, 15 dias, Últimos 30 dias, 3 meses, 6 meses, Últimos 365 dias). O range corrente desliza a cada recarga mantendo a 0h do dia.
- Ferramentas: Antigravity (`~/.gemini/antigravity`), DeepSeek Harness (comando `dsh`, apps DSH Desktop e Open DeepSeek Harness Desktop, `~/.dsh`), CodeAmp e FreeAmp registrados; Qoder reconhece os apps Qoder e Qoder IDE, o comando `qoder` e lê o histórico em `~/.qoder/projects` (nesta máquina o transcript registra uso zerado, então a soma é zero); Mimo reconhece o app Xiaomi MiMo AI.
- Menu Gráfico: opção Procurar ferramentas instaladas, que varre programas e dados agora e recarrega as fontes por stamps.
- Painel Barras verticais por modelo: uma coluna por modelo com a mesma agregação do painel horizontal, escala Log e domínio Y do app.
- Menu Adicionar modelo nos painéis de modelo: fixa no gráfico modelos do levantamento escondidos pelo corte de 1% ou pelo limite de linhas, com opção de soltar qualquer fixado, inclusive o que ficou sem evento no período. Painéis de modelo deixam de mostrar o seletor de Cores, que não tinha efeito neles.

Validação: [relatorio 0.36](docs/VALIDACAO_0.36.md), incluindo revisão externa read-only do diff e correção dos achados. Commits locais, sem push nesta rodada.

## [0.29.0] - 2026-09-08

### Corrigido

- Series densas nao repetem o limite inferior na hora de outono; eixo conserva inicio parcial na primavera.
- Corte de 1% por modelo considera TOTAL das ferramentas e periodo, inclusive eventos sem modelo.
- Gemini aceita somente arquivos de sessao diretamente em chats; Qwen preserva precedencia API com zero e informa sessao invalida.
- Edicoes individuais e coletivas de paineis sobrevivem ao bootstrap; ativacao do periodo proprio recalcula datas relativas.
- Inventario mostra eventos do periodo pelo mesmo passe dos totais e esmaece ferramentas nao instaladas ou sem consumo.
- Heatmap multidia conserva dd/MM; erros de cores em Settings usam AppTheme.
- Teste de persistencia usa destino temporario; cobertura inclui transicoes DST, limites de periodo e fontes invalidas.

Validacao: [relatorio 0.29](docs/VALIDACAO_0.29.md). Commits locais, sem push nesta rodada.

## [0.28.0] - 2026-09-08

### Corrigido

- Enumeracao ignora somente arquivos ou diretorios comprovadamente removidos durante o percurso, preservando erros reais de permissao e IO.
- Indicadores de snapshots legados e de falhas de recarga sao preparados na tarefa de fundo antes de atualizar a interface.
- Testes reproduzem remocoes nas duas etapas da enumeracao, preservacao de fontes saudaveis e falha de leitura sem cache.

Validacao e parecer preparatorio do PR: [relatorio 0.28](docs/VALIDACAO_0.28.md).

## [0.27.0] - 2026-09-08

### Corrigido

- ZCode.app passa a ser reconhecido como programa instalado, mantendo zcode no grupo de instaladas mesmo sem comando zcode no PATH.
- OpenCode.app, Devin.app e MiniMax Code.app, com identidade local confirmada, tambem passam a ser reconhecidos pelo inventario.
- Testes cobrem deteccao do bundle, agrupamento com e sem consumo e historico disponivel sem programa instalado.

Validacao e limites: [relatorio 0.27](docs/VALIDACAO_0.27.md).

## [0.26.0] - 2026-09-08

### Corrigido

- Fonte removida entre enumeracao e leitura de metadados deixa de abortar a recarga inteira. Erros reais de leitura continuam sendo propagados.
- Cache legado sem status preserva contagens e totais do inventario quando a verificacao das fontes falha.
- Diretorios excluidos das fontes genericas deixam de ser percorridos; falhas nesses diretorios nao bloqueiam a recarga de fontes validas.
- Heatmap diario conserva os tokens do primeiro dia quando o periodo comeca depois de meia-noite, sem alterar o recorte dos outros graficos.
- Testes de regressao cobrem desaparecimento de arquivo, permissao negada e recuperacao dos indicadores do cache legado.

Validacao, revisao do diff completo e limites: [relatorio 0.26](docs/VALIDACAO_0.26.md).

## [0.25.0] - 2026-09-07

### Corrigido

- SwiftLint zerado, sem desativar regras. Codigo gerado excluido; fontes, testes, scripts Swift e manifesto incluidos.
- Agregacoes, graficos e testes separados por responsabilidade. Resultados nomeados substituem tuplas extensas; Pi conserva identificador persistido `pi`.
- Cache do heatmap usa horas efetivas por coluna. Larguras equivalentes compartilham celulas e evitam novas varreduras; dados e selecao continuam invalidando o cache.
- Instrucoes locais de IA retiradas do indice preservando disco. Ignore cobre assistentes, editores e ambientes; nenhuma conversa exportada rastreada foi encontrada.
- README atualizado com versao, comandos, organizacao e limites reais de validacao.

Validacao: 220 testes, SwiftLint estrito, build arm64 e ensaios de memoria/desempenho. [Relatorio 0.25](docs/VALIDACAO_0.25.md). Intel fora do escopo desta rodada.

## [0.24.0] - 2026-09-07

### Corrigido

- Avisos recolhidos por padrao em uma linha com contagem; fontes e detalhes completos aparecem sob demanda.
- Botoes de graficos permitem duas linhas na sidebar estreita.
- Seletor expandido oculta a camada compacta e usa fundo opaco do tema, evitando sobreposicao visual.
- Layout de configuracoes e paineis validado por renderizacao nativa em larguras estreitas e largas, incluindo caminhos longos.

Validacao e limites: [relatorio 0.24](docs/VALIDACAO_0.24.md).

## [0.23.0] - 2026-09-07

### Corrigido

- Configuracoes usam seletor segmentado baixo e titulo unico; retiradas abas altas com rotulo repetido.
- Deteccao alinha ferramenta, tipo e caminho em colunas. Um programa e um diretorio cabem em duas linhas, com caminhos completos e quebra quando necessario.
- Sidebar usa duas linhas por ferramenta e elimina legenda redundante de ordenacao.
- Seletor expandido calcula altura pelas linhas, limitado a 300 pt com rolagem. Margens externas e intervalo entre paineis reduzidos.

Validacao e limites: [relatorio 0.23](docs/VALIDACAO_0.23.md).

## [0.22.0] - 2026-09-07

### Corrigido

- Padroes de cores, corte inicial e zerados aplicados nos paineis iniciais. Esconder zerados nasce ligado; preferencias explicitas antigas continuam respeitadas.
- Ordenacao da sidebar persiste; selecao vazia e permitida. HEX invalido informa erro sem substituir a cor anterior.
- Cortar inicio vazio fica acessivel em todos os tamanhos. Controles de cores sem efeito nos graficos de modelos foram retirados desses paineis.

### Alterado

- Seletores expandem primeiro programas instalados, depois todo o catalogo. Contagem de Mais considera somente instaladas recolhidas.
- Aba Deteccao mostra caminhos completos de executaveis, aplicativos e historicos, somente leitura. Historicos isolados nao comprovam instalacao, mas continuam utilizaveis.
- Avisos em lista com fonte normal, sem detalhes repetidos nas linhas das ferramentas. Ordem personalizada com nome Personalizada.
- Linhas temporais incluem marcadores positivos e unidade por intervalo; interpolacao linear e zeros preservados.
- Sidebar, cartao de painel e seletor separados de ContentView; descoberta em segundo plano concomitante com bootstrap.

Validacao e pendencias: [relatorio 0.22](docs/VALIDACAO_0.22.md).

## [0.21.0] - 2026-09-07

### Alterado

- Cache usa plist binario do Foundation, mantendo o schema v7, eventos e metadados. JSON antigo continua legivel como alternativa; falhas de leitura sao registradas.
- Agregacoes filtram durante a iteracao, totais usam uma passagem e corte do inicio vazio dispensa ordenacao.
- Eventos ativos compartilham armazenamento quando nenhuma ferramenta esta desabilitada; filtro permanece em memoria ao mudar periodo.

Validacao e pendencias: [relatorio 0.21](docs/VALIDACAO_0.21.md).

## [0.20.0] - 2026-09-07

### Corrigido

- Zcode combina banco, ledger e transcripts; sem identidade comum, escolhe maior TOTAL por sessao e informa a limitacao de cobertura.
- Hermes importa estado SQLite, consumo por modelo e auxiliar sem duplicar agregados. OpenCode inclui bancos adicionais, WAL e raciocinio separado do OUT.
- Qwen prioriza registros de API por sessao; Grok usa prompts concluidos. Kimi CLI e Cursor Agent sem contadores reconhecidos informam uso nao medido.
- Codex inclui sessoes arquivadas e preserva zero de ultima chamada apos reset. Gemini evita duplicar cache inclusivo e inclui raciocinio no OUT.
- Fontes genericas exigem contadores e datas de uso; data de modificacao do arquivo nao vira consumo.

### Alterado

- Cache v7 guarda intervalos de eventos Codex por arquivo, reutiliza arquivos inalterados e evita decodificar o cache completo em cada atualizacao.
- Botao Atualizar consulta Cursor e fontes locais alteradas; menu Reler todas as fontes forca reconstrucao. Falhas preservam dados e carimbos anteriores.
- Selecao de arquivos compartilhada com o cache ignora configuracoes, logs e arquivos sem consumo conhecido.

Validacao e pendencias: [relatorio 0.20](docs/VALIDACAO_0.20.md).

## [0.19.0] - 2026-09-06

### Corrigido

- Cursor autentica com cookie completo, rejeita respostas HTML e valida CSV; falhas preservam o cache anterior e linhas sem tokens aparecem na cobertura.
- Leitores JSONL reportam falhas e limitam memoria por registro; listas nao perdem eventos apos 4000 itens. Cache de entrada exclusivo entra no IN sem duplicar cache inclusivo.
- Cache v6 reutiliza fontes locais inalteradas e expira Cursor em 5 minutos; erros de gravacao de ajustes ficam visiveis.
- Metricas seguem as ferramentas do painel; periodos personalizados mantem dados historicos. Totais invalidos ou com overflow geram erro.
- Barras agrupadas em escala logaritmica, dominio empilhado, limites dos detalhes e espacamento dos eixos corrigidos.

### Alterado

- X fecha preservando configuracao na sessao; menu reabre, recolhe ou expande paineis. Lixeira exclui somente a configuracao e permite desfazer.
- Sidebar destaca TOTAL do periodo; modelos usam barras horizontais compactas com cobertura explicita; acumulado tem preenchimento mais discreto.
- Heatmap adapta largura com rolagem horizontal e insights responsivos, mantendo celulas fixas e faixas horarias.
- Series densas e disponibilidade de ferramentas ficam em memoria para evitar recomputacao e acesso a disco durante interacao.

Validacao e pendencias: [relatorio 0.19](docs/VALIDACAO_0.19.md).

## [0.18.0] - 2026-09-06

### Corrigido

- Heatmap conserva tokens de todo o intervalo, incluindo bordas parciais; janela recente usa a duracao anunciada.
- Grade completa e cabecalhos com largura explicita, mantendo celulas de 24 pt e faixas horarias.
- Cache observa WAL do SQLite e informa falhas de gravacao sem descartar dados carregados.
- Backup SQLite tem prazo global de 5 segundos e limpeza ao falhar.
- Empacotamento interpreta ARCHES sem expansao de nomes de arquivo.

## [0.17.0] - 2026-09-06

### Alterado

- Heatmap: eixos X/Y independentes; coluna adapta 1/2/4/6/8/12 h; linhas de hora do dia preservadas no multi-dia; quadrado fixo 24 pt
- Semana = 7 dias de conteúdo (duração); insights com `recentWindowDays` do período e até 4 modelos
- Período padrão do app = 1 semana
- Documentação canônica em `docs/HANDOFF.md`; README e `AGENTS.md` alinhados

### Corrigido

- Cabeçalhos do heatmap usam `dd/MM` (não nome de mês)
- Linhas densas sem diagonal em buracos; leitores Open Code / SQLite mais resistentes

## [0.16.0] - 2026-09-05

### Alterado

- Snapshot de cache na versão 4: loader falho guarda o aviso e não congela o disco
- Heatmap horário preenche o dia; granularidade de 92 dias tolera a hora extra do DST
- Gráficos só com ferramentas ligadas; override não liga ferramenta ausente no Mac
- Totais e ordem da sidebar usam o inventário do período, mesmo com a linha desligada

### Corrigido

- Cache write de Claude, Pi e OpenCode entra no IN, não no OUT
- ExtraLoaders não somam o usage do pai e da mensagem duas vezes
- Hora repetida no fim do DST não dobra tokens no heatmap
- Painel novo não usa `Set.prefix`; ferramenta nova após o seed entra em todos os painéis
- Testes de volume deixam de falhar por relógio; limites de dia usam datas fixas

## [0.15.0] - 2026-09-05

### Adicionado

- Gráficos de barras e linhas por modelo, com corte de 1% e limite de 5 a 12 colunas em Settings
- Escala logarítmica por painel
- Chave liga/desliga na barra lateral, válida em todas as agregações
- Leitor de sessões zcode
- Formato compacto de tokens (`180.5M`, `85.6B`, `1.0k`)

### Alterado

- Nome interno, cache e pastas de `TokenGrafos` para `TokenGraph`
- Heatmap em blocos de 2 horas no eixo Y (`00h`, `02h`, … `22h`)
- Eixo X dos gráficos: 2h quando cabe; senão 1/4, 1/3 ou 1/2 dia; depois dia/semana com rótulo `dd/MM`
- Seletor de ferramentas só no primeiro painel; os outros usam a mesma lista
- Ordem das ferramentas por uso do período, alfabética ou personalizada
- Totais IN/OUT/TOTAL na linha do cabeçalho; heatmap mantém o banner
- Agregações memoizadas no `UsageStore`; leitura de disco fora da thread principal

### Corrigido

- Curva negativa nos gráficos de linha (interpolação Catmull-Rom)
- Rótulos `00:00` repetidos sem data em intervalos longos
- Testes que liam ou gravavam o `settings.json` real
- Células do heatmap virando mega quadrado em ranges curtos
- Buckets misturando dias locais em fuso com horário de verão
- Painel com escala customizada de preset relativo que não deslizava no refresh

## [0.14.0] - 2026-08

TokenGraph 0.14 lê mais formatos locais e ferramentas extras.

## [0.13.0] - 2026-08

Layout denso, escala e ferramentas extras.

## [0.12.0] - 2026-08

Indicadores, IN/OUT e heatmap estável.

## [0.11.0] - 2026-08

Temas, cache e ferramentas extras.

## [0.10.0] - 2026-08

Snapshot inicial.
