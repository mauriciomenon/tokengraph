# Changelog

Formato baseado em [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).
Versionamento `0.x`: cada rodada sobe o minor. Não vai a 1.0.

## [Unreleased]

## [0.257.0] - 2026-11-12

### Alterado

- O backup diário do histórico saiu da atualização dos dados: começa depois de o app ficar 10 min aberto e roda em segundo plano. Antes, no dia do backup, a atualização demorava minutos a mais com banco grande. Falha no backup aparece no registro de erros.
- `settings.json` e `procura.json` trazem no topo um aviso (`_aviso`) de que editar à mão pode impedir o app de abrir, e como voltar ao padrão.

## [0.256.0] - 2026-11-12

### Corrigido

- Histórico com a última linha incompleta (ferramenta encerrada no meio da gravação, ou lida enquanto grava) não zera mais a ferramenta inteira: essa linha fica de fora e o resto entra. Linha inválida no meio do arquivo continua aparecendo como erro.

### Desempenho

- Hermes e OpenCode deixam de varrer todo o histórico uma vez por sessão ao conciliar os totais.

## [0.255.0] - 2026-11-12

### Corrigido

- CLIs instalados por `npm i -g` sob nvm (inclusive em `XDG_CONFIG_HOME`), fnm, volta, pnpm, mise, asdf, npm global, deno ou yarn são encontrados mesmo com o app aberto pelo Finder; antes a ferramenta podia sumir do menu lateral apesar de ter histórico.
- VS Code Insiders é reconhecido (programa, aplicativo e histórico do Copilot Chat).
- A credencial de um cabeçalho `Authorization: Bearer|Basic` sai dos metadados gravados em qualquer caixa e tamanho; antes, `bearer` em minúsculas ou uma credencial curta passavam.

### Alterado

- O pacote passa a ser universal por padrão (Apple Silicon e Intel); o 0.254.0 abria só em Apple Silicon.
- A conferência do pacote que reprova caminho da pasta pessoal no binário não pode mais passar em silêncio.

## [0.254.0] - 2026-10-23

### Alterado

- A procura de fontes no sistema retoma na mesma pasta onde parou, mesmo que a lista de pastas procuradas mude entre versões ou com o XDG; pasta que deixou de existir recomeça do início, e as listas de pastas vistas em parte ou sem permissão não repetem itens.

## [0.253.0] - 2026-10-23

### Segurança

- Credenciais que aparecem nos históricos não são mais gravadas no banco: usuário e senha em URL (como a do repositório Git), tokens na query, `Bearer` e chaves com formato conhecido (OpenAI, Anthropic, GitHub, Slack, AWS, JWT) viram `[removido]`, e campos com nome de credencial (como `X-API-Key`) saem inteiros. O resto do metadado continua gravado. O banco deste Mac foi conferido e não tinha nenhuma.
- A consulta ao Cursor segue o proxy do sistema; antes, a primeira tentativa saía direta, sem passar pelo proxy configurado.

### Alterado

- O pacote não leva mais a hora do build, o commit nem dados da máquina de build (SDK, Xcode, sistema). O ZIP sai sem dono, grupo e atributos estendidos; ZIP e DMG saem com datas fixas e o DMG sem atributos estendidos.
- A procura de fontes no sistema também respeita `XDG_DATA_HOME` e `XDG_CONFIG_HOME`.

## [0.252.0] - 2026-10-23

### Adicionado

- `XDG_DATA_HOME` e `XDG_CONFIG_HOME` são respeitados: OpenCode, MiMo, Devin, Cursor Agent, CC Switch, Amp e os demais que gravam em ~/.local/share ou ~/.config são lidos na pasta definida, também com o app aberto pelo Finder (lidas do texto dos arquivos do shell, como `CODEX_HOME`). Leitura, detecção e skills usam a mesma pasta.

### Alterado

- Pico de memória menor ao abrir e atualizar: a memória temporária das leituras (históricos do Claude, skills instaladas, backup do banco) é devolvida durante a leitura, não só no fim. Neste Mac, ao terminar a abertura o app ficou em cerca de 600 MB em vez de 1,1 GB; a cópia comprimida do banco (semanal) passou de cerca de 1 GB de memória para 24 MB; a leitura das skills instaladas usa metade da memória.
- Abrir o app usa cerca de 100 MB a menos no início (o histórico das telas é montado direto, sem cópia intermediária) e o histórico das telas guarda as chaves de forma compacta (cerca de 25 MB a menos com o app aberto).
- Atualizar sem dado novo não redesenha mais todos os painéis.
- Passar o mouse sobre os gráficos empilhados, de linhas e de modelos não refaz mais a preparação do gráfico a cada movimento.
- "Exportar em todos os temas" não desenha duas vezes o tema atual.

## [0.251.0] - 2026-10-23

### Alterado

- Ordem padrão dos painéis: mapa de calor, barras verticais por modelo, modelos mais utilizados, barras verticais por ferramenta, skills, linhas e acumulados, barras, empilhamentos e, no fim, barras por modelo. Vale para Organizar, para Restaurar a ordem e para quem abre o app pela primeira vez.
- Cerca de 370 MB a menos de memória com o app aberto: entre uma recarga e outra, o app não guarda mais todos os eventos com detalhes (o banco tem tudo e as telas usam os delas). Uma recarga que traz dado novo relê esses eventos do banco antes (cerca de 8 s em segundo plano); se a releitura falhar, a recarga espera a próxima vez.
- Exportar gráficos usa menos memória: a imagem vai direto para PNG, sem cópias intermediárias.

## [0.250.0] - 2026-10-23

### Adicionado

- Procura de fontes no sistema automática: na primeira abertura e depois uma vez por semana, em segundo plano, o app procura históricos de ferramentas fora dos caminhos conhecidos (pasta do usuário, Application Support, ~/.local/share e ~/.config), só pelos nomes dos arquivos. Na primeira vez, um aviso no topo da janela explica que o app já pode ser usado, com Ocultar e Parar. A procura continua com a janela fechada e retoma de onde parou se o app for encerrado; o que ela encontra aparece na janela Ferramentas como sugestão.
- `CODEX_HOME` e `CLAUDE_CONFIG_DIR` são respeitados (uso, detecção e skills), também com o app aberto pelo Finder: o app lê o texto de ~/.zshrc, ~/.bashrc e afins, sem executar nada, e aproveita só essas duas pastas e os diretórios acrescentados ao PATH (para achar programas instalados). Nenhuma outra variável é usada ou guardada; nomes com KEY, TOKEN, SECRET, PASS, AUTH ou CRED são descartados.

### Alterado

- A procura de fontes nunca roda sem fim: cada passada tem prazo e teto de entradas. Quando uma pasta não termina a tempo, a passada seguinte tenta de novo com o dobro do prazo (até 8 vezes); só então ela fica marcada como vista em parte. Erro numa passada leva a nova tentativa depois de 1, 2, 4, 8 minutos e assim por diante. Parar guarda o que a passada já viu. Não segue links simbólicos e não entra na Library (exceto Application Support), no iCloud nem em pastas de sistema. Mesa, Documentos e Downloads entram: o macOS pede permissão; se negada, a pasta aparece como sem permissão e a procura segue. Neste Mac de teste, a procura completa levou cerca de 3 s.
- Origens adicionais: o campo começa vazio, o botão Escolher abre o seletor do macOS (com pastas ocultas) no lugar de Pasta inicial, e a pasta do usuário inteira, a Library e as pastas de sistema são recusadas. Subpasta sem permissão de leitura também recusa a origem. A validação tem prazo de 5 s; uma pasta grande demais é recusada com explicação, em vez de ser varrida inteira a cada recarga.

## [0.249.0] - 2026-10-23

### Alterado

- Menos memória durante o uso: o app não guarda mais, entre uma recarga e outra, o histórico completo do Devin e do Zcode (cerca de 130 MB de JSON) nem o JSON bruto das respostas do Claude, CC Mirror e Qoder (cerca de 100 MB). O banco continua com toda a evidência.
- OpenCode e Hermes são lidos direto no banco de cada ferramenta, sem copiar o arquivo inteiro a cada leitura (antes, cerca de 360 MB copiados; a leitura do OpenCode caiu de 0,8 s para 0,3 s). O Zcode também tenta a leitura direta e usa a cópia quando o banco dele não abre em modo somente leitura. A cópia continua como reserva quando um banco está ocupado ou não abre.
- Abrir uma janela nova (Cmd+N) não repete a abertura do app; só recarrega se a última recarga já passou do intervalo da atualização automática.
- Uma ação na interface grava as preferências uma vez só, e não uma vez por campo alterado.
- O empacotamento reprova se o app ou o DMG levarem banco, cópia, histórico de sessão ou preferências: o DMG sai só com o app e o atalho para Aplicativos, e o banco é criado vazio na primeira abertura.

### Corrigido

- Mexer no Devin.app ou no Devin - Next.app não faz mais o app reler todo o consumo do Devin: só o banco do terminal, de onde vem o consumo, conta para a recarga.
- Exportar gráficos e usar escala própria nos painéis não acumulam mais resultados na memória durante a sessão.
- Migrações das preferências feitas na abertura gravam a marca e os dados juntos; um encerramento no meio não deixa mais a migração pela metade.

## [0.248.0] - 2026-10-23

### Alterado

- Skills injetadas inteiras no início da sessão (hook do Claude, CC Mirror e Qoder; prompt de sistema do pi; e, na Leitura completa de skills, Zcode e Cursor) passam a ser reconhecidas pelas skills instaladas no próprio Mac, sem lista fixa no app. O app lê o começo dos SKILL.md das pastas de skills e de plugins das ferramentas e de ~/.agents, e a lista de pacotes do pi e do omp; o levantamento só é refeito quando essas pastas mudam.
- Cursor: só consulta cursor.com na primeira leitura dos dados e em Atualizar dados ou Reler todas as fontes. Procurar ferramentas, mudar origens e a atualização automática não vão mais à rede.

### Corrigido

- Cursor sem login (ou sem o banco do Cursor) não registra mais erro a cada atualização e mantém os dados do Cursor já lidos.
- Uso de skill contado por engano: no Zcode, a frase da descrição das ferramentas; no Cursor, um pedido do usuário que cita uma skill.
- Recarga sem dado novo não recalcula mais todos os gráficos; skill nova só refaz os gráficos de skill; abrir a seção Detecção dos Ajustes não repete a procura de ferramentas.
- Ajuda › Dados e privacidade alinhada ao app: o que é lido, onde grava, cópias temporárias e o registro do macOS, e o uso da internet (links do Sobre e Cursor).

## [0.247.0] - 2026-10-22

### Adicionado

- Ajustes › Procura de ferramentas instaladas: a cada abertura (padrão), uma vez por dia, por semana, a cada 2 semanas, por mês ou a cada 3 meses. Entre uma procura e outra o app usa a última salva; com o app aberto por dias, a atualização automática procura de novo quando o prazo vence. Os Ajustes mostram a data da última procura.

### Corrigido

- O pacote não leva mais dados da máquina de build: o binário saía com os símbolos de depuração, que traziam os caminhos de compilação desta máquina, e com uma referência ao Xcode que o app não usa. O empacotamento agora reprova se aparecer caminho da pasta pessoal, Xcode ou metadado de imagem gerada por IA.
- O ícone do app saía com uma credencial de conteúdo (C2PA) que identificava a imagem como gerada por IA. O ícone continua igual, sem esses metadados.

## [0.246.0] - 2026-10-22

### Adicionado

- Ajuda › Dados e privacidade: como liberar a primeira abertura no macOS, o que o app lê, onde grava, quando procura ferramentas, como funciona a atualização automática e a única conexão com a internet (Cursor, só com login e nunca na atualização automática).

## [0.245.0] - 2026-10-22

### Corrigido

- Mouse over do mapa de calor: o cartão mostra o período real da coluna (por exemplo 16/10 04:00 → 08:00). Antes a hora era arredondada para blocos de 6 h e a coluna das 04h aparecia como 00:00.
- Mouse over do mapa de calor: o cartão não é mais cortado na altura da grade e fica por cima da legenda quando passa dela.

## [0.244.0] - 2026-10-22

### Corrigido

- Mapa de calor da semana e de 2 semanas volta ao formato anterior: colunas de horas na hora cheia ocupando a largura do painel, com o bloco atual parcial no fim. A 0.242 tinha trocado para uma coluna por dia e a grade ficava pequena no meio do painel.

## [0.243.0] - 2026-10-21

### Adicionado

- Gráficos de barras: o bloco que o período não cobre inteiro (o do início, que começa antes, ou o atual, ainda correndo) ganha `*` no rótulo do eixo, a nota "* semana parcial" (ou dia, mês, trimestre…) ao lado da legenda e a mesma nota no mouse over. A barra continua igual.

## [0.242.0] - 2026-10-21

### Corrigido

- Mapa de calor de vários dias (semana, 2 semanas, 30 dias) sem a diagonal: cada coluna é um dia inteiro (00h a 24h) e cada linha uma faixa de horas do dia. Antes a semana usava colunas de 4 h, e cada coluna só podia acender a própria faixa de horário, desenhando uma escada.
- Uma coluna para cada dia que o período toca, inclusive o primeiro e o atual quando estão pela metade. As horas fora do período ficam vazias e nenhum uso some do mapa (na 0.241 o começo do primeiro dia era somado à coluna seguinte).
- O mouse over de cada quadrado mostra a faixa de horas dele, não o dia inteiro.
- No mapa de vários dias, o seletor Intervalo define a altura das faixas (1, 4, 6 ou 12 horas).

## [0.241.0] - 2026-10-21

### Corrigido

- Mapa de calor nos períodos móveis (últimas 24 horas, 7 dias, 30 dias): as colunas começam sempre na hora cheia (de 4 em 4 horas: 00h, 04h, 08h…; por dia: 00h a 24h) e a última coluna é o bloco atual, ainda incompleto. Antes cada coluna começava no minuto do início do período (14:55 a 18:55) e, nos 30 dias, a madrugada de hoje aparecia na coluna de ontem. A semana continua com 42 colunas; o pedaço antes da primeira hora cheia entra na primeira coluna, com o horário real no mouse over.

## [0.240.0] - 2026-10-21

### Adicionado

- "Modelos mais utilizados": o seletor Intervalo ganhou blocos de calendário (1 mês, 1 trimestre, 1 semestre, 1 ano). Cada barra é o mês, o trimestre (jan, abr, jul, out), o semestre ou o ano inteiro, com o rótulo do bloco ("out 2026", "4º tri 2026", "2º sem 2026", "2026"). Automático continua o padrão; os demais painéis não mostram essas opções.

### Corrigido

- Temas escuros: cor de ferramenta com pouco contraste contra o fundo (Codex, OMP, Kilo Code e outras) é clareada no desenho até 3:1, mantendo o tom. A cor salva nos Ajustes não muda; temas claros seguem iguais. A janela de ferramentas usa a mesma cor da barra lateral.

## [0.239.0] - 2026-10-21

### Corrigido

- Janela Exportar gráficos (lote): cada gráfico sai com o mesmo desenho do PNG de um painel e do Exportar todos: mesma altura, mesmo intervalo e, nos painéis de skill por ferramenta ou por modelo, o item escolhido no título.

## [0.238.0] - 2026-10-21

### Corrigido

- Modelos do Devin com a versão escrita com hífen (`glm-5-3`, `grok-4-7`, `gemini-3-8-flash`, `swe-1-6`) aparecem com o nome das outras ferramentas (`glm-5.3`, `grok-4.7`, `gemini-3.8-flash`, `swe-1.6`) e somam no mesmo modelo. O histórico gravado não muda.
- Com várias janelas abertas, a atualização automática roda uma vez por intervalo, e não uma vez por janela.
- Legenda dos gráficos: um nome maior que o painel inteiro é cortado com reticências em vez de passar da borda. O nome completo aparece ao parar o mouse sobre ele, na legenda e no eixo das barras verticais.
- Acentos nos textos da janela, dos menus, dos Ajustes, da janela de ferramentas e do Sobre ("Período próprio", "Organizar painéis", "Detecção", "Não instalada" e outros).

## [0.237.0] - 2026-10-21

### Corrigido

- Gráficos por modelo mais rápidos ao abrir, trocar de período e recarregar: o nome de cada modelo é reconhecido uma vez por nome, e não a cada um dos ~265 mil eventos. Cada agregação por modelo caiu de cerca de 0,24 s para 0,07 s.
- Painéis por modelo com limites ou modelos fixados diferentes não refazem mais a leitura de todos os eventos: reaproveitam o levantamento do período já pronto.

## [0.236.0] - 2026-10-21

### Corrigido

- Passar o mouse sobre os gráficos "Modelos mais utilizados", "Acumulado por modelo" e "Empilhamento por modelo" ficou mais leve: as séries vêm prontas do cache em vez de serem refeitas a cada bloco que o cursor cruza.

## [0.235.0] - 2026-10-21

### Corrigido

- Mais desempenho nos gráficos: o fuso horário e o início do dia passaram a ser calculados uma vez por dia, e não para cada um dos ~265 mil eventos, em todos os gráficos e no mapa de calor. O nome do modelo deixou de criar texto novo por evento.
- A atualização automática não refaz mais todos os gráficos quando as skills não mudaram.
- Gravação do histórico: a segunda tentativa agora tem prazo maior. Antes repetia com o mesmo prazo que tinha estourado.
- A leitura normal de skills não fica mais presa enquanto a "Leitura completa de skills" roda.
- Exportação em lote (janela Exportar gráficos): no modo sem tema, o cartão do mapa de calor fica transparente, como nas outras exportações.
- PNG de um painel: só é desenhado depois de confirmar onde salvar.

## [0.234.0] - 2026-10-21

### Adicionado

- Menu Gráfico > "Exportar todos os gráficos…": escolhe a pasta (padrão Downloads; sem Downloads, a pasta pessoal) e cria nela `tokengraph-<data e hora>` com um PNG por painel aberto, em `com-tema/` e `sem-tema/`. A opção "Exportar em todos os temas" grava também `temas/<tema>/`. Tudo é desenhado fora da tela: a janela não muda de tema.

### Corrigido

- Rolagem e carregamento lentos nos períodos longos (6 meses, ano): o agrupamento por semana recalculava o calendário para cada um dos ~265 mil eventos a cada desenho. Agora o início da semana é guardado por dia, e esse cálculo ficou cerca de 4 vezes mais rápido.
- PNG do mapa de calor de 3 meses: o cartão "Mais usados" desce para baixo da grade em vez de espremê-la ao lado. Na tela nada muda.
- PNG sem tema: o cartão do mapa de calor fica sem fundo, como o resto da imagem.
- Skills por ferramenta mostra os nomes do app (Claude Code, Codex), não os nomes internos. No PNG dos painéis de skill por ferramenta ou por modelo, o título diz qual item está escolhido.
- "Maior sequência" e "Sequência atual" com acento.

## [0.233.0] - 2026-10-21

### Adicionado

- Ajustes > Deteccao: "Leitura completa de skills". Relê do zero todas as fontes de skill e abre as que a leitura normal deixa de fora por serem grandes: o rollout do Zcode (só o começo de cada sessão) e as transcrições do Cursor. Só roda pelo botão e mostra a data, a duração e as chamadas novas por ferramenta. Na primeira leitura entraram 18 sessões do Zcode e 1 conversa do Cursor.

### Corrigido

- PNG dos painéis de skill: sai com as mesmas linhas do controle "Visível", como na tela. Antes saía a lista inteira, com centenas de skills.
- PNG de "Barras por modelo": a lista não cobre mais o título e o período. O painel usa a altura do próprio conteúdo, como na tela.

## [0.232.0] - 2026-10-21

### Corrigido

- Mapa de calor em "Últimos 3 meses": a grade de 92 dias não cabia ao lado do cartão "Mais usados". O cartão ficava espremido e esticava a área da grade, abrindo um vão grande entre as datas e os quadrados. Agora, quando a grade não cabe ao lado, o cartão desce para baixo dela e a grade usa a largura toda.
- Status vermelho com "Falha ao gravar cache: Tempo limite": a gravação começava, o Mac dormia no meio dela e, ao acordar, o prazo já tinha passado. Os prazos não contam mais o tempo de sono, e uma gravação que estoura o prazo tenta de novo antes de virar erro. Nada se perdia: a gravação seguinte entrava normalmente.
- Qwen: ao retomar uma sessão, o Qwen recalcula o total só com a conversa e perde os tokens extras da execução anterior (compressão, memória). O app usava só o último total e a sessão perdia esses tokens, o que gerou o alerta de queda. Agora o extra de cada execução soma.

## [0.231.0] - 2026-10-21

### Adicionado

- Skills carregadas no início da sessão por hook passam a contar: superpowers, repo-hygiene e ponytail no Claude Code e no Qoder, e o ponytail no prompt de sistema do pi. Cada abertura de sessão conta uma vez; a recarga após compactar e sessões em que nenhum modelo respondeu não contam. Nos últimos 30 dias o Claude Code foi de 11 para 347 skills.

### Corrigido

- A mesma skill não aparece mais com dois nomes: `using-superpowers` e `superpowers:using-superpowers` somam numa só linha, com o nome do plugin. Nomes que existem em vários plugins, como `code-review`, continuam separados.

## [0.230.0] - 2026-10-20

### Adicionado

- Skills de 17 ferramentas: agora entram Claude Code (inclusive skills de plugin), Cursor, Cursor Agent, Copilot, Grok, DSH, MiniMax, Antigravity, pi, omp e Qoder, além de Codex, Devin, Mimo, Zcode, Hermes e OpenCode.
- Skills por ferramenta e Skills por modelo ganham um seletor: "Todas" mostra o total de chamadas de cada ferramenta (ou modelo); escolher uma ferramenta ou um modelo mostra as skills dele, da mais usada para a menos usada. A escolha fica salva no painel.
- Origem detalhada: Hermes oneshot, Copilot aberto pelo autopilot ou pelo Hermes e Claude em segundo plano contam como automação.

### Corrigido

- Codex: um mesmo comando que lê várias skills conta todas (antes só a primeira), leituras por `cat` contam, e reler a mesma skill no mesmo turno não conta de novo.
- Devin: cada chamada fica na data e no modelo da própria chamada, não no início da sessão. A leitura das skills do Devin caiu de 16 s para 3,5 s.
- OpenCode: as chamadas desde 29/09 (tabela nova do banco) passam a contar. Mimo: sessões importadas do Claude Code não contam em dobro, e as chamadas no formato do Claude entram.
- Hermes: todas as chamadas de skill de uma mensagem contam (antes só a primeira).
- Título do painel: só vira campo de edição quando você clica nele. Antes o primeiro painel recebia o foco ao abrir o app e qualquer tecla reescrevia o título.
- Painéis Modelos mais utilizados com o título provisório "Modelo líder por intervalo" passam a "Modelos mais utilizados" na abertura, gravado no layout.

### Desempenho

- Skills em arquivo são relidas só no arquivo que mudou e em paralelo: a primeira leitura completa leva cerca de 30 s em segundo plano, as seguintes cerca de 0,1 s.

## [0.229.0] - 2026-10-20

### Corrigido

- Painéis do gráfico Modelos mais utilizados criados na 0.224 ainda tinham o título provisório "Modelo líder por intervalo". O título passa a ser "Modelos mais utilizados"; títulos escolhidos pelo usuário não mudam.

## [0.228.0] - 2026-10-20

### Corrigido

- Modelos mais utilizados: o líder de cada bloco é escolhido entre todos os modelos ligados. Antes, um modelo fora dos 12 mais usados do período nunca vencia, mesmo sendo o maior do bloco.
- Modelos mais utilizados nos períodos correntes: semana atual continua por dia na segunda-feira, mês atual por semana no começo do mês e ano atual em blocos de 4 semanas em janeiro.
- Intervalo de 4 horas escolhido à mão também engrossa sozinho quando as barras ficariam finas demais.
- Modelos mais utilizados não mostra mais o seletor "Visível" nem o menu de fixar modelo, que não mudavam o gráfico e alteravam o ajuste de outros painéis.
- O nome acima da barra mais alta fica dentro do gráfico também na escala log.

### Atenção

- A atualização automática de hora em hora (0.223) vale também para quem a tinha desligado antes da 0.223. Para desligar de novo, escolha "Desligada" em Configurações; a escolha agora fica gravada.

## [0.227.0] - 2026-10-20

### Corrigido

- Cabeçalho dos painéis em janela estreita: o rótulo "Visível:" não é mais espremido até virar uma letra por linha. Quando a linha não comporta todos os seletores, "Visível" e "Intervalo" descem para a linha de baixo. Vale também para o "Visível:" da barra lateral.

## [0.226.0] - 2026-10-20

### Alterado

- Legenda de todos os gráficos sempre no rodapé, centralizada e sem recuo lateral. A legenda tenta caber em uma linha (aperta o espaçamento e reduz a fonte até 8 pt); só quebra em duas linhas, centradas, quando nem assim cabe. A legenda flutuante no topo do gráfico e a folga que ela reservava no eixo Y deixaram de existir.
- Modelos mais utilizados: o nome acima de cada barra usa a cor de texto do tema.

## [0.225.0] - 2026-10-20

### Melhorado

- O gráfico passa a se chamar "Modelos mais utilizados" (na barra lateral continua "Modelo líder"). Cada barra ganha, acima dela, o nome do modelo com a versão (até duas linhas) e a legenda de cores no topo, como nos outros gráficos.
- Novo intervalo de 4 horas. Sem escolha manual, o gráfico usa 4 h para hoje e 24 h, 1 dia para 7 dias e semana atual, 1 semana para o mês atual e 30 dias, 2 semanas para 3 meses e 4 semanas para 6 meses, ano atual e 365 dias.

## [0.224.0] - 2026-10-20

### Adicionado

- Gráfico "Modelo líder por intervalo": uma barra por bloco de tempo, com a altura em tokens do modelo mais usado naquele bloco e a cor desse modelo. Usa o mesmo intervalo automático dos outros gráficos de série (por exemplo 4 h em um dia, 1 dia em uma semana, 1 semana em um mês, 1 mês em um ano). Passar o mouse mostra os modelos do bloco.

## [0.223.0] - 2026-10-16

### Corrigido

- CodeWhale: o consumo passa a ser lido. As sessões em `~/.codewhale/sessions/<id>.json` informam só o TOTAL de tokens, sem separar IN e OUT; cada sessão vira um registro que é atualizado quando a sessão cresce. Antes nenhuma sessão do CodeWhale era contada.
- Atualização automática com o app aberto: ferramentas sem nenhum arquivo novo (Devin, Zcode, OpenCode, Hermes) eram lidas de novo por inteiro a cada atualização, porque um aviso antigo no estado da ferramenta era tratado como falha. Agora são reaproveitadas.

### Melhorado

- Atualização automática vem ligada de hora em hora. Quem escolheu outro intervalo mantém a escolha; "Desligada" nas Configurações continua desligando.
- Backup diário do banco: a verificação completa de integridade roda só na cópia nova. O backup anterior só precisa abrir e conferir a contagem antes de ser substituído, o que encurta a primeira atualização do dia. Continua valendo: se a cópia nova tiver menos dados de alguma ferramenta, ou se o backup anterior estiver danificado, o anterior é guardado ao lado.

## [0.222.0] - 2026-10-14

### Corrigido

Achados da revisão externa (Codex gpt-6-astra max e Cursor) sobre as versões 0.214 a 0.221:

- CC Mirror e Qoder: a linha gravada pelo leitor anterior à 0.215 também é substituída quando a sessão vem dentro da mensagem (antes só a do envelope era reconhecida, e a resposta podia contar em dobro). Só se substitui a identidade antiga da própria linha, com a sessão dela.
- Histórico incremental (telas e reconciliação): depois de recuperar o banco de um backup, a leitura incremental podia reaproveitar dados do arquivo antigo. Agora ela confere se o arquivo do banco é o mesmo e, se não for, lê tudo.
- Grok: mudança só no resumo da sessão (`summary.json`) passa a ser percebida, e resumo ilegível vira erro no registro em vez de classificar o consumo como uso direto em silêncio.
- Seção Origem: continua visível enquanto houver alguma classe desligada, para dar como religar.
- Primeira abertura depois de atualizar de uma versão anterior à 0.214: a leitura rápida pedia a coluna de origem antes de ela existir e deixava um erro no registro. Agora lê sem a coluna até a migração.
- README: recursos atualizados (gráficos por modelo, origem do uso).

## [0.221.0] - 2026-10-14

### Corrigido

- Memória do leitor do Claude Code: em vez de guardar entre recargas todos os blocos das respostas e os registros de cada arquivo, guarda só um resumo de cada resposta e o resultado pronto (cerca de 160 MB a menos na medição direta). A recarga do Claude fica em cerca de 1,3 s (era 3,1 s antes das otimizações). O app medido na segunda abertura fica em 800 MB, abaixo dos 830 MB da 0.218.

## [0.220.0] - 2026-10-14

### Melhorado

- Recarga: o histórico usado para reconciliar DSH, Copilot, OpenCode, Qwen, Hermes, Zcode, Devin e MiniMax passa a ser lido só no que mudou no banco, como o histórico das telas. De cerca de 2 s para 0,02 s por recarga, com o mesmo conteúdo.

## [0.219.0] - 2026-10-14

### Melhorado

- Recarga do Claude Code de cerca de 3 s para menos de 0,2 s: arquivos sem mudança não são relidos e respostas com os mesmos blocos não são refeitas. A leitura completa continua acontecendo na primeira recarga depois de abrir o app; o resultado é o mesmo.

## [0.218.0] - 2026-10-14

### Melhorado

- Recarga mais rápida com o Devin: os eventos das linhas que não mudaram são reaproveitados na gravação, em vez de regravados a cada ciclo (cerca de 20 mil eventos por recarga).

## [0.217.0] - 2026-10-14

### Corrigido

- Nome do modelo do Bito: `moonshotai.kimi-k2.5` aparece como `kimi-k2.5`, no mesmo padrão dos outros Kimi (`kimi-k2.7-code`, `kimi-k3`). Também saem do nome exibido os fornecedores `meituan/`, `stepfun/` e o caminho `accounts/fireworks/models/`. Só muda o nome exibido; a identidade dos registros no banco é a mesma.
- Gráficos de origem: as cores seguem a mesma regra das séries de modelo (tons distintos entre si), no lugar de tons fixos parecidos. O preset detalhado usa nomes curtos: Automação Cursor, Automação Codex, Automação Claude, Automação Grok, Proxy OpenCodex, Proxy claude-tap.

## [0.216.0] - 2026-10-14

### Adicionado

- Gráfico "Acumulado por modelo": uma linha por modelo com a soma do início do período até cada ponto; o último ponto é o total do modelo no período. Usa o mesmo limite de modelos e os modelos fixados das Linhas por modelo.
- Skills por modelo entrou na seção Adicionar da barra lateral; agora todos os tipos de gráfico estão lá.

## [0.215.0] - 2026-10-14

### Corrigido

- Grok headless, CC Mirror e Qoder: com as fontes sem mudança desde a 0.213, o app reaproveitava a leitura antiga e a origem "Grok headless" e o leitor novo do CC Mirror e do Qoder não entravam. Essas três ferramentas agora são relidas uma vez depois de atualizar.
- CC Mirror contava em dobro depois da troca de leitor da 0.214: a linha gravada pelo leitor anterior ficava no histórico ao lado da nova (2 respostas viraram 4). O leitor novo declara a identidade antiga como substituída e a duplicata sai dos totais, sem apagar nada do banco.

## [0.214.0] - 2026-10-14

### Adicionado

- Origem do uso: cada consumo agora é classificado como uso direto, automação, proxy ou proxy + automação, sem mudar a ferramenta (a automação do Cursor continua no Cursor). Automação: Cursor Automation e Cloud Agent, Claude SDK (`sdk-py`, `sdk-cli`, `sdk-ts`), Codex exec e Grok headless. Proxy: pedidos que passaram por OpenCodex, claude-tap, VibeProxy, Claude Code Router ou ProxyPal. O histórico inteiro é classificado com a evidência já gravada no banco, sem reler as fontes.
- Seção Origem na barra lateral: liga e desliga cada classe em todos os gráficos, com TOTAL, IN, OUT e eventos do período (a classe desligada continua mostrando quanto pesa).
- Gráficos "Empilhamento por origem" (uso direto, automação, proxy, proxy + automação) e "Empilhamento por origem detalhada" (qual automação e qual proxy).

### Corrigido

- DeepSeek V4.1 Flash aparecia duas vezes nos gráficos de modelo: a rota Devin grava `deepseek-v4-1-flash` (hífen no lugar do ponto) e o nome não era reconhecido como `deepseek-v4.1-flash`.
- Kiro, Continue, Augment e outras ferramentas apareciam como instaladas só porque um gerenciador de skills criou `~/.<ferramenta>/skills`. Pasta que só guarda skills e plugins não conta mais como ferramenta presente.
- CC Mirror e Qoder passam a ser lidos no formato do Claude Code: cada resposta conta uma vez, mesmo gravada em vários blocos, e o mesmo id de mensagem em pedidos diferentes não se perde.

## [0.213.0] - 2026-10-12

### Corrigido

- Eixo X dos gráficos de barra por tempo (barras por ferramenta, empilhado por ferramenta e empilhado por modelo): com "Hoje" e barra de 6 h aparecia um "18:00" do dia anterior e um "13/10" depois do período. A folga das pontas, que só serve para a escala, cruzava a fronteira do bloco e o eixo rotulava os blocos vizinhos; rótulos e grade agora seguem só a faixa desenhada (12/10, 06:00, 12:00, 18:00). Conferido no app aberto.

## [0.212.0] - 2026-10-12

### Corrigido

- Ao abrir o app, o título do primeiro painel entrava em edição (o macOS dava o foco ao primeiro campo de texto), e qualquer tecla digitada editava o título; foi assim que o "Mapa de calor" ficou "Mapa de". A janela agora abre sem campo em edição.
- Registro de erros: as datas saíam no idioma do sistema ("12 Oct 2026 at 16:15") e agora seguem pt-BR ("12 de out. de 2026, 16:15"), também na janela Indicadores.
- Registro de erros: o botão "Marcar como conferido" aparecia cortado; os botões ficaram numa linha própria abaixo do título.

### Verificado no app aberto (0.212.0)

- Registro de erros: Copiar tudo copia o registro inteiro (89 linhas, mais recente primeiro) e Exportar… aparece; botões de Skills da barra lateral, menu de organizar painéis, cartão "Mais usados" do mapa de calor, eixo X do gráfico por modelo com 10 colunas (sem sobreposição) e cartão do gráfico de barras ao passar o mouse.

## [0.211.0] - 2026-10-12

### Corrigido

- Devin: edição de uma linha antiga (sem mexer na atividade da sessão) agora é detectada em toda recarga, não só na releitura de segurança. O app registra uma impressão digital do conteúdo bruto de cada linha (função `tg_fp` dentro do SQLite, sem interpretar JSON) e relê só as linhas que mudaram, além de voltar à leitura completa se uma linha for apagada e outra entrar com o mesmo id. A releitura completa de segurança volta a 24 h. No banco real: leitura completa 22,3 s, incremental 1,2 s, resultado idêntico. A primeira recarga depois da atualização lê tudo uma vez para gravar as impressões digitais.

### Verificado, sem mudança

- Codex, cópia do histórico do pai: a janela de 1 s continua. Foi testada a alternativa de provar a cópia por identidade do uso (mesmo último registro e mesmo acumulado do pai) nas 1.149 sessões filhas: 16% das cópias (10.050 de 62.830) não existem no arquivo do pai porque ele compactou o histórico, e 16 chamadas reais de subagentes repetem exatamente o uso do pai (herdam o mesmo contexto), então a identidade descartaria consumo verdadeiro. Com a janela, não há erro conhecido nos dados reais.

## [0.210.0] - 2026-10-12

### Corrigido

- Menu Reabrir e abertos seguem o critério escolhido em "Organizar" (por forma, por dados ou pelas Configurações), inclusive para painel fechado depois de organizar. Mexer na ordem das Configurações volta ao critério delas.
- Devin: a releitura completa de segurança passa de 24 h para 6 h. Uma edição externa em linha antiga, sem mexer na atividade da sessão, fica no máximo 6 h sem aparecer (antes 24 h). Não há sinal barato para detectar antes: a coluna da mensagem tem 1,9 GB e até medir o tamanho dela leva 10 a 19 s.

### Adicionado

- `Scripts/codex_replay_window.py`: mede nas sessões reais do Codex quanto da cópia do histórico do pai cabe na janela de 1 s. Resultado atual (1.149 sessões filhas): toda a cópia (cerca de 63 mil registros de contagem) cai em menos de 1 s, e a primeira chamada real da filha chega a 2 s ou mais. Rode depois de atualizar o Codex.

## [0.209.0] - 2026-10-12

### Adicionado

- Registro de erros (clique em TokenGraph na barra): botões **Copiar tudo** (todo o registro, do mais recente ao mais antigo, com origem, frase e detalhe) e **Exportar…** (grava um .txt). Todo o texto do registro passa a poder ser selecionado.
- **Marcar como conferido**: aparece quando há alerta da conferência do banco e apaga a bola vermelha dele. O alerta fica no histórico do banco e um alerta novo volta a acender. Falha de leitura não é afetada.

## [0.208.0] - 2026-10-12

### Alterado

- Zcode: os 69 transcripts (563 MB) passam a ser lidos em paralelo. A leitura da ferramenta cai de 6,7 s para 3,7 s no histórico real, com a mesma saída evento a evento (18.047 eventos); a junção e a deduplicação entre arquivos seguem a ordem por caminho.

## [0.207.0] - 2026-10-12

### Alterado

- Codex: quando uma sessão moderna muda (a que está em uso), as outras deixam de ser relidas. Antes bastava um arquivo mudar para os 389 serem relidos (cerca de 8 s por recarga). Só o arquivo alterado é lido, e a leitura completa continua sendo feita se ele perder algum id de resposta que entregava antes, se algum arquivo moderno sumir ou se a ferramenta for forçada. Conferido nos dados reais (184.514 eventos): trocar o primeiro, o do meio e o último arquivo moderno dá o mesmo resultado da leitura completa, evento a evento, em 0,25 a 0,4 s contra 46 a 49 s.

## [0.206.0] - 2026-10-12

### Corrigido

- Nome de modelo com texto de prompt. O leitor do Agy pegava o texto depois do primeiro " to " de qualquer mensagem que citasse os marcadores de troca de modelo (um pedido que mandava ler este repositório os cita), e 34 eventos de 12/10 ficaram com "establish a solid understanding of the relevant components..." como modelo em vez de "Gemini 3.1 Pro (High)", que estava no fim da mesma mensagem. Agora só vale a nota do próprio CLI (último bloco `<USER_SETTINGS_CHANGE>`, frase exata). As 34 linhas antigas são aposentadas pela identidade da versão errada, sem contar em dobro (conferido no banco real: as 34 identidades casam com as 34 linhas).
- OpenCode: 2 eventos de junho tinham o objeto `{"id":"big-pickle","providerID":...}` como nome de modelo; agora vale o `id`.
- Trava geral em `TokenEvent`: nome de modelo com quebra de linha, JSON, mais de 8 palavras ou mais de 100 caracteres é descartado (modelo desconhecido fica vazio) e registrado no log, em qualquer ferramenta.
- Revisão por Codex (gpt-6-astra, esforço máximo), Hermes e omp (Devin SWE-2 não entregou relatório), cada achado conferido no código:
  - Auditoria: o alerta de queda não some mais na gravação seguinte. Ele só sai de aberto quando o total volta ao que era antes da queda (antes, 6 M para 3 M para 3,1 M apagava o alerta com 2,9 M ainda faltando). Salto continua saindo na gravação seguinte. O texto passa a trazer a hora ("alerta de 12/10 15:30"), o que distingue duas quedas iguais.
  - O prazo de 24 h da leitura completa do Devin agora invalida o reaproveitamento do cache; antes só era conferido quando a fonte mudava.
  - A leitura de linhas do banco preserva o nome de modelo gravado (o filtro vale só para leitores de fonte e telas), para não mudar a identidade de linhas já gravadas. A identidade antiga dos agregados do OpenCode parte do modelo bruto.
  - Fechar um painel e adicionar o mesmo tipo reabre o fechado, em vez de criar outro; reabrir com o tipo já aberto só leva até ele, e o menu Reabrir não oferece tipo já aberto. O seletor "Tipo" mantém sempre o tipo do próprio painel.
  - A leitura paralela do Claude roda em lotes, com os maiores arquivos primeiro, e confere o cancelamento entre os lotes (custo de cerca de 0,2 s).
- Mapa de calor: o cartão de detalhes tem a largura do conteúdo, então um nome de modelo comprido esticava o cartão. O nome é cortado em 40 caracteres.

## [0.205.0] - 2026-10-12

### Adicionado

- Seta para mover o gráfico para baixo, ao lado da que já subia.
- Organizador automático no menu dos três pontos de cada painel ("Organizar todos os painéis"): pela ordem das Configurações, por forma (mapa de calor, barras, empilhados, linhas, skills) ou por dados (ferramenta, modelo, skills). Desfazer volta a ordem anterior.

### Alterado

- Devin: a recarga deixa de ler o banco inteiro (2,5 GB, ~92 mil linhas) a cada vez. Ela guarda a marca de cada sessão (`last_activity_at`, modelo, pasta, modo, backend) e o maior `row_id`, e relê só as linhas novas e as das sessões que mudaram; o resto vem do cache. No histórico real: leitura completa 18,6 s, incremental 0,37 s, com o mesmo resultado (20.411 eventos, comparado evento a evento numa cópia estática). Linha apagada, sessão sem registro, marca antiga ou mais de 24 h desde a última leitura completa voltam à leitura completa.
- Nunca dois painéis do mesmo tipo, também ao trocar o tipo: o seletor "Tipo" lista só os tipos que nenhum outro painel usa, e o app recusa a troca para um tipo já aberto.
- O item "Excluir configuração do painel" passou a "Excluir este painel", com a explicação na dica: remove o painel de vez (título, cores, período); os dados de uso não são apagados; para só esconder, o X.

### Corrigido

- Registro de erros: o alerta da auditoria do banco (total de uma ferramenta que variou de forma suspeita) aparecia como "Falha ao ler ou gravar os dados do próprio TokenGraph" e voltava a cada abertura do app por 24 h, mesmo depois de o total já ter normalizado. Agora tem origem e frase próprias ("Conferência do banco"), entra no registro uma vez só, e deixa de acender o indicador assim que uma gravação posterior daquela ferramenta tem total normal. O alerta continua gravado em `usage_audit_alerts`. Falha de leitura de verdade segue com o texto e a regra de antes.

## [0.204.0] - 2026-10-12

### Adicionado

- Barra lateral, seção Adicionar: botões de Skills por chamada e Skills por ferramenta (12 botões, 6 linhas). Skills por modelo continua só no menu do app.

### Alterado

- Rótulo curto do botão Skills por ferramenta: "Skills ferram." (com ponto, como os demais abreviados).
- Claude: os arquivos de transcrição passam a ser lidos em paralelo, um por tarefa, e unidos na ordem original. A recarga do Claude caiu de 2,6 s para 1,7 s no histórico real (5.734 eventos, mesmo total antes e depois); o restante é o maior arquivo (54 MB), lido por uma thread só.

## [0.203.0] - 2026-10-11

### Alterado

- Banco: o original da fonte (`sourceUsageJSON`) igual ao JSON bruto (`rawUsageJSON`) em todo registro lido de uma fonte deixa de ser gravado duas vezes. Ao abrir, o app remove a cópia igual das linhas antigas (uma vez, marcada em `usage_migrations`); as colunas derivadas leem o bruto quando o original não está lá e as duas informações voltam ao ler. No banco real: 282.780 linhas deduplicadas, as 24.707 em que o original difere (Claude e Devin) mantidas. Comparação linha a linha com o backup anterior: zero diferenças em original, bruto, resto do metadata, totais e colunas derivadas. Com um `VACUUM` depois, o arquivo foi de 1,39 GB para 892 MB.
- Regravar um evento cujo original agora é igual ao bruto substitui o original antigo diferente, como a gravação anterior fazia; a fusão de dois brutos diferentes continua guardando o original do evento novo sem o JSON mesclado.

## [0.202.0] - 2026-10-11

### Corrigido

- Codex: o descarte da cópia do histórico do pai continua decidido pela janela de 1 s da criação da sessão filha. Usar o arquivo do pai como prova foi testado no banco real e descartado: o pai compacta o próprio histórico e perde os acumulados que a filha copiou, e o total do Codex subiu de 25,08 B para 46,03 B. A auditoria apontou o salto na hora, a regra foi revertida e uma releitura devolveu o total exato de antes (184.392 eventos, 25.082.304.769 tokens), sem apagar linhas.
- Devin: linha cujo evento não tem identidade da fonte é refeita da fonte a cada recarga, sem perder o evento e sem recarregar as outras linhas (antes forçava a recarga completa).
- Backup: o app mantém as últimas 8 cópias semanais e as últimas 4 cópias `-antes-perda`, todas comprimidas, e remove só as mais antigas que ele mesmo criou; o disco fica limitado.

## [0.201.0] - 2026-10-11

### Corrigido

- Codex: as identidades das cópias do histórico do pai passam a ficar no próprio banco (`usage_replayed_ids`), na mesma transação da gravação. Uma gravação que não foi a mais recente, ou o app fechado antes de aposentar as linhas, não deixa mais cópias contando: a próxima gravação as aposenta sem precisar reler o Codex. A janela de 1 s e o `forked_from_id` nulo têm teste.
- Backup: as cópias semanais e as `-antes-perda` são guardadas comprimidas (`.sqlite3.lzfse`, LZFSE do sistema), então custam uma fração do banco em vez do tamanho inteiro, e o nome de uma cópia `-antes-perda` não colide mais no mesmo segundo. Para restaurar: `compression_tool -decode -a lzfse -i <copia>.lzfse -o usage.sqlite3`.

## [0.200.0] - 2026-10-11

### Corrigido

- Codex: os identificadores das cópias do histórico do pai que ainda não foram aposentadas no banco ficam pendentes entre recargas, e uma gravação que o banco não tomou como a mais recente (relógio que voltou, outra instância) não os descarta. Uma linha marcada como cópia que o leitor volta a trazer como consumo real volta a contar. `"forked_from_id": null` não torna a sessão filha.
- Devin: linha cujo evento não tem identidade da fonte não é mais reaproveitada pelo id (a recarga refaz tudo nesse caso); o cache anterior é descartado uma vez.
- Auditoria: qualquer queda de tokens ou de eventos é anotada, sem limiar; uma consulta interrompida no meio não vira baseline parcial, e uma falha nela não impede a gravação do histórico.
- Backup: o backup anterior também é guardado quando o total ativo de uma ferramenta cai sem que a contagem de linhas mude (linha marcada como substituída, tokens menores). A cópia semanal só é feita de um backup legível e só é publicada pronta.
- Gravação: um trecho reaproveitado cujo evento repete a identidade de um evento reprocessado volta ao caminho completo.
- Recarga: falha ao ler o histórico de reconciliação interrompe a passada na hora, e o histórico sai da memória antes da gravação. A abertura rápida registra o motivo quando falha e não reatribui eventos idênticos.

## [0.199.0] - 2026-10-11

### Adicionado

- Auditoria do banco: a cada gravação, o total ativo por ferramenta (eventos e tokens) é guardado quando muda e comparado com o anterior. Queda de mais de 0,5% ou de qualquer evento, e salto de mais de 25% em uma gravação, aparecem nos erros do app por 24 h, em linguagem de gente, para pegar perda ou contagem em dobro (como a cópia do histórico do pai nas sessões do Codex) assim que acontecem.
- Backup: uma cópia semanal do backup que está para ser substituído (`usage-backup-semana-AAAA-Www.sqlite3`, cópia inteira nesta versão; comprimida a partir da 0.201), para que um erro que passe na validação diária não contamine a única cópia. O app nunca apaga essas cópias.

## [0.198.0] - 2026-10-11

### Corrigido

- Gravação: o reposicionamento de linhas reaproveitadas usa uma tabela temporária em vez de um UPDATE com uma cláusula por faixa, que falharia a cada recarga com mais de mil faixas deslocadas. A conferência das linhas reaproveitadas passa a comparar também data e modelo, e um trecho cujo evento substitui um identificador que chega por evento reprocessado volta ao caminho completo.

## [0.197.0] - 2026-10-11

### Corrigido

- Memória: os eventos das telas guardam só o modelo efetivo e a precisão do horário dentro do próprio evento (antes cada um carregava uma caixa de metadata de ~430 B), e textos repetidos (modelo, caminho da fonte, sessão) passam a compartilhar uma cópia só. Telas 187 MB -> 91 MB, snapshot 329 MB -> 282 MB; o app aberto ocupa 685 MB (antes 860 MB; no início do dia 3,5 GB).

## [0.196.0] - 2026-10-11

### Corrigido

- Abertura: as telas aparecem com o histórico em cerca de 2 s, antes de o banco terminar de carregar para a recarga. A carga do banco caiu de 10 s para 4,6 s: o SQLite tira a evidência bruta (70% do metadata) antes de entregá-la, e a conferência dela roda no próprio SQLite.
- Recarga: a leitura do histórico para reconciliar (2 s) só roda quando uma ferramenta que reconcilia com ele é recarregada. O MiniMax deixou de ser relido a cada recarga: só `v2/sessions` é fonte (credenciais, catálogo e memória da pasta são regravados pelo app o tempo todo).
- Gravação: eventos que substituem outras linhas (26 mil do Codex, 20 mil do Devin) são reaproveitados quando o banco já mostra a substituição feita; consultas de cobertura legada só rodam em ferramentas que têm linhas sem identidade; a anotação de modelos DeepSeek usa índice em vez de varrer a tabela.
- Claude: a leitura descarta antes de montar texto as linhas sem `usage` (5 em cada 6), e a captura de metadata guarda o veredito por nome de campo. A soma continua igual à das transcrições (4.686 chamadas, 1.680.128.267 tokens).
- Resultado medido no app: recarga de 12,2 s para 5,4 s (gravação 6,4 s para 2,8 s); no banco real o caminho incremental grava em 2,1 s contra 11,7 s do completo, com tabelas idênticas.

## [0.195.0] - 2026-10-11

### Corrigido

- Gravação no banco: um evento novo no meio da lista (por exemplo, uma chamada nova do Claude) deslocava a posição de todas as linhas das ferramentas seguintes, e o banco reescrevia dezenas de milhares de linhas, com o metadata inteiro, a cada recarga. A posição de cada linha agora é a da ferramenta mais a posição dentro dela, então só a ferramenta que mudou no meio reposiciona as próprias linhas. A gravação de uma recarga normal passou de 28 s para 7 s e a recarga completa de 33 s para 12 s; os totais por ferramenta ficaram idênticos.

### Alterado

- O registro do sistema passa a mostrar o tempo de cada fase da recarga (histórico para reconciliar, cada ferramenta, gravação por etapa).

## [0.194.0] - 2026-10-11

### Corrigido

- Codex: depois de uma compactação da conversa, cada chamada passava a ser contada duas vezes (o registro de resposta e o `token_count` da mesma chamada não casavam mais, porque os dois acumulados deixam de coincidir). Isso inflava 1,55 B de tokens em 12 mil chamadas. Agora o uso da chamada é o que liga os dois registros, e as linhas duplicadas já gravadas saem da contagem sem ser apagadas. O total do Codex passou de 26,63 B para 25,08 B; por arquivo, a soma dos eventos agora bate com a soma do uso reportado por chamada.

## [0.193.0] - 2026-10-11

### Corrigido

- Codex: o consumo estava inflado em 71 B de tokens. Sessões filhas (subagentes e bifurcações) gravam no início uma cópia do histórico do pai, todas no mesmo instante, e cada uma era contada como consumo novo com o acumulado inteiro do pai (um único evento chegava a 1,36 B). A cópia agora é descartada, e as 53.494 linhas já gravadas dela saem da contagem. Nenhuma linha foi apagada; elas ficam no banco marcadas como `codex-replay`. O total do Codex passou de 105,7 B para 26,6 B, igual ao que as sessões realmente consumiram.
- Devin: a recarga reaproveita o que não mudou (de 21,8 s para 1,9 s no banco real).

## [0.192.0] - 2026-10-10

### Corrigido

- Barras verticais por modelo e por ferramenta: com 11 ou 12 colunas, a última ficava sem nome porque o gráfico descartava o rótulo que colidia com o vizinho. Agora todo nome aparece, quebrado em até duas linhas dentro da largura da própria coluna.

## [0.191.0] - 2026-10-09

### Corrigido

- As telas não releem mais o histórico inteiro a cada recarga. O banco marca cada linha inserida ou alterada, e as telas leem só o que mudou. A leitura completa, feita uma vez na abertura, caiu de 10,5 s para 0,9 s.

## [0.190.0] - 2026-10-09

### Corrigido

- Cada recarga regravava as 304 mil linhas do histórico, mesmo sem mudança. Agora os eventos que a recarga copiou intactos do banco não são reprocessados, só conferidos e reposicionados. No banco real, a gravação caiu de 26 s para 5,5 s, e o resultado é idêntico linha a linha ao da gravação completa.

## [0.189.0] - 2026-10-09

### Corrigido

- A gravação no banco voltou a funcionar. Na 0.188.0, toda gravação falhava com "Evento de uso inválido no histórico", e o que era lido das fontes não era salvo. Nenhum dado gravado antes foi perdido, e os eventos que ficaram represados entraram na primeira gravação.
- A memória cai mais um pouco: as telas guardam de cada evento só os campos que exibem.

## [0.188.0] - 2026-10-09

### Corrigido

- Memória: o app caiu de 2,8 GB (pico de 4,1 GB) para cerca de 1 GB (pico de 1,2 GB) com 304 mil eventos. O JSON bruto de cada evento, que nenhuma tela usa, não fica mais carregado na memória. Ele continua guardado no banco, e regravar o histórico não o apaga.

## [0.187.0] - 2026-10-09

### Corrigido

- O backup do histórico não é mais substituído por um que tenha menos linhas de alguma ferramenta. O backup anterior fica guardado ao lado, com data e o sufixo `-antes-perda`, e o caso aparece no registro de erros. Antes, um banco recriado enquanto a leitura de uma ferramenta falhava levava junto o único backup que ainda tinha os dados dela.

## [0.186.0] - 2026-10-09

### Corrigido

- Claude Code volta a aparecer: uma resposta com blocos divergentes (comum ao retomar sessão) fazia toda a leitura do Claude falhar e os modelos da Anthropic sumirem. Agora essa resposta conta uma vez e o resto é lido.
- Barra lateral ganha "Marcar todos" e "Desmarcar todos" nas listas de ferramentas e de modelos, cada um desfeito com um passo.
- "Visível N" nos painéis de modelo desenha exatamente os N modelos de maior consumo. O corte de 1% escondia modelos e o painel mostrava menos do que o pedido.

## [0.185.0] - 2026-10-08

### Corrigido

- Leitura do histórico do próprio TokenGraph segue a mesma regra das ferramentas: prazo proporcional ao tamanho do arquivo e uma segunda tentativa com prazo maior antes de acender o registro de erros. Antes eram 30 segundos fixos, e a primeira recarga após abrir o app podia falhar.
- O PNG exportado escolhe o mesmo intervalo da tela para cada tipo de gráfico e segue o padrão "Cortar início vazio" do Settings. Antes o export usava outra conta e podia desenhar barras agrupadas bem mais finas.
- "Outros" no empilhamento por modelo e modelos vistos só em skills têm cor fixa. Antes a cor de "Outros" mudava conforme quais modelos estavam na legenda.
- "Modelos visíveis" e a ordenação de ferramentas em Settings entram no desfazer como os mesmos botões da barra lateral e do painel.
- Cartões de hover de ferramentas e de modelos (linha, barras e empilhados) seguem o mesmo formato: maior consumo primeiro, % do instante e TOTAL quando há mais de uma série.
- O cartão do mapa de calor mostra os números atuais da célula depois de uma recarga, sem precisar mover o ponteiro.
- Erro de ferramenta no registro mostra o motivo real mesmo quando a leitura do histórico também falha, em vez de "Falha sem detalhe".

## [0.184.0] - 2026-10-08

### Corrigido

- Na abertura, enquanto os dados ainda carregam, painéis e barra lateral mostram "Carregando…" em vez de "Nenhuma ferramenta com tokens", que fazia parecer que o período estava vazio.
- "N no gráfico" do painel vertical por ferramenta conta só as colunas desenhadas: ferramenta ligada sem consumo no período não entra. No menu Soltar, ferramenta fixada sem consumo aparece como "sem dados", não como "já aparece".
- Desfazer e refazer voltam períodos móveis (7 dias, 30 dias, período próprio do painel) ancorados em agora, e não na janela antiga de quando a ação foi feita.
- Escolher de novo o preset que já está ativo não cria mais um passo vazio no desfazer.
- Desfazer agora volta também os ajustes "Visível" (ferramentas, modelos, skills), o limite de modelos e a ordenação da barra lateral. "Abrir gráficos principais" volta inteiro com um único desfazer. Nenhuma ação sem mudança real cria passo de desfazer.

## [0.183.0] - 2026-10-08

### Corrigido

- O registro de erros não acende mais por registros antigos guardados fora dos totais (legado sem identidade, Cursor fora do export atual). Nada falhou: os dados continuam no banco. Falhas reais de importação continuam aparecendo.

## [0.182.0] - 2026-10-08

### Corrigido

- Período personalizado (barra lateral e período próprio do painel) nunca é invertido: mover "De" para depois de "Até" leva o "Até" junto, e vice-versa. Antes a faixa era invertida em silêncio e um "De" no futuro mostrava dados do passado. As datas continuam gravadas como instante absoluto e exibidas no fuso do Mac.

## [0.181.0] - 2026-10-08

### Corrigido

- Preferências não voltam mais ao padrão de fábrica quando o settings.json traz um intervalo de painel, tipo de gráfico de exportação ou ferramenta que não existe mais: só aquele campo cai no padrão (origem de ferramenta desconhecida sai da lista).
- Legenda "Período" na barra lateral, nos painéis e nos PNGs volta a mostrar data e hora até os minutos, sem segundos e microssegundos.

## [0.180.0] - 2026-10-07

### Corrigido

- Menu de fixar: os fixados aparecem separados entre os que só estão no gráfico por estarem fixados, os que já apareceriam sem fixar e os sem dados no período. Novo "Soltar todos". Clicar num modelo solta ou fixa só ele.
- "Visível: N" mostra quantos itens o gráfico desenha quando o corte de 1% ou os fixados mudam o número.
- Trocar o tipo do painel solta os fixados que o novo tipo não usa; "Esconder zerados" some dos painéis de modelo.
- Registro grande demais de uma fonte não derruba mais a leitura da ferramenta.
- Histórico recriado do zero não conta mais duas vezes as cópias antigas do Devin; reimportar o mesmo cache antigo não reativa registros sem prova.

### Adicionado

- Campos técnicos de OMP, OpenCodex, Grok, Qwen, Copilot e Hermes (tempo até o primeiro token, erros, tentativas, agente, sessão) no histórico.

- O histórico guarda o contexto de cada chamada: pasta do projeto, branch, commit e repositório git, versão e origem do cliente, tier de serviço, região de inferência, motivo de parada e erro da API, com colunas de nome fixo (`project_path`, `git_branch`, `git_commit`, `git_repository`, `client_version`, `client_entrypoint`, `service_tier`, `inference_geo`, `finish_reason`, `api_error_status`, `is_sidechain`). A primeira abertura relê todas as fontes uma vez para preencher.

## [0.179.0] - 2026-10-07

### Adicionado

- Registro de erros: o título TokenGraph na barra fica entre duas bolas; a da esquerda fica vermelha quando alguma leitura falhou. O clique mostra os erros atuais e o histórico (até 300), em linguagem simples, com o detalhe técnico recolhido. Só erros, nenhum aviso.
- Skills também ficam guardadas no histórico SQLite e entram no backup dele.

### Corrigido

- Fonte que estoura o tempo de leitura ganha uma segunda tentativa com prazo maior antes de contar como falha. Os prazos crescem com o tamanho de cada banco.

## [0.178.0] - 2026-10-07

### Alterado

- DeepSeek: o alias `deepseek-flash` (e `deepseek-v4-flash` na API oficial) vira V4.0 Flash antes de 10/09/2026 e V4.1 Flash a partir dessa data. Somem as series "versao nao comprovada" e "transicao". O nome original continua gravado no historico.

### Corrigido

- Codex: a primeira abertura relê as sessoes uma vez e grava no historico os detalhes que faltavam nas linhas antigas (raciocinio, sessao, turno, uso original). Totais nao mudam. Fazer isso antes de apagar `~/.codex/sessions`.
- Devin: banco grande (2,4 GB) estourava o prazo de leitura de 30 s na recarga e parava de atualizar; o prazo agora acompanha o tamanho do banco.
- Exportar PNG de um painel mostra o erro quando o arquivo nao pode ser gravado, em vez de nao fazer nada.

## [0.177.0] - 2026-10-06

Resume as rodadas 0.161 a 0.177.

### Adicionado

- Botao X e Esc fecham a janela Sobre.
- DeepSeek separa V4.0 Flash, V4.1 Flash e V4.0 Pro por nome, rota e data.
- Historico SQLite guarda modelo solicitado, configurado e retornado como campos distintos, e os parametros das requisicoes DSH.

### Alterado

- OpenCodex so entra nos totais quando selecionado explicitamente, para nao somar o mesmo consumo do cliente e do gateway.
- Mudar o periodo global preserva a selecao explicita de ferramentas dos paineis.

### Corrigido

- Devin usa o horario proprio de cada resposta, nao o de materializacao do node.
- Sessoes distintas com mesmo horario e consumo nao viram um registro so ao gravar o historico.
- Barras em escala log, colisao de rotulos nos eixos verticais e legenda do PNG.
- Corte de modelos calculado sobre o total do periodo.

### Removido

- Avisos de precisao temporal nos paineis, PNGs e Indicadores.

## [0.160.0] - 2026-10-05

### Adicionado

- Historico SQLite transacional com migracao do cache existente, retencao de fontes removidas e backup portatil. O indice de importacao permanece separado do historico.
- Metadados de uso preservam raciocinio, cache lido/criado, modelos solicitado e reportado, identidade, origem, duracao, custo e campos futuros quando informados pela fonte.

### Corrigido

- Preferencias ilegiveis ou invalidas nao sao substituidas por defaults. Gravacao imediata, copia anterior e controle de conflito entre instancias protegem as alteracoes.
- Pedidos durante a abertura sao drenados; atualizar Cursor remoto conserva o cache das outras ferramentas. Cancelamento interrompe consultas e importacao sem aplicar lote incompleto.
- Fontes SQLite usam uma conexao de leitura consistente, com prazo e cancelamento. Erros de schema nao repetem o callback nem provocam copia desnecessaria.
- Contadores invalidos geram erros explicitos. OpenCodex preserva IN e OUT inclusivos, sem adicionar cache ou raciocinio novamente.
- Reconciliacao entre agregados, detalhes e espelhos conserva o historico sem duplicar registros comprovadamente equivalentes.

## [0.159.0] - 2026-10-05

### Corrigido

- Agrupamento remove esforco entre parenteses, incluindo `Gemini 3.8 Flash (High)`, usando a mesma lista fechada de sufixos. Flash, Pro e versoes permanecem separados; contadores e registros brutos sao preservados.
- Preferencias antigas de modelos desligados e fixados acompanham o nome base; habilitar remove seus aliases e undo restaura as preferencias anteriores.
- Uso de skills agrupa variantes do mesmo modelo, inclusive nos eventos de caches anteriores, sem reler fontes.

## [0.158.0] - 2026-10-04

### Corrigido

- Copilot importa chamadas de `session-store.db`, incluindo WAL, e reconcilia shutdowns por segmento com o historico legado. IN e OUT seguem os contadores da fonte, sem repetir cache ou raciocinio.
- DeepSeek Harness importa sessoes Zstandard, deduplica mensagens entre espelhos e usa buckets diarios para cobertura sem transcript medido. A descompressao integra o pacote, sem depender do Homebrew.
- Codex importa `token_usage_record`, deduplica respostas e preserva trechos legados sem somar os dois formatos. Raizes adicionais passam pelo leitor dedicado.
- Cache de uso atualizado para versao 12; stamps cobrem as novas fontes e o WAL. Horarios SQLite com espaco preservam hora e UTC.

## [0.157.0] - 2026-10-04

### Corrigido

- **Agy com MODELO**: o passo do CLI do Antigravity não traz o modelo; o nome vem da nota de configuração que o próprio CLI grava no transcript ("The user changed setting `Model Selection` from None to Gemini 3.8 Flash (High)."). O loader lê a nota e atribui o modelo aos passos SEGUINTES (troca no meio da sessão muda só os passos seguintes, regra por-registro); sessão sem nota fica sem modelo. Medido no app: `gemini 3.8 flash (high)`, 56 eventos, **TOTAL 3,0M / IN 3,0M / OUT 17,6k** = exatamente o dado cru (IN 312.457 + cache 2.671.720, OUT 17.622).
- **Versão do snapshot de cache 10 → 11**: como o carimbo da varredura só olha os ARQUIVOS aceitos, mudança de LOADER não invalidava o cache — o agy aparecia com os eventos antigos, sem modelo. É a regra do repo (subir a versão quando o que o loader produz muda) e foi o que faltou na 0.153/0.154.
- Testes: `modeloVemDaNotaDeConfiguracao` (texto real da nota, inclusive o ponto da versão "3.8" que não pode cortar o nome) e `trocaDeModeloValeDoPassoEmDiante`. 493 testes.

## [0.155.0] - 2026-10-04

### Adicionado

- **Copilot (GitHub) com loader**: o consumo fica em `~/.copilot/data.db`, tabela `sessions` (`total_input_tokens`, `total_output_tokens`, `total_cached_tokens`, `total_reasoning_tokens`, `model`, datas em ISO8601). São totais ACUMULADOS por sessão, sem horário por chamada, então sai um evento por sessão datado no início dela (mesma escolha do Hermes); o cache entra no IN (vem separado do input, como Claude e Pi) e o raciocínio entra no OUT. Antes a pasta `~/.copilot` era varrida só por `json/jsonl` e o banco ficava de fora. No disco de hoje o banco tem 0 sessões (nada a somar ainda): o teste monta um banco com o MESMO esquema e confere o evento.
- Testes: `CopilotLoaderTests` (cache no IN e raciocínio no OUT, sessão sem uso não vira evento, schema desconhecido falha alto). 491 testes.

## [0.154.0] - 2026-10-04

### Alterado

- `AntigravityCLILoader` nao depende mais do banco do CLI: varre `brain/` direto (`contentsOfDirectory`, que NAO pula pasta oculta) e le o transcript canonico de cada conversa. Alem de nao depender do indice estar atualizado, evita a leitura de SQLite em banco WAL do CLI — o indice `conversation_summaries.db` fica so como carimbo da varredura. Verificado no app: **Agy com 56 eventos**, exatamente os passos com token do transcript real.
- `agy` estava em `disabledTools` nas preferencias: **ferramenta desabilitada nao aparece na sidebar nem consome**, mesmo com loader correto. A lista ficou vazia e o Agy entrou.

## [0.153.0] - 2026-10-04

### Corrigido

- **Agy (CLI do Antigravity) nao tinha consumo nenhum**: a raiz apontava para `~/.agy`, que nao existe em instalacao nenhuma. O CLI guarda o consumo por passo em `~/.gemini/antigravity-cli/brain/<conversa>/.system_generated/logs/transcript.jsonl`, e o transcript vive em pasta OCULTA — a varredura pula pasta oculta (`skipsHiddenFiles`), entao nem a varredura generica alcancaria. Solucao: o `conversation_summaries.db` (visivel, no topo da pasta do CLI) entra como unico arquivo da varredura e o `AntigravityCLILoader` le o transcript de cada conversa DIRETO pelo caminho.
- `cache_read_tokens` e `cache_creation_tokens` entraram na lista de cache do `TokenExtractor`: o agy informa cache separado do input (como Claude e Pi) e, sem isso, o uso saia varias vezes menor (no dado real, 2.550 de input contra 44.802 de cache lido no mesmo passo).
- Testes: `AntigravityCLITests` (cache no IN, passo sem cache, linha sem data nao conta, indice aceito e transcript recusado pela varredura, caminho do transcript pelo indice) e fixtures de `SourceSelectionTests`/`PersistenceTests` alinhadas ao layout real. 488 testes.

### Nota

- Ferramenta desabilitada nas preferencias (`disabledTools`) nao aparece na sidebar mesmo com loader correto: agy estava desabilitado, alem da raiz errada.

## [0.152.0] - 2026-10-04

### Alterado

- Gráficos de linha com curva MONOTONE no lugar da reta entre amostras ("deixar mais como uma linha, menos retilíneo e sem tantas pontas"). A curva passa pelos MESMOS pontos reais e o método monotone não cria extremo nenhum: nenhum pico falso acima do maior valor nem abaixo do zero. Vale para linha por ferramenta, linhas por modelo e acumulado (linha e área). Buracos continuam virando 0, sem diagonal falsa.
- Guarda `linhaUsaCurvaMonotone`: reprova por mutação se a reta voltar (483 testes).

## [0.151.0] - 2026-10-04

### Corrigido

- Automático de LINHA deixou de ser "um ponto por DIA": a regra `automatic` escolhe o passo pela DURAÇÃO, e num período de 7 dias isso liga 7 totais diários em reta, o que deixa a linha angulosa e esconde o formato do dia (o texto de ajuda do seletor já prometia "o passo mais fino que cabe na largura"). Agora `SampleInterval.automaticoParaLinha` escolhe o passo MAIS FINO da escada que ainda cabe na largura (>= 12 pt por amostra): semana sai de 6 em 6 h, dois dias de hora em hora, mês de 12 em 12 h. Nunca devolve passo mais grosso que a regra por duração, então período longo não piora. Nenhum valor é inventado: é o mesmo dado real em passo menor, e a legenda "Cada ponto cobre X" acompanha. Medido no app: painéis de 7 dias passaram de "1 dia" para "6 horas" com o seletor em Automático.
- "Linhas por modelo" ignorava a decisão do painel: o gráfico lia `panel.bucketInterval` direto, então o intervalo efetivo (com a escada) nunca chegava nele. Agora recebe `intervaloEfetivo` como os demais, na tela e no PNG.
- PNG de linha usava o passo por duração no lote; agora usa a mesma escada fina da tela.
- O seletor Intervalo é POR PAINEL (cada gráfico tem o seu; mudar um não muda os outros). Conferido no `panelLayout` salvo.
- Testes: `automaticoDeLinhaUsaPassoFinoQueCabeNaLargura` (inclui a propriedade "nunca mais grosso que a duração") e guarda `automaticoDeLinhaUsaAEscadaFinaEmTodosOsGraficos`, reprovada por mutação (482 testes).

## [0.150.0] - 2026-10-04

### Corrigido

- Rótulos do eixo X dos gráficos de LINHA no centro do tick: eles vinham do `AxisValueLabel` do Charts, que ancora o texto pela ESQUERDA no tick (o mesmo defeito já corrigido nas barras), então todo dia saía deslocado meia largura para a direita. O eixo de linha passa a desenhar o texto pelo MESMO caminho da barra (`chartOverlay` + `position(forX:)`), com stride de rótulos pela largura (`Aggregation.labelsInStride`: sem o `AxisValueLabel` o Charts não faz mais a própria contenção de colisão) e limite de borda (o tick de linha fica na própria borda do domínio, ao contrário da barra, que já tem o recuo de meio rótulo). Medido no app rodando: 7 de 7 rótulos com desvio de 0,0 a -1,0 px (0,5 pt) contra a marca do eixo.
- Legenda do "Linhas por modelo" com o MESMO respiro de 16 pt dos outros três gráficos de eixo temporal: era o único que ficou sem o ajuste da 0.146, e a legenda de rodapé encostava na faixa dos dias.
- "Sobre TokenGraph" ganhou X de fechar (e Esc): abre como SHEET e sheet do macOS não traz controle de fechamento, então só fechava pelo menu. Verificado no app: o clique no X fecha.
- Guardas: `labelsInStride` coberto por teste de comportamento; `rotuloDeBarraSomaAOrigemDoPlot`, `eixoDeBarraRotulaOBlocoNaoOCentro` e `graficoDeBarraReservaAFaixaDosRotulos` atualizadas e reprovadas por mutação (480 testes).

## [0.149.0] - 2026-10-04

### Corrigido

- Rodapé "Período:" deixa de dividir a faixa dos rótulos do eixo: o Charts não reserva a faixa dos rótulos que desenhamos (não há `AxisValueLabel`), então o item seguinte do VStack do painel caía DENTRO dela. No painel de barras horárias o rodapé começava na MESMA linha dos dias (medido no print: rótulos em 5,5-14,0 pt abaixo do plot e rodapé com topo a ~10 pt). O `ChartTimeAxis` passa a reservar 8 pt abaixo do plot nos gráficos de BARRA; gráfico de linha não precisa, porque o `AxisValueLabel` reserva a faixa por ele. Medido no app rodando depois da correção: rótulos em 5,5-14,0 pt e rodapé em 22,5-32,0 pt, ou seja 8,5 pt de folga e sem sobreposição.
- Guarda `graficoDeBarraReservaAFaixaDosRotulos`: reprova por mutação se o respiro sair (479 testes).

## [0.148.0] - 2026-10-04

### Corrigido

- Rótulo de barra CENTRADO de verdade: o `chartOverlay` do eixo X usava `ChartProxy.position(forX:)` cru, mas essa posição é relativa à ÁREA DE PLOTAGEM, não à view do gráfico — a mesma convenção que o hover já usava em `value(atX: location.x - frame.minX)`. Faltava somar a origem do plot, então TODO rótulo de dia/hora saía para a esquerda pela largura do eixo Y. Medido no app rodando, mesma geometria de painel: na 0.147 os 6 rótulos estavam em -96,0 a -96,5 px (-30,0% da largura da barra); na 0.148 ficaram entre -1,0 e +0,5 px (no máximo 0,2% da barra). O mesmo modifier serve os gráficos de barra e o Exportar PNG (painel de 1400 pt), então os dois caminhos foram corrigidos juntos.
- Guarda de política `rotuloDeBarraSomaAOrigemDoPlot`: reprova por mutação se o `position(forX:)` cru voltar (478 testes).

### Documentação corrigida

- As entradas 0.144 e 0.145 afirmavam que o rótulo já saía no pixel exato do centro da barra. Não saía: o desvio era geométrico e constante (30% da barra), igual em painel estreito e largo. Também não se confirmou que dois `chartOverlay` se sobrescrevem: no empilhado por ferramenta os rótulos e o cartão de hover aparecem juntos (medido na 0.148).

## [0.144.0] - 2026-10-03

### Corrigido

- Dia no MEIO da barra via o PRÓPRIO framework: os rótulos do eixo X das barras passam a sair de um `chartOverlay` com `ChartProxy.position(forX:)` — o Charts converte a data no pixel exato do centro da barra, na coordenada do próprio gráfico, e o texto é centrado nesse pixel, na faixa abaixo do plot. Sem calha estimada, sem fração, sem overlay dentro do plot. Motivo de tudo: o `AxisValueLabel` do Swift Charts ancora o texto pela ESQUERDA no tick (mesmo com `centered: true`) — nunca centra.

## [0.147.0] - 2026-10-03

### Corrigido

- Rótulo de barra horária em período multi-dia mostra DIA + HORA ("28/09 08:00"): a hora sozinha não diz de que dia se trata. No primeiro dia do período e em período de 1 dia continua só a hora; meia-noite ancora o dia como antes.

## [0.146.0] - 2026-10-03

### Corrigido

- Dias encavalados na legenda de ferramentas: a faixa do eixo X (rótulos dos dias via proxy) e a legenda de rodape ocupavam a MESMA faixa Y — os dias saíam por trás da legenda (só 30/09 e 01/10 apareciam, 27-29/09 ficavam atras de "Zcode Devin..."). A legenda de rodape agora reserva 16 pt para a faixa do eixo acima dela, nos tres graficos de barra.

## [0.145.0] - 2026-10-03

### Corrigido

- RAIZ dos rótulos sumidos/deslocados nos empilhados: DOIS `chartOverlay` no mesmo gráfico se SOBRESCREVEM (o último ganha) — o `TimeHoverOverlay` (hover) vinha depois do `ChartTimeAxis` (rótulos) e apagava os rótulos. O `ChartTimeAxis` passa a ser o ÚLTIMO do encadeamento nos três gráficos de barra. O proxy converte cada dia no pixel exato do centro da respectiva barra (mesmo mecanismo da régua do hover, que sempre acertou), com tick, grade pontilhada por bloco e rótulo pelo dia do bloco.

## [0.143.0] - 2026-10-03

### Revertido

- Rótulos do eixo de barra de volta ao FRAMEWORK (`AxisValueLabel(centered: true)` na faixa do eixo): o overlay custom dentro do plot encavalava os dias no zero, colava na legenda inferior e usava cor que não lia no tema. O eixo nativo posiciona abaixo do plot, na cor do tema, e clampa as pontas; os ticks seguem nos centros das barras com a grade pontilhada por bloco. Removido o `BarLabelRow` e todos os overlays.

## [0.142.0] - 2026-10-03

### Corrigido

- Rótulos do eixo de barra como OVERLAY DO PLOT: a linha passou a morar dentro da área de plotagem (fração × largura REAL medida pelo GeometryReader do próprio overlay, origem zero). Não existe mais calha de eixo para estimar nem deslocamento do painel para ignorar — o alinhamento com o centro de cada barra é por construção. A linha tem o fundo do tema e lê como faixa do eixo; saem de cena o VStack solto, a calha medida e os coordinate spaces.

## [0.141.0] - 2026-10-03

### Corrigido

- Linha de rótulos "enfiada" no canto: o modifier media a calha do eixo Y com um SEGUNDO `chartPlotStyle`, que sobrescrevia o do próprio gráfico — o `plotWidth` deixava de ser medido, a largura caía no fallback 1200 e a linha vagava para fora do lugar. A medição do inset do plot passou para o `chartPlotStyle` que o gráfico JÁ tem (mesma passada que mede largura/altura), e o modifier só consome o valor por parâmetro. Guarda nova proíbe `chartPlotStyle` no modifier.

## [0.140.0] - 2026-10-03

### Corrigido

- Início do plot MEDIDO em runtime para a linha de rótulos: a calha do eixo Y varia com a largura dos rótulos de valor (a constante de 48 px era ~30 px na prática, ~50 em gráficos de bi) e cada pixel de erro tirava o dia do centro da barra. O modifier mede o `minX` real do plot (GeometryReader + coordinate space) e posiciona a linha por ele.

## [0.139.0] - 2026-10-03

### Corrigido

- Rótulos do eixo de barra alinhados ao PLOT: a linha própria começava na borda do painel e o plot começa depois da calha do eixo Y — todo rótulo nascia a calha inteira (≈48 px) à esquerda do centro da barra. A linha agora começa após a calha (o mesmo recuo das legendas alinhadas ao zero).

## [0.138.0] - 2026-10-03

### Corrigido

- Dia NO MEIO da barra, garantido em pixels: os rótulos do eixo X das barras saíram do `AxisValueLabel` do Swift Charts (que ancora/desloca o texto — o dia caía na borda esquerda da barra mesmo com tick no centro) e passaram a uma linha própria (`BarLabelRow`) desenhada por nós: o CENTRO do texto no pixel exato do centro da barra, pela fração do domínio. Sem clamping nas pontas, mesmo domínio/ticks/estride.

## [0.137.0] - 2026-10-03

### Corrigido

- Rótulo da primeira/última barra NO MEIO DELA, de verdade: o Swift Charts desloca para dentro o rótulo centrado que passa da borda do plot — com o recuo de ~8 pt, o "25/09" caía na borda com a barra claramente à direita. O recuo das pontas passou a ter piso de MEIO rÓTULO (19 pt), o rótulo cabe centrado e o Charts não o move.
- Zero do eixo colado na barra: a borda do domínio usava a faixa teórica de 85% do bloco contra 70% desenhado — o excedente era espaço morto antes da primeira barra (o zero deslocado meio período que você viu). A borda agora é a da barra desenhada.

## [0.136.0] - 2026-10-03

### Corrigido

- Rótulo do eixo X das barras centralizado DE VERDADE no tick: `AxisValueLabel(centered: true)` — o texto fica centrado no meio da respectiva barra, não ancorado pela borda.

## [0.135.0] - 2026-10-03

### Alterado

- Eixo X dos gráficos de barra em dois níveis: TODOS os blocos ganham a grade pontilhada sutil (a que ficou boa), e os RÓTULOS vêm 1 a cada N pela largura do plot — sem amontoar hora sobre hora — com tick destacado e tracejado mais firme. O último bloco é sempre rotulado: o limite antigo de 20 ticks deixava o final do eixo sem marcação nenhuma. Rótulo continua no centro da respectiva barra, pelo dia do bloco (ou hora do início, para barras horárias).

## [0.134.0] - 2026-10-03

### Corrigido

- Rótulo do dia no MEIO da respectiva barra: o tick do eixo X dos gráficos de barra passou ao centro geométrico do bloco (onde a barra desenha), e o rótulo continua sendo o do BLOCO — dia para barra diária, hora do início do bloco para barras horárias (o centro de 15:00 do bloco 12:00–18:00 rotula "12:00"). Vale para todos os intervalos; o empilhado por modelo usa o domínio estendido para que o tick do primeiro bloco parcial também apareça.

## [0.133.0] - 2026-10-03

### Corrigido

- Eixo X dos gráficos de BARRA rotula pelo BLOCO, não pelo centro da barra: barra diária tem ticks no início do dia (00:00) e rótulo "25/09" — o "25/09 12:00" era o meio-dia do centro geométrico da barra, que não é marca de tempo nenhuma. Barras por ferramenta, Empilhamento por ferramenta e por modelo passam o intervalo ao eixo; gráficos de LINHA seguem com ticks por escala (o ponto está no instante real, e o 12:00 neles é legítimo).
- Ticks visíveis no eixo X de todos os temporais (AxisTick junto à grade).

## [0.132.0] - 2026-10-03

### Corrigido

- Barras por ferramenta ainda finas: o piso da escada de intervalo era calculado pela barra nua (3,3 pt) e ignorava o vão interno e a ocupação de 75% do grupo — 7 ferramentas em 6 h sobre 7 dias desenhavam barras de ~3,7 pt. O piso agora deriva do layout do grupo (barra mínima de 5 pt + vãos + ocupação): 7 dias com 6 ferramentas engrossa de 1 h/6 h para 12 h e as barras saem gordas; o painel, o gráfico e o export em lote usam a mesma conta.

## [0.131.0] - 2026-10-03

### Alterado

- Barras por ferramenta (agrupadas) com layout de grupo de verdade: vão pequeno (1,5 pt) entre as barras do MESMO grupo e separação clara ENTRE grupos (o grupo ocupa 75% da faixa do calendário, a sobra vira respiro). O desenho passou a ser manual (offset por ferramenta em torno do centro do bloco): o encaixe automático do Swift Charts espremia os grupos na faixa e vizinhos se sobrepunham; agora o grupo lê como grupo.
- Eixo Y dos verticais (por modelo e por ferramenta) com marcas discretas: 6 marcas desejadas, grade tracejada sutil e ticks — antes o automático punha poucas marcas e a escala era ilegível.

## [0.130.0] - 2026-10-03

### Corrigido

- Mapa de calor com "Automatico" voltou à escada por largura: a 0.129 materializava o automático em "1 dia" antes de passar à grade, e a semana padrão virava 7 colunas de dia em vez das 42 de 4 h. O "Automatico" agora chega nil à grade (seletor explícito continua valendo).
- Empilhamento por ferramenta e por modelo passavam a RECEBER o intervalo do painel e continuavam recalculando sozinhos: a legenda "Cada barra cobre X" podia divergir da barra desenhada, e o PNG ainda decidia com largura de fallback. Ambos agora honram o intervalo do painel (fallback local só para chamadas diretas).
- Linha nunca engrossa: no export em lote, o fallback aplicava a escada de barras às linhas. A escada agora é só do modo barra; piso da barra agrupada unificado em 3,3 pt (90% da fatia) contra 4,3 pt dos empilhados (70% da faixa).
- Export do mapa de calor (painel e lote) passa o intervalo escolhido; o lote calcula o intervalo pela largura real do PNG, não pela largura da tela.
- Acumulado e janela Ferramentas pintavam com o hex cru: em colisões de fábrica (devin/qwen, agy/copilot, codewhale/windsurf) a linha/tint saía igual à de outra ferramenta. Ambos usam a tabela canônica (variante de colisão incluída).
- Legenda do heatmap com coluna por dia diz "X dias · coluna por dia" (o "· Nh" vinha das faixas de linha e lia-se como largura de coluna); título do hover com coluna diária mostra a data sem hora; ajuda do seletor Intervalo reescrita para valer linha/barras/acumulado/heatmap.

## [0.129.0] - 2026-10-02

### Alterado

- O seletor Intervalo do painel passa a definir a grade do mapa de calor: uma coisa só define o painel. O intervalo escolhido (1 hora, 6 horas, 12 horas, 1 dia) define a largura da coluna quando cabe na área; quando não caberia (1 hora sobre 30 dias), engrossa na mesma escada (1 → 2 → 4 → 6 → 8 → 12 → 24 h) até caber — igual às barras. A legenda "X dias · Yh" conta o que está desenhado, e o seletor Intervalo agora aparece também no cabeçalho do mapa de calor. "Automatico" mantém o comportamento pela largura.

## [0.128.0] - 2026-10-02

### Corrigido

- O intervalo dos gráficos temporais passou a ser UMA decisão por painel: `PanelCard.intervaloEfetivo` aplica a escada de legibilidade (largura medida do próprio gráfico) e repassa o MESMO intervalo ao desenho e à legenda "Cada barra cobre X". Antes cada gráfico decidia sozinho e o Empilhamento por modelo com intervalo manual "1 hora" sobre 28 dias desenhava barras de 1,6 pt enquanto a legenda dizia outra coisa. Vale para Linha, Barras por ferramenta, Acumulado e os dois Empilhamentos; o seletor do painel continua mostrando a escolha gravada.

## [0.127.0] - 2026-10-02

### Corrigido

- Empilhamento por modelo/ferramenta com intervalo fino em período longo (1 hora sobre 28 dias) virava um espeto de barras de 1,6 pt. A escada de legibilidade vale agora também para os empilhados, inclusive quando o intervalo foi escolhido no seletor: enquanto a barra ficaria abaixo do piso, o intervalo engrossa um passo (1 hora → 6 horas → 12 horas → dia → semana) e a legenda "Cada barra cobre X" diz o intervalo final desenhado. O seletor do painel continua mostrando a escolha gravada.

## [0.126.0] - 2026-10-02

### Corrigido

- Cartão de mouse over do mapa de calor esticava a largura TODA do painel: a overlay propõe a área inteira e o espaçador das linhas aceita, então o cartão ia de ponta a ponta com o valor jogado para a borda direita. Agora o cartão tem a largura do conteúdo (nomes e valores juntos) com a folga de 8 pt do padding.

## [0.125.0] - 2026-10-02

### Alterado

- Barras por ferramenta (agrupadas) com largura EXPLÍCITA: cada ferramenta recebe a fatia do bloco que lhe cabe (90% dela, piso de 3 pt), em vez do encaixe automático do Swift Charts, que espremia os grupos com o espaçamento dele — 30 dias com 6 ferramentas virava um espeto de barras de 2-3 pt. O intervalo só engrossa automaticamente quando a fatia fica abaixo do piso.

## [0.124.0] - 2026-10-02

### Alterado

- Cor por ferramenta FIXA em todas as superfícies: o desempate roda sobre a ordem canônica de todas as ferramentas, não sobre o conjunto visível do painel. O mesmo tool tem a mesma cor no gráfico com 3 ou 30 itens, na sidebar, no swatch do Settings e nos menus. O hex configurado continua vencendo; a variante só entra quando o tom colide com uma cor já atribuída (distância RGB abaixo de 50) — antes, listas grandes empurravam variante em ferramentas tardias com tom único.
- Rosa banido globalmente das cores de ferramenta: com cor fixa, a mesma ferramenta pode ser destaque num período e pouco usada noutro, então o rosa não pode depender da posição de exibição. A regra posicional continua na paleta de modelos.
- Barras agrupadas inteligentes em relação ao período: quando a largura estimada de cada barra fica abaixo de 4 pt (muitas ferramentas em período longo), o intervalo engrossa um passo (hora → 6 h → 12 h → dia → semana) e a legenda "Cada barra cobre X" acompanha.
- Empilhados com respiro: a barra passa de 85% para 70% da faixa do bloco (piso de 3 pt), para os dias deixarem de colar.

## [0.123.0] - 2026-10-02

### Alterado

- O degradê das barras por modelo (cor pura na ponta do valor, versão a 55% de brilho no zero) passou a valer para TODOS os gráficos de barra: Empilhamento por ferramenta, Empilhamento por modelo, Barras por ferramenta (horizontais, escuro no zero à esquerda) e Barras verticais por ferramenta (que usava um gradiente implícito do SwiftUI, bem mais sutil). Linhas e Acumulado continuam linhas, onde não existe "ponta" para o degradê marcar.
- Nas barras horizontais a direção acompanha o valor (escuro no zero, à esquerda; cor pura na ponta, à direita), como nas cápsulas por modelo.

## [0.122.0] - 2026-10-02

### Corrigido

- Swatch "Cor por ferramenta" no Settings: a correção anterior calculava a cor sobre TODAS as ferramentas na ordem do ajuste (uso), enquanto sidebar e gráficos desenham sobre as ferramentas COM DADOS em ordem ALFABÉTICA — a variante por posição saía diferente e o swatch não batia. Agora o swatch repete as MESMAS entradas do toggle da sidebar (ferramentas com consumo no período, ordem alfabética, modo brand); ferramenta sem dado no período mostra o hex base configurado, porque não é desenhada. Os menus de fixar/adicionar ferramenta são só texto e não têm cor para bater.
- Guarda de política impede o swatch de voltar a calcular sobre outra lista (provada por mutação).

## [0.121.0] - 2026-10-02

### Corrigido

- Legenda inferior dos gráficos ilegível em TODOS os temas: o texto usava o estilo hierárquico `.secondary`, e dentro de `chartLegend` o Swift Charts troca a cor herdada — o texto saía azul apagado (medido: `315E9D` sobre o fundo do painel) no app e no PNG. A cor agora é a CONCRETA do tema (`theme.text`: branco nos temas escuros, preto nos claros), com a bolinha na cor da série — o padrão das legendas flutuantes e dos cartões de hover. Diagnóstico por amostragem de pixels da janela viva e das capturas; as quatro legendas (Linha/Barras por ferramenta, Acumulado, Barras por modelo, Empilhamentos) usam a mesma regra, com guarda de política no corpo exato da view, provada por mutação.

## [0.120.0] - 2026-10-02

### Corrigido

- Cartão de mouse over do mapa de calor mais alto que a grade podia estourar o Canvas por cima da legenda "Menos/Mais" e do streak; agora encosta no topo da grade.
- Swatch "Cor por ferramenta" no Settings mostrava o hex base; passou a mostrar a cor desenhada. (Corrigido de verdade na 0.122: a versão 0.118 calculava sobre a lista errada.)

### Documentação

- Handoff registra as versões do snapshot de cache (8 = modelo do Codex por turn_context; 9 = rota por evento; 10 = corrente, leitura por sessão).
- O caminho JSONL de skills está marcado no código como DESLIGADO de propósito (slot de Cursor/omp), para ninguém reativar sem regra validada.

## [0.119.0] - 2026-10-02

### Corrigido

- PNG do mapa de calor: o conteúdo passava da moldura e a grade saía cortada nas duas pontas. O item do lote ainda aplicava 20 pt de margem por conta própria (o `ChartExport` já aplica a margem única), então o painel era desenhado para a largura cheia dentro de uma área menor.
- PNG do mapa de calor: a coluna do cartão de insights voltou a ser RESERVADA no cálculo das colunas, com grade e cartão lado a lado como no app. Sem a reserva a grade ocupava a largura toda e o cartão ficava numa tira de poucos pontos; com os insights abaixo, o cartão ficava longe da grade.

## [0.118.0] - 2026-10-02

### Alterado

- Limpeza e alinhamento (sem mudança de número ou de legibilidade):
  - A bolinha do cartão de mouse over do mapa de calor resolve a cor sobre as ferramentas do PAINEL em ordem alfabética, como as legendas: antes ela usava o subconjunto da célula e a mesma ferramenta podia aparecer com tom diferente do gráfico.
  - O contorno do texto da legenda flutuante usa o esquema em uso quando o tema é o do sistema (antes saía branco também no escuro).
  - Caminho do banco do Cursor e do cache de skills passaram a ter fonte única (`AppPaths.cursorStateDatabase`, `AppPaths.skillCacheFile`), sem mudar o caminho em disco.
  - Teto de itens e de itens do mouse over vêm da fonte única (`VisibleLimits.maximum`, `HeatmapHover.maximumEntries`); recuo da legenda virou uma constante (`ChartLegendMetrics.axisInset`); comentário da paginação de skills corrigido de 15 para 12.
  - Removidos estado e código sem consumidor (`showingSettings`, `isRedrawing`, `emptyCellColor`, rampa de cor única).

## [0.117.0] - 2026-10-02

### Corrigido

- Mapa de calor ignorava o tema quando o painel tinha UMA ferramenta: a rampa vinha da cor daquela ferramenta em opacidades, então o painel de uma só ferramenta saía chapado na cor dela — verde-água do mimo no gruvbox, no dracula e no catppuccin, temas de paleta bem definida. No modo de cor padrão a rampa é sempre a do TEMA, com qualquer número de ferramentas.
- Removida a rampa auxiliar que só produzia a mesma cor em opacidades (não era gradiente e mascarava o problema acima).

## [0.116.0] - 2026-10-02

### Corrigido

- Origem customizada que CONTÉM uma raiz canônica (por exemplo `~/.omp` para a canônica `~/.omp/agent/sessions`) era aceita na validação e descartada no dedupe, então tudo o que estivesse fora da canônica ficava invisível. Agora a origem é lida e a subárvore canônica é pulada (`UsageSources.coveredSubroots` + `ExtraJSONLLoader.loadWithCoverage(..., skipInside:)`), para o mesmo arquivo não ser contado duas vezes. A origem que está DENTRO da canônica continua fora da leitura, como antes.

## [0.115.0] - 2026-10-02

### Corrigido

- "Skills por ferramenta" pintava o nome da FERRAMENTA com a paleta de MODELO, ignorando a coleção de cores por ferramenta: agora usa a mesma cor do toggle da sidebar e das barras por ferramenta.
- Evento de skill sem data válida era datado no instante atual e entrava no período corrente como se fosse de hoje; a linha passa a ser ignorada com registro no log, como fazem os loaders de token.
- Rodapé da sidebar comparava o total com o valor cru do ajuste enquanto a lista desenhava o valor com teto: um ajuste legado acima de 12 escondia o botão "Mais N" e o seletor mostrava um número diferente do desenhado.

### Documentação

- Mapa de calor: a regra escrita passa a ser a vigente (altura FIXA em 24 pt, largura esticada até 2x), no `AGENTS.md`, no handoff e nos comentários. A doc dizia "quadrado fixo" enquanto o código entrega a célula retangular pedida na 0.106.
- Percentual dos painéis de modelo: a doc prometia `modelGrandTotal` (que exclui modelo desligado) como denominador; o denominador real é o TOTAL DO PERÍODO (`totals.total`, o mesmo número do banner, que inclui o desligado). Doc e comentário passam a dizer isso, sem mudar número visível.

## [0.114.0] - 2026-10-02

### Corrigido

- Skill do Codex: o nome passa a sair da ação tipada como leitura, não de varredura do texto do item. Um `ls` listando várias skills contava a primeira do texto (medido: `i-have-adhd` a mais, `coderabbit-review` a menos) e uma leitura real era perdida quando o primeiro caminho citado era inválido.
- Hermes contava a mesma chamada duas vezes (o banco guarda cópias com `active=0`): 27 linhas para 25 chamadas.
- Modelo sem nome não vira mais barra sem rótulo em Skills por modelo.
- Horário de verão que vira à meia-noite (Santiago, Havana, Cairo, Beirute, Açores): a grade diária do mapa de calor zerava todos os dias a partir da virada (medido: 980 de 1830 tokens desenhados), o piso semanal dividia uma semana em duas, o bloco seguinte ficava em 01:00 e a sequência de dias era quebrada. O dia de 6 h e 12 h também usava horas decorridas em vez de hora de relógio.
- Mapa de calor no modo de cor padrão (`brand`): a rampa crua do tema fazia o primeiro degrau ser igual à cor do painel em 10 temas escuros, então "pouco uso" ficava idêntico a "nenhum uso". Toda rampa passa pelo afastamento do painel.
- Export do painel: o corpo tinha moldura própria (1200 contra 1352), fundo do tema incondicional (o modo transparente saía com bloco opaco) e esquema fixado na preferência da view, que o renderizador ignora. A janela Exportar gráficos também não fixava o esquema. A rampa do mapa de calor no export passa a ser ancorada no fundo que o PNG realmente pinta.
- Contador de skills ganhou teto também na leitura do arquivo.

### Notas

- `docs/REVISAO_PROGRAMACAO_2026-10-02.md` lista o que foi corrigido e o que fica aberto.

## [0.113.0] - 2026-10-02

### Corrigido

- Nome de skill só é aceito se for identificador de verdade: alfanuméricos (inclusive acentuados) e `.`, `_`, `:`, `-`. A lista negra anterior (apenas globs `*`, `?`, `[`) deixava passar placeholder de documentação e caminho citado, e o painel de skills mostrava uma skill chamada `<nome>` (o texto de ajuda `.../skills/<nome>/SKILL.md`), em segundo lugar na lista. O cache de skills sobe para a regra 6 e é descartado na primeira abertura, para a contagem ruim sair da tela sem depender de nova gravação das fontes.
- A extração por ação de LEITURA do Codex já excluía o placeholder no formato atual; o ganho real veio da lista branca e do descarte do cache (regra 6). O caminho JSONL de skills está desligado (`jsonlSources()` devolve vazio), então não era ele que alimentava o painel.

## [0.112.0] - 2026-10-02

### Adicionado

- Duas opções de exportar o painel em PNG: com o tema (padrão) e sem o tema (fundo transparente, com alfa), no menu do painel e no seletor da janela Exportar gráficos.

### Corrigido

- PNG exportado ilegível nos temas escuros: o renderizador não herda o esquema da janela, então título, eixos, rótulos e legendas saíam com as cores do tema claro sobre o fundo escuro. O esquema agora é fixado no ambiente do desenho, resolvido a partir do tema (e o tema do sistema segue o esquema em uso).
- PNG exportado com as bordas cortadas: o desenho dos painéis usava 1160 pontos dentro de uma moldura de 1200 com margem, então o conteúdo passava da moldura e os rótulos da esquerda saíam pela metade. A largura virou uma só (`ExportCanvas.width`).
- Mapa de calor exportado com o cartão de insights espremido numa tira de poucos pontos (palavras quebrando letra a letra): no export os insights passam a ficar abaixo da grade.
- Grade do mapa de calor invisível em alguns temas: a paleta garantia contraste contra o fundo da JANELA, mas a grade é desenhada no fundo do PAINEL (`theme.card`), então o fio do quadrado podia ficar na cor do próprio painel. A paleta passou a ser ancorada no painel e o tema do sistema, que usa cores dinâmicas do macOS e não convertia para sRGB, é resolvido para o tema concreto do esquema.

## [0.111.0] - 2026-10-02

### Alterado

- Seletor de período reordenado com uma regra única: o valor "quebrado" do calendário vem sempre antes da janela móvel equivalente. A ordem é Hoje, Últimas 24 h, Semana atual, Últimos 7 dias, Últimas 2 semanas, Mês atual, Últimos 30 dias, Últimos 3 meses, Últimos 6 meses, Ano atual, Últimos 365 dias e Personalizado.
- "Últimas 2 semanas" substitui "15 dias" (janela móvel de 14 dias). Um `settings.json` gravado com o preset antigo é migrado para o novo na leitura, em vez de cair no padrão.
- Os rótulos "3 meses" e "6 meses" passam a "Últimos 3 meses" e "Últimos 6 meses", para dizer que são janelas móveis.

### Adicionado

- Período "Semana atual": da segunda-feira às 0h locais até agora, reancorando na virada do dia e da semana como os outros períodos correntes.

### Corrigido

- A âncora de segunda-feira virou uma única regra (`Calendar.mondayStart`), usada pelo preset Semana atual, pelo piso do agrupamento semanal e pela grade do mapa de calor. O deslocamento estava calculado em três lugares e podia divergir.

## [0.110.0] - 2026-10-02

### Corrigido

- Mapa de calor: o cartão de mouse over passa a mostrar os modelos e as ferramentas da célula em que o ponteiro está, com os números somando exatamente os tokens daquela célula. Antes o cartão refazia a janela por fora da grade (dia + faixa de hora) e mostrava o consumo da hora ao lado, ou de um dia inteiro numa célula de duas horas, ou nada no período de um dia. O conteúdo agora é calculado na mesma passada da grade e viaja na célula.
- Cartão de mouse over: mede o próprio tamanho e fica dentro da grade (desce abaixo da célula quando cabe, sobe quando a última linha estouraria a área), não captura mais o ponteiro (o hover pulava para a célula coberta pelo cartão) e sai de cena quando a grade muda por período, largura ou ferramentas. A bolinha da ferramenta usa a mesma cor da série naquele conjunto, e o texto sem uso diz bloco, não dia.
- Semanas no agrupamento: os blocos de 1, 2 e 4 semanas usavam um índice de cache preso ao epoch (uma quinta-feira) para reaproveitar o piso, então segunda a quarta caíam no bloco da semana anterior e 21 dias viravam 3 barras. O piso agora é sempre o da grade ancorada na segunda, no gráfico por ferramenta e na série por modelo.
- Skills do Codex: só a ação tipada como leitura do `.../skills/<nome>/SKILL.md` conta como uso. O caminho citado dentro do conteúdo lido (ou no próprio comando) deixava de virar uma skill que nunca foi invocada, como ler o `config.toml` que menciona uma skill.
- Bancos de terceiros: a leitura volta a abrir os bancos em modo somente-leitura primeiro. Abrir em leitura-escrita, como última conexão, fazia o SQLite recuperar o WAL na abertura e, ao fechar, gravar o `-wal` dentro do banco do dono e apagar os arquivos auxiliares, alterando dados de outras ferramentas e invalidando o próprio carimbo de cache. A leitura-escrita com `PRAGMA query_only` continua como reserva para o banco em WAL sem `-shm`.
- Origens customizadas: as raízes extras passam pelo mesmo dedupe do carimbo (igual, dentro ou acima de uma raiz canônica não entra), porque a varredura é recursiva e uma origem aninhada lia os mesmos arquivos duas vezes. Uma pasta declarada pelo usuário também passa a ser lida em ferramentas cujo catálogo não tem `json`/`jsonl`, como as de banco.
- Bancos com versão no nome: vale o maior número, não a maior string. `state_10.sqlite` perdeu para `state_9.sqlite` na ordem alfabética, e o Codex podia ser lido do banco errado.
- Cópia de snapshot do SQLite só para falha de abertura: um erro de SQL (tabela ausente depois de mudança de esquema) disparava a cópia de centenas de megabytes antes de falhar de novo.
- Fila de recarga guarda também o pedido da fonte remota: um pedido de releitura atrás de uma recarga de fundo terminava sem buscar o export do Cursor.
- Falhas que ficavam mudas agora vão para o log: cache de skills ilegível ou não gravado, e migração de pasta que não completou. Falha de carimbo por ferramenta e de fonte de skill passam a usar nível de erro.
- Duas guardas de teste que passavam sem verificar nada foram reescritas: a fila de recarga (agora com ponto de suspensão determinístico em `UsageRefreshIO.beforeRun`) e a reutilização de cache de ferramenta marcada como falha.

### Testes

- 440 testes (eram 421), com fixtures novos para eleição do cache entre as duas cópias, `sizeOnDisk` sem dobrar, dedupe de raízes sobrepostas, raiz-arquivo pela extensão, falha isolada por ferramenta no passe de carimbos, leitura que não altera o banco do dono, piso semanal nos sete dias e idempotente, grade do mapa de calor (segunda a domingo, fora do período com sentinela) e soma do cartão de hover. As guardas de política foram conferidas por mutação: reintroduzir o defeito reprova o teste.

## [0.109.0] - 2026-09-29

### Adicionado

- Controle "Visível: N" também no cabeçalho dos painéis Empilhamento por modelo e Linhas por modelo, ligado no mesmo ajuste de Modelos visíveis (Settings, piso 5, teto 12). Os painéis de barras por modelo continuam ligados no número da lista de modelos da sidebar.

### Corrigido

- Primeira e última barra dos gráficos de barra: a barra é desenhada inteira, com a largura de sempre (85% do intervalo) e centrada no bloco do calendário, e o eixo X recua ou avança até a borda dela quando o bloco começa antes do período ou termina depois. Antes a barra do primeiro bloco aparecia cortada pela metade na borda do período, ou encolhida nas duas pontas, ou (pior) deslocada para dentro empurrando-a sobre a segunda barra, que era desenhada por cima e comia a ponta dela. O bloco volta para a grade do calendário antes de ser posicionado, porque a data do primeiro bloco chega limitada ao início do período.
- Legenda flutuante escolhe o lado livre pelo pico das barras desenhadas, não pela data do bloco. Com barra semanal em período de quatro semanas o último ponto tem data três dias e meio antes do centro da barra, então o último quarto parecia vazio e a legenda subia justamente sobre a barra mais alta; com muitos itens a ponta direita dela passava da borda do painel.
- Painéis de skills com a fonte Codex: o uso de skill é a ação de LEITURA do `.../skills/<nome>/SKILL.md` registrada no índice do próprio Codex (`~/.codex/thread_history_N.sqlite`, `commandActions` com `type = read`). `grep`, listagem e o eco do comando no histórico não contam. Sem varrer os rollouts (7 GB no disco): a leitura é uma consulta indexada. O modelo de cada evento vem da coluna `model` da tabela `threads` do banco de estado do Codex (`state_N.sqlite`), pela mesma `thread_id` (661 de 663 itens têm modelo). Os números não batem com a tela de uso do Codex, que é contada no servidor.
- Cartões de hover dos gráficos: o nome da serie fica no texto do tema (branco ou preto, conforme o tema) e a cor vai na bolinha ao lado, igual as legendas. Nome colorido ficava ilegivel nos tons escuros sobre cartao escuro (dava a impressao de fonte menor) e sumia nos tons claros.
- Uma origem com falha nao derruba mais a recarga inteira: o passe de carimbos ficou tolerante por FERRAMENTA (`UsageCache.scanStamps` devolve `failedTools`) e a recarga preserva os eventos so dessas ferramentas, em vez de manter o snapshot antigo de todas. Pasta ilegivel continua falhando alto (com log) para o dado daquela ferramenta nao sumir em silencio.
- Arestas de sincronismo fechadas: `range` voltou a ser getter puro (escrevia as datas durante a atualizacao da tela e limpava todos os caches no meio dela; a reancoragem agora acontece na recarga e ao voltar para o primeiro plano), pedido de recarga durante outra recarga entra na fila em vez de sumir, cargas de skill concorrentes passam a esperar a mesma Task, migracao de pastas roda uma vez por processo e o encerramento por Cmd+Q grava o que estava no debounce.
- Heatmap de periodo longo: a grade e de dias (7 linhas), mas o bloco vinha de `automatic`, que vira semana acima de 120 dias, e a grade inteira colapsava numa linha. Agora o caminho diario usa bloco de um dia.
- Empilhamento por ferramenta: no modo log o teto do eixo usava o maior ponto isolado enquanto o segmento acumula, entao a barra mais alta saia cortada. Passou a usar o total do dia nas duas escalas.
- settings.json invalido nao vira reset silencioso: o arquivo e copiado para `settings.corrupt-<carimbo>.json` e o erro vai para o log antes de o app seguir com os padroes.
- Bito Wingman nao herda mais os diretorios do OpenCodex na deteccao (`~/.opencodex` fazia a ferramenta aparecer como instalada sem existir).
- Cache de skills deixa de congelar: o carimbo das fontes passou a incluir o `-wal` do banco (mesma regra do cache de tokens), porque a gravacao do dia costuma ficar no arquivo ao lado e o carimbo antigo so olhava o banco principal. O banco de estado do Codex (de onde vem o modelo por thread) tambem entrou no carimbo.
- Leitura dos bancos ficou a prova de banco parado: o SQLite nao abre base em WAL em modo somente-leitura quando o `-shm` nao existe (caso do banco ja checkpointado), e isso derrubava duas fontes de skill em silencio (Codex e mimocode saiam do painel). A abertura agora tenta leitura-escrita com `PRAGMA query_only` e mantem somente-leitura como reserva.
- Modo injetado dos testes nao toca mais nada do usuario: alem do cache de tokens, ele neutraliza a varredura de deteccao e a carga de skills. O guarda de teste passou a conferir tambem o cache de skills, e a suite caiu de 6 s para 2,6 s por parar de ler os bancos reais.
- Título de painel: rascunho local no campo (grava ao sair do foco, não a cada tecla) e guarda que devolve o nome do tipo quando alguém cola um rabinho nele ("Mapa de caloreixe" volta a "Mapa de calor"). O texto gravado pela máquina não sobrescreve mais a digitação em andamento.
- Mapa de calor: cartão de mouse over com os modelos e as ferramentas mais usados da célula (top 3 por padrão, 0 a 8 em Settings, seção Mapa de calor). Em grade horária o cartão mostra a faixa da célula, não o dia inteiro.
- Preferências: decode tolerante campo a campo. Um tema removido, um tipo de gráfico aposentado ou uma ferramenta renomeada dentro do layout não derrubam mais o settings.json inteiro (o campo cai no padrão e o resto é preservado), e o arquivo estruturalmente inválido é copiado para `settings.corrupt-<carimbo>.json` antes de o app seguir.
- Semanas ancoradas em segunda-feira de verdade: o piso de 1, 2 e 4 semanas usava o início de semana do calendário e, para datas de segunda a sábado, caía no grupo da semana ANTERIOR (piso não idempotente). Agora sai do próprio dia e casa com a grade do heatmap.
- Origens customizadas valem para todas as ferramentas: os loaders dedicados não descartavam mais a pasta declarada pelo usuário, e o complemento lê só as raízes extras (sem reler a canônica e dobrar o consumo). Raízes repetidas ou aninhadas em qualquer sentido contam uma vez, e raiz apontando para arquivo é lida pela extensão do catálogo em vez de derrubar a ferramenta.
- Cursor remoto fora da recarga automática: o export vence em 300 s e o piso do timer é 10 min, então toda recarga de fundo puxava cursor.com. Cache vencido não impede mais o caminho leve; o export continua no botão Atualizar dados e no primeiro carregamento.
- Cache e indicadores: a leitura elege a cópia mais nova (suporte ou portátil) em vez da primeira que decodifica, e o indicador de tamanho conta uma cópia, não duas mais os JSON legados.
- Mais: Bito Wingman passa a ler o próprio banco (e não herda diretórios do OpenCodex na detecção); célula fora do período no heatmap tem preenchimento leve, distinto de dia sem uso; "Cortar início vazio" mede pelas ferramentas que desenham algo no período; remoção de código morto (merge morto e cópia da regra de rampa) e de dois testes que davam segurança sobre caminho inexistente.
- Um numero so para itens exibidos: `VisibleLimits` (Core) passou a ser a fonte unica de quantas colunas cada superficie mostra, e sidebar, rodape, cabecalho do painel, grafico e menu de fixar leem o MESMO numero, com teto de 12. Antes o painel e o grafico cortavam em 12 enquanto a sidebar e os menus usavam o valor cru, entao havia coluna listada que nao aparecia no grafico e coluna desenhada que nao era reportada. O menu "Adicionar modelo" passou a medir pelo limite da familia do painel. O seletor das skills acompanha o total desenhado (o botao de exibir mais soma 12 por clique), em vez de reportar 12 com 24 linhas na tela. Os contadores do settings.json passam por clamp na leitura (numero negativo derrubava a sidebar) e os steppers de Settings vao ate 12, o mesmo teto do painel.
- Paineis de skills passam a respeitar o periodo do painel: os eventos vinham de todo o historico e o rodape imprimia o periodo, entao o numero nao batia com a legenda. O corte por periodo entrou na agregacao memoizada do `UsageStore` (`skillStats(range:kind:)`), como as demais series. O texto de lista vazia deixou de citar o banco do zcode.
- Eixo X com um recuo visual de 8 pt na ponta esquerda, para a barra do primeiro bloco não encostar na calha do eixo Y. Vale só para o desenho: nenhum dado muda e nenhuma barra é cortada.
- Teto do eixo com folga para a legenda: enquanto a legenda flutua dentro da área de plotagem, a maior barra ocupa no máximo ~85% da altura, o que deixa a caixa da legenda inteira livre acima dela. Sem legenda flutuante o teto continua `max * 1.1`, em escala linear e log.

## [0.108.0] - 2026-09-28

### Adicionado

- Controle "Visível: N" na linha do cabeçalho dos painéis de barras (por modelo na horizontal, por modelo na vertical e por ferramenta na vertical) e das três skills, sempre a direita do último seletor e a esquerda dos botões. Define quantos itens o painel desenha e usa o MESMO número da lista correspondente na sidebar. O teto é 12 em todos os controles, e o botão de exibir mais das skills continua somando a partir do número escolhido.
- Menu "Adicionar ferramenta" nos painéis por ferramenta, com a mesma mecânica do "Adicionar modelo": lista o que o número de itens exibidos esconde, fixa e solta, e entra no desfazer dos painéis. Ferramenta fixada aparece mesmo fora do corte.

### Removido

- O seletor "Cores" dos painéis por ferramenta. Ele trocava a paleta de TODAS as ferramentas de uma vez, sem desfazer, e ia contra o padrão de cor por ferramenta. O padrão de cores dos painéis continua configurável em Settings.

### Corrigido

- Empilhamento por modelo e por ferramenta: as series agora sao separadas por um fio de 1 pt na cor do fundo do cartao, e a barra ocupa 85% da faixa (largura calculada da area de plotagem real, porque no eixo de data o ratio do Swift Charts colapsa a barra). O BarMark do Swift Charts nao tem contorno, entao a separacao vem de um vao reservado nas fronteiras internas de cada barra, com a espessura convertida pela altura real da area de plotagem (fica igual em qualquer tamanho de painel). A base continua no zero e o topo no total da barra; serie unica nao recebe vao.
- Seletor "Intervalo" no cabecalho de TODOS os graficos temporais (linha, barras, acumulado, linhas por modelo e os dois empilhamentos): Automatico, 1 hora, 6 horas, 12 horas, 1 dia, 1 semana, 2 semanas e 4 semanas. Os blocos sao alinhados ao calendario (hora dentro do dia, dia no inicio do dia, semanas contadas de uma segunda-feira fixa), entao o grupo nao muda conforme a janela mostrada. O padrao e o Automatico, ja calibrado para o grafico ficar legivel (hora so em janelas curtas, semana em periodos longos).
- Legenda flutuante dos graficos temporais quebra em mais de uma linha quando os itens nao cabem, em vez de cortar as ultimas entradas nas duas pontas.
- Cards de hover com tipografia fixa e igual em toda linha (nome, valor e percentual no mesmo tamanho): o nome do modelo nao comprime nem muda o tamanho da fonte do rotulo.
- O painel diz o periodo de cada amostra logo abaixo do cabecalho ("Cada barra cobre 1 dia", "Cada ponto cobre 12 horas"), e o rotulo do hover segue o mesmo intervalo: com amostra de um dia ou mais nao aparece mais hora.
- Barras com intervalo de uma semana ou mais ficavam deslocadas para fora do periodo: a barra era centrada no INICIO do bloco, entao bloco largo vazava meia barra para a esquerda do grafico. Agora a barra e centrada no meio do bloco, com o centro limitado nas pontas para nao passar do fim do periodo. Vale para os empilhamentos e para o painel de barras por ferramenta.
- Empilhamento por modelo e por ferramenta: cada barra passa a ter o intervalo de tempo proprio (hora so em janelas de ate 2 dias; dia no resto). Antes a regra geral dava hora para qualquer periodo de ate 92 dias, entao um mes virava centenas de barras finas de um pixel e o empilhamento deixava de parecer barras.
- Empilhamento por modelo e por ferramenta: a ordem dos segmentos passa a ser a mesma em todas as barras (posição da série na legenda e, dentro dela, ordem de data). Antes a ordem era o uso DE CADA barra, então a mesma cor subia e descia de altura a cada barra e o gráfico parecia dado sobreposto com só uma parte visível. As cores agora formam faixas contínuas de altura, e o card de hover continua listando os modelos por uso do dia.
- Empilhamento por modelo com escala Log: as barras ficam lado a lado, como no empilhamento por ferramenta. Antes cada segmento era desenhado da base até o próprio valor, um cobrindo o outro.

## [0.107.0] - 2026-09-28

### Corrigido

- Leitura dos registros: a troca de modelo recomeca a rota do zero. Antes, uma troca que trazia apenas o modelo mantinha o provedor da troca anterior, e um desvio declarado uma vez contaminava o resto do arquivo.
- Leitura dos registros: cada sessao do mesmo arquivo tem o seu contexto. Um log com sessoes intercaladas nao empresta mais rota nem marca de desvio de uma para a outra.
- Leitura dos registros: o nome do modelo nao e mais promovido pelo id da troca. A regra antiga juntava modelos distintos por qualquer sufixo com hifen (gpt-5 com gpt-5-codex, glm-5.3 com glm-5.3-flash); agora so build numerico e os sufixos :free e :beta contam como o mesmo modelo.
- MiMo: modelo e provedor saem da mesma mensagem escolhida. Em duas consultas separadas a rota podia vir de uma mensagem e o modelo de outra, e o custo da varredura dobrava.
- Chaves genericas de provedor e de substituicao deixaram de ser aceitas: `route` e `isFallback` podem significar outra coisa no registro.

### Adicionado

- Cada evento guarda separadamente o id completo da selecao do modelo (rota, dono e build, como `nvidia/deepseek-ai/deepseek-v4-flash-0731`) em `qualifiedModel`, sem trocar o rotulo exibido.

## [0.106.0] - 2026-09-28

### Alterado

- Mapa de calor: a celula deixa de ser quadrada e passa a ser um retangulo esticado na horizontal, com a altura fixa em qualquer periodo. A largura acompanha o espaco disponivel ate o dobro da altura, entao a grade ocupa a largura do painel em vez de ficar um bloco sobrando espaco a direita. Em painel apertado (periodo longo com muitas colunas) a celula volta a ser quadrada e encolhe como antes.

### Corrigido

- Mapa de calor: a lista de modelos fica colada na grade. A rolagem horizontal da grade ocupava toda a largura sobrando do painel e empurrava o cartao de modelos para a borda, deixando-o longe dos quadrados.

## [0.105.0] - 2026-09-28

### Adicionado

- Cada evento passa a guardar a rota (provedor) do modelo e o sinal de redirecionamento declarado pela ferramenta, quando o registro traz essa informacao. Omp, opencode, MiMo e pi gravam a rota ao lado do consumo e ela estava sendo descartada na leitura; agora o dado e preservado por evento, o que permite distinguir o mesmo id de modelo em provedores diferentes.

### Alterado

- A base de uso e recriada nesta versao (snapshot 9): o dado de rota e redirecionamento existe apenas nos arquivos de origem e nao pode ser deduzido dos eventos antigos.

- Leitura dos arquivos de registros em ordem: a troca de modelo de uma sessao vale para os consumos seguintes, e a mensagem que traz o nome curto do modelo herda a rota e o build da troca quando e o mesmo modelo. Modelos diferentes nunca sao trocados um pelo outro.

## [0.104.0] - 2026-09-28

### Corrigido

- Heatmap sem quadrado gigante: o teto de 40 pt introduzido na 0.102 foi removido do codigo (nao so desligado no desenho). O quadrado e fixo em 24 pt em qualquer periodo e visao, como sempre foi.

## [0.103.0] - 2026-09-28

### Corrigido

- Heatmap: o quadrado volta ao tamanho fixo de 24 pt em qualquer periodo (nao cresce para preencher a largura; era o que deixava a grade esticada e feia na 0.102) e o conjunto grade mais legenda fica centralizado no painel, com a legenda fora da area dos quadrados.

## [0.102.0] - 2026-09-28

### Corrigido

- Heatmap aproveita a area: com poucas colunas o quadrado cresce ate 40 pt (era travado em 24) para nao sobrar vazio ao lado da grade, e a legenda fica logo ao lado da grade em vez de no canto do painel. Celulas menores que 24 pt continuam iguais.

## [0.101.0] - 2026-09-28

### Corrigido

- Heatmap: a legenda nao invade mais a area do grafico. A largura dela entra no calculo das colunas, entao o tamanho do quadrado se ajusta ate o periodo caber ao lado dela — sem sobrepor celula e sem cortar a ultima coluna.

## [0.100.0] - 2026-09-28

### Corrigido

- Fim das skills chamadas "*": o Hermes registra chamadas com argumento curinga e isso virava linha sem nome util no grafico (27 chamadas "*", alem de "**" e "r*"). Nome de skill agora precisa de pelo menos dois caracteres alfanumericos e nao pode ser glob, em todas as fontes; o cache e descartado uma vez para limpar o que ja estava gravado.

## [0.99.0] - 2026-09-28

### Corrigido

- Legenda do heatmap de volta a posicao de sempre: sobre a grade, no canto superior direito, como estava antes desta sequencia de mudancas. Fora de baixo e fora do lado, onde eu tinha colocado.

## [0.98.0] - 2026-09-28

### Corrigido

- Preferencias passam a ser gravadas. O observador de `settings` nao escrevia em disco: o que era mudado na janela de Settings (tema, ordenacao, padroes dos paineis, colecao de cores, tempo de atualizacao automatica, limites de modelos) ficava so na memoria e se perdia ao fechar o app. Agora toda mudanca grava com debounce curto e o app fecha o que estiver pendente ao sair de cena, junto do layout dos paineis.

## [0.97.0] - 2026-09-28

### Corrigido

- Heatmap: a caixa de insights fica sempre ABAIXO da grade, na tela e no export. Ao lado ela espremia a grade e ficava em posicao ruim; sobreposta cobria quadrados.

## [0.95.0] - 2026-09-28

### Corrigido

- Skills: o botao de expandir a lista fica fora da area de rolagem, sempre visivel, como no resto do app. Antes ele era o ultimo item da lista e so aparecia depois de rolar ate o fim, padrao que nao existe em nenhum outro ponto da interface.

## [0.94.0] - 2026-09-28

### Corrigido

- Heatmap: a borda e desenhada em TODOS os quadrados, inclusive os fora do periodo, e e ela que desenha a grade. O preenchimento fica so nos dias com uso, com a escala de cor indicando quanto; dia sem uso aparece com a borda e nada dentro, nunca como buraco.

## [0.93.0] - 2026-09-28

### Corrigido

- Legenda do heatmap de volta ao lugar de sempre, no canto superior direito da grade, e com espaco reservado: a grade nao passa por baixo dela nem fica cortada, sem barra de rolagem visivel.
- Titulo de painel: fragmento curto e todo minusculo volta ao nome do tipo. O heatmap apareceu com "np" e depois com "cil"; siglas curtas como "API" e "IA" seguem validas.

## [0.92.0] - 2026-09-28

### Adicionado

- Cursor e omp seguem FORA: as duas regras de leitura de SKILL.md foram implementadas mas nao passaram na validacao (Cursor casou 0 chamadas, omp casou 453 contra ~104 validadas), entao ficam desligadas ate a regra ser comprovada contra amostra conhecida.
- Bito Wingman entra como ferramenta: o aplicativo guarda uma linha por requisicao em `~/.bitowingman/data/bito-wingman.db` (`llm_request_tracking`), com entrada, saida e cache. Modelo fica vazio quando a origem nao informa, sem rotulo inventado.
- Heatmap: grade com a largura cheia do painel (sem crop), sem barra de rolagem visivel e com os insights na linha de cima, fora da area dos quadrados.
- Rosa volta a ser permitido para itens pouco usados: a regra agora e posicional, nunca nas cinco primeiras posicoes (destaque) e livre depois delas, valendo para modelos e ferramentas.

## [0.91.0] - 2026-09-28

### Corrigido

- Heatmap: dia sem uso fica apenas com a envoltoria do quadrado, sem pintura, como pedido; quem tem uso recebe o degrau da escala, e e a cor que separa pouco uso de nenhum uso. A escala agora sobe em passos regulares de luminosidade sobre o fundo do tema, entao os primeiros degraus ficam visiveis e a leitura do dia com pouco uso nao se confunde com o vazio.
- A caixa de insights (mais usados e uso recente) fica em coluna propria ao lado da grade, com a mesma composicao do export: sobreposta, ela cobria os quadrados do canto superior direito.

## [0.90.0] - 2026-09-28

### Corrigido

- Contraste do heatmap resolvido no tema, nao no desenho: `Palette.heatmapPalette(theme:scheme:)` ancora o tom do dia sem uso e os degraus da escala no FUNDO do proprio tema, clareando em tema escuro e escurecendo em tema claro, com o matiz de cada tema preservado. Antes a correcao era feita na view e so valia para o tema em uso.
- Teste novo percorre todos os temas no esquema em que rodam e falha se algum degrau ou o tom sem uso ficar a menos de 0,045 de luminosidade do fundo. Foi assim que o Everforest apareceu: o primeiro degrau (0x343F44) ficava mais escuro que o fundo (0x2A2A37).

## [0.89.0] - 2026-09-28

### Corrigido

- Modelo real em todas as invocacoes de skill: era o dado que faltava, nao o rotulo. No zcode o modelo vem da mensagem do assistente (`modelId`) mais proxima da chamada; no mimocode e no opencode, do modelo da sessao mais proxima (as mensagens que carregam a chamada nao trazem modelo); no Hermes, da tabela `session_model_usage`. Resultado no dado real: 156 de 156 chamadas com modelo, sem campo vazio e sem marcador. Distribuicao: swe-2 (kimi k3) 47, mimo-pro 30, glm-5.3-flash 26, glm-5.3 18, glm-5.2 15, kimi-k2.7-code 5.

## [0.88.0] - 2026-09-28

### Corrigido

- Nenhuma opcao abre grafico duplicado: o menu Grafico, o menu + da barra e a grade Adicionar passam a levar ao painel do tipo quando ele ja existe, em vez de criar um segundo. "Abrir graficos principais" nunca duplica, aproveita o painel fechado do mesmo tipo e nao deixa copia na lista de reabrir.

## [0.87.0] - 2026-09-28

### Corrigido

- Heatmap: os degraus da escala tambem ganham contraste com o fundo do tema. Em temas de baixo contraste (Everforest) o primeiro degrau era mais escuro que o fundo, entao o dia com pouco uso se desenhava e mesmo assim parecia um buraco na grade. Agora cada degrau e afastado do fundo ate a diferenca minima de luminosidade, preservando o matiz, e a cobertura foi conferida: 372 celulas para 372 dias do periodo, uma por dia, sem excecao.

## [0.86.0] - 2026-09-28

### Corrigido

- Heatmap sem buraco nenhum: o quadrado do dia sem uso passa a ser derivado do fundo do tema com contraste garantido (clareia em tema escuro, escurece em tema claro), como o quadrado vazio de referencia. Antes o tom vazio do tema ficava igual ao fundo e o periodo parecia picotado. O degrade continua sendo o que representa o quanto teve de acao: tons cada vez mais solidos, e o preenchimento das pontas fora do periodo apenas mais leve.

## [0.85.0] - 2026-09-28

### Corrigido

- Skills entram no ciclo normal de atualizacao: abrir o app, Atualizar dados e a recarga de fundo releem as fontes de skill (cada banco com stamp proprio), em vez de o painel depender so da propria carga.
- Sem rotulo inventado quando o modelo da chamada nao e conhecido: o "?" saiu das consultas e das agregacoes.
- Heatmap: dia sem uso ficou visivel de fato. O tom vazio puro se confundia com o fundo do painel; agora usa o tom mais baixo da escala do tema, bem leve, com fio de contorno.
- Toolbar: "Organizar paineis" e "Abrir graficos principais" ficam no mesmo menu de Recolher/Expandir todos, e o submenu Reabrir lista na ordem de organizacao.

### Adicionado

- Fonte Hermes (`state.db`, chamadas `skill_view`). O Codex ficou de fora nesta rodada: o filtro por execucao de comando lendo skills/<nome>/SKILL.md casou 965 itens contra ~24 chamadas validadas, ou seja contava grep e listagem de caminho como invocacao; entra quando a regra estiver validada.

## [0.84.0] - 2026-09-28

### Corrigido

- Skills de outras ferramentas entram no app. O loader lia apenas o banco do zcode e mostrava 46 invocacoes; agora le tambem Devin (CLI e CLI Next, pela tabela tool_call_state), mimocode e opencode, sempre pelo indice proprio de cada ferramenta, com nome, modelo e data por chamada. No conjunto real do usuario: 135 invocacoes, 79 skills distintas, com zcode 47, devin 47, mimocode 31 e opencode 10.

### Alterado

- "Skills por ferramenta" agrupa pela ferramenta que invocou a skill (zcode, devin, mimocode, opencode), nao mais pelo prefixo do nome. O prefixo continua disponivel como bundle no evento. Cache com um stamp por fonte: so o banco alterado e relido, e uma fonte ausente ou com erro nao derruba as outras.

## [0.83.0] - 2026-09-28

### Adicionado

- Menu Grafico: "Organizar paineis" reordena os paineis na ordem de organizacao (heatmap, barras verticais por ferramenta e por modelo, barras por modelo, skills, empilhamento e, por menor importancia, linha no fim; acumulado e barras por ferramenta entram no fim por nao terem sido citados) e "Abrir graficos principais" garante os quatro principais abertos, criando os que faltam. A ordem canonica cobre os 13 tipos implementados e tambem e usada ao abrir todos e no menu Reabrir painel.
- Settings: secao "Ordem dos graficos" com subir e descer por tipo e restaurar padrao. A ordem personalizada e persistida entre sessoes; vazia vale a ordem padrao e a lista em vigor nunca deixa um tipo de fora.

### Alterado

- Skills: paginacao de 15 por pagina (era 25), nas tres variantes.

## [0.82.0] - 2026-09-28

### Corrigido

- Painel de skills mede o proprio conteudo: com poucos itens o painel encolhe em vez de manter a altura minima de 320 pt e sobrar area vazia embaixo. A lista usa o passo real das linhas (31 pt), com teto de 420 pt; acima disso ela rola, como no caso das muitas skills.

## [0.81.0] - 2026-09-28

### Corrigido

- Heatmap: dia sem uso deixa de abrir buraco na grade. O quadrado continua existindo, com o tom vazio do tema e um fio de contorno neutro; antes ele saia praticamente da cor do fundo e o periodo parecia cortado em blocos. As celulas de preenchimento das pontas (fora do periodo) seguem discretas.

## [0.80.0] - 2026-09-28

### Corrigido

- Guarda de titulo passa a rodar em toda mutacao de layout, alem da carga: titulo automatico que ficou apontando para outro grafico (painel cujo tipo mudou antes da correcao) e reescrito para o nome do proprio tipo antes de gravar. O caso do print (paineis "Skills por ferramenta" com cabecalho "Skills por chamada") foi reproduzido no layout real, reinjetado e verificado: o app abre e grava o titulo correto.

## [0.79.0] - 2026-09-28

### Corrigido

- Codex: as primeiras respostas de cada sessao ficavam sem modelo. O registro que carrega o modelo (turn_context) vem depois dos primeiros token_count e a sessao herdava nome so a partir dele. Agora o modelo da sessao preenche tambem os eventos anteriores: 36,5 bilhoes de tokens do cache real estavam fora dos paineis de modelo. O cache e relido uma vez (versao 8 do snapshot).
- Exportacao de skills: o PNG saia vazio. O ImageRenderer nao espera a carga assincrona da view nem renderiza ScrollView, e o grafico de skills usava os dois. Os eventos de skill passam a viver no store, carregados uma vez por sessao e compartilhados por painel e pelos dois caminhos de exportacao; a variante de export sai sem rolagem e com a lista inteira, com altura pelo conteudo.

- Titulo automatico de outro grafico no layout persistido volta ao nome do tipo do painel (dois paineis de skills ficaram com "Skills por chamada" apos a troca de tipo), e titulo com uma ou duas letras volta ao padrao (o heatmap estava com "np").

### Adicionado

- Menu Grafico com as tres variantes de skills (por chamada, por ferramenta e por modelo).

## [0.78.0] - 2026-09-28

### Corrigido

- Rosa sai da paleta inteira, nao so das cinco primeiras posicoes: a faixa de matiz 278 a 358 graus (magenta, rosa, rose) nao e gerada pela tabela de modelos nem pelas variantes de matiz das ferramentas. O valor rosa guardado nas colecoes de cores e migrado uma unica vez, para a paleta das preferencias bater com a cor desenhada.
- Chip do valor nas barras verticais nunca mais sai claro com texto branco: cores de luminosidade alta (bege, azul claro) escurecem ate dar contraste.
- Trocar o tipo do painel renomeia o titulo automatico junto: quem sai de "Skills por chamada" para "Skills por ferramenta" nao fica com o cabecalho do grafico antigo. Titulo escrito pelo usuario continua preservado.

## [0.77.0] - 2026-09-28

### Adicionado

- Grafico de skills reescrito: tres variantes (Skills por chamada, Skills por ferramenta, Skills por modelo) no menu Grafico, com cores individuais por item (paleta deterministica com degradue).
- Cache persistente de skills: a primeira varredura dos rollouts e integral; as subsequentes leem apenas arquivos novos ou alterados.

### Corrigido

- Menu Grafico nao duplica painel de skills ja aberto; rola ate o existente.

## [0.76.0] - 2026-09-27

### Adicionado

- Importação de uso do OpenCodex (~/.opencodex/usage.jsonl): um evento por request reportado pelo provedor, com cache de entrada somando ao IN e raciocínio ao OUT. Na máquina de teste: 398 eventos, 39M tokens (glm-5.3 e grok-4.6 via z.ai).
- Gráfico de uso por skill (SkillUsageChart) com loader proprio de skills.
- Atualização automática em segundo plano (Configurações): intervalo de 10 min a 24 h (exibindo horas acima de 60 min), piso mínimo adaptativo pela duração medida da varredura, recarga leve por stamps em baixa prioridade sem consulta remota.

### Corrigido

- Exportação em lote: duas linhas do mesmo tipo de gráfico no mesmo segundo não se sobrescrevem mais (sufixo sequencial automático).
- Trocar de preset não destrói mais o período personalizado salvo (as datas só gravam quando o preset é "Personalizado").
- Desfazer captura a mudança em massa de ferramentas nos painéis (setToolsOnAllPanels agora registra undo).
- Eventos do MiMoCode chegam em ordem cronológica determinística (ORDER BY no SQL).
- Detecção de ferramentas com guarda de reentrada (dois disparos não correm) e que semeia os painéis ao detectar ferramenta nova fora do refresh.
- Force unwrap do status antigo em refresh substituído por optional binding.

### Alterado

- Menu de grupo no exportador: grupo1/grupo2/grupo3 listados sem o cabeçalho "Sugestões"; rótulo do menu sem corte.
- Ordem das seções da barra lateral: Modelos primeiro, Ferramentas neste Mac abaixo.

## [0.75.0] - 2026-09-27

### Alterado

- Gráficos que empilham renomeados para "Empilhamento": "Empilhamento por ferramenta" (era Empilhado por ferramenta) e "Empilhamento por modelo" (era Tokens por modelo), no título do painel, no menu Gráfico e na grade Adicionar (abreviações Ferramenta (E) e Modelo (E)). Paineis gravados com os nomes antigos migram sozinhos; títulos personalizados não são tocados.

## [0.74.0] - 2026-09-27

### Adicionado

- "Exportar gráficos…" no menu Edit: janela de exportação em lote no formato das origens de ferramentas, com colunas para incluir (checkbox), gráfico (nome por extenso), período, saída (arquivo ou grupo) e nome do grupo. Grupos juntam vários gráficos numa única imagem vertical (ex.: Tokens por modelo mensal com outro gráfico logo abaixo). As linhas ficam gravadas nas preferências, há marcar/desmarcar todos e a lista nasce com seis linhas padrão; a janela é compacta e rola quando a lista cresce. Nomes de saída seguem as regras do export (ASCII, sem espaços, carimbo ISO): arquivo individual usa o tipo do gráfico, grupo usa o nome do grupo.

## [0.73.0] - 2026-09-27

### Corrigido

- Algoritmo de cores por modelo reescrito: a atribuicao agora confere a distancia contra TODAS as cores ja usadas (nao so os 3 vizinhos anteriores) e escolhe, entre variantes de luz e matiz do proprio tom do modelo, a que maximiza a separacao. Com isso listas grandes (dezenas de modelos) nao repetem mais cores — antes a tabela de 12 tons com janela curta fazia duas cores iguais voltarem a aparecer lado a lado.

## [0.72.0] - 2026-09-27

### Adicionado

- "Procurar fontes de uso no sistema" (menu Grafico) e secao "Varredura do sistema" na janela Ferramentas: varredura agressiva por assinaturas de historicos (bancos, ledgers, jsonl de uso) na pasta do usuario, no Application Support e nas raizes XDG, limitada por profundidade e sem abrir conteudo — enfonta pastas inclusive de ferramentas desinstaladas (copias de outra maquina).
- Qwen: leitura do usage_record.jsonl (registro agregado por sessao das versoes novas do CLI); sessoes ja cobertas pelos registros de API continuam prevalecendo.

### Alterado

- Botoes da grade Adicionar: rotulos em linha unica que usam toda a largura disponivel sem cortar texto, com um caractere de reserva na borda e reducao minima de escala (0,8) apenas quando necessario.
- Legendas dos graficos de serie (Linha/Barras por ferramenta, Empilhado, Linhas/Tokens por modelo) flutuam DENTRO do grafico no topo quando o inicio ou o fim do periodo tem folga (pico abaixo de 60% do maximo na quarta correspondente), economizando a linha inferior; sem folga, a legenda permanece embaixo alinhada ao zero. Verticais e heatmap mantem as legendas proprias.

## [0.71.0] - 2026-09-27

### Adicionado

- Importação de uso do MiMoCode (CLI `mimo` e Xiaomi MiMo AI, que compartilham o mesmo banco): cada passo concluído do agente vira um evento, com o modelo efetivo pela última mensagem do usuário da sessão, cache de leitura/gravação somando ao IN e raciocínio somando ao OUT. O Mimo passa a aparecer na barra lateral e nos gráficos com o consumo real (na máquina de teste: 550 eventos, 76,8M tokens).

## [0.70.0] - 2026-09-27

### Alterado

- Composição do PNG exportado do mapa de calor: a grade e o cartão "Mais usados" ficam lado a lado (o cartão flutuava sozinho no espaço vazio à direita) e a grade é dimensionada pela largura do próprio export.

## [0.69.0] - 2026-09-27

### Corrigido

- O PNG exportado do mapa de calor sai completo (grade de células, cabeçalhos de dia, faixas de hora, banner IN/OUT/TOTAL e cartão "Mais usados"). A grade ficava vazia porque o exportador de imagem não renderiza conteúdo dentro de ScrollView nem materiais translúcidos; o export agora usa as versões sem rolagem e com fundo sólido. As legendas dos gráficos verticais, que também ficavam em ScrollView, seguem a mesma correção.

## [0.68.0] - 2026-09-27

### Corrigido

- As legendas dos gráficos "Barras verticais por modelo" e "Barras verticais por ferramenta" voltam a começar alinhadas com o zero do eixo Y, como as demais legendas.

## [0.67.0] - 2026-09-26

### Corrigido

- As cores dos interruptores das seções Ferramentas e Modelos na barra lateral agora são as mesmas dos gráficos: passam pela mesma resolução com desempate de vizinhança usada pelas séries (três modelos que caiam no mesmo tom da tabela base — glm-5.3-flash, swe-2 e gpt-6-astra — passam a ter cores próprias, como aparecem nos gráficos). O painel vertical por ferramenta também adotou a mesma resolução.

## [0.66.0] - 2026-09-26

### Alterado

- O cartão "Mais usados" do mapa de calor acompanha o conteúdo (sem espaço morto entre nome e valor) e desceu ligeiramente, deixando de cobrir os cabeçalhos de dia.

## [0.65.0] - 2026-09-26

### Adicionado

- Cada painel exibe, centralizado no rodapé, o período resolvido do gráfico (ex.: "Período: 01/09/26, 00:00 → 26/09/26, 22:29"), e o PNG exportado passa a carregar a mesma linha centrada sob o título — a imagem exportada passa a dizer a que período se refere.

## [0.64.0] - 2026-09-26

### Alterado

- A legenda dos gráficos de série (Linha por ferramenta, Barras por ferramenta, Empilhado por ferramenta, Linhas por modelo e Tokens por modelo) começa alinhada com o zero do eixo Y, depois da calha dos valores, em vez de colar no canto esquerdo do quadro.

## [0.63.0] - 2026-09-26

### Alterado

- O título "TokenGraph" fica centralizado na barra de ferramentas; o botão que recolhe a barra lateral permanece onde está.
- O botão de expansão das listas da barra lateral passa a dizer apenas "Mais N" (era "Mais N com consumo") e os avisos de lista vazia viram "Nenhuma ferramenta." / "Nenhum modelo."

## [0.62.0] - 2026-09-26

### Adicionado

- Novo painel "Barras verticais por ferramenta": uma coluna por ferramenta do período em ordem de uso, cor por ferramenta, valor em chip sobre a barra e toggle Log, na mesma forma do vertical por modelo. Disponível no menu "+" de novo painel, no menu Gráfico da barra do sistema e na grade "Adicionar".

### Alterado

- Os botões da seção "Adicionar" usam rótulos curtos, em grade 5x2 na ordem definida pelo usuário (Heatmap, Modelo (B.v.) / Token (mod.), Ferramenta (B) / Acumulado, Modelo (B) / Ferramenta (B.v.), Linha (mod.) / Linha (F.), Barras (F.)), sem botão largo; o nome completo aparece no mouse over.
- Os antigos paineis "Linha" e "Barras", que são por ferramenta, passam a se chamar "Linha por ferramenta" e "Barras por ferramenta" (em paineis novos e nos já gravados com o título padrão); o empilhado passa a "Empilhado por ferramenta" para não colidir, e os layouts existentes migram sozinhos.

## [0.61.0] - 2026-09-26

### Removido

- A opção "Personalizada" saiu da ordenação das ferramentas, tanto no seletor da barra lateral quanto nas Configurações (que passaram a oferecer apenas "Total" e "Alfabético", como nos modelos). Quem tinha "Personalizada" gravada volta para "Total"; o bloco de ordem manual com setas saiu das Configurações.

## [0.60.0] - 2026-09-26

### Adicionado

- Janela "Indicadores" (menu Ajuda > Indicadores) reunindo as mesmas informações que ficavam no rodapé da barra lateral: tokens das ferramentas ligadas, fonte, última leitura, duração, cache, próxima leitura e avisos.

### Alterado

- O seletor de linhas dos seletores Ferramentas e Modelos passou a exibir "Visível:" fora da caixa (que segue com o número). Os valores padrão mudaram para 5 (Ferramentas) e 6 (Modelos) e ficaram gravados nas Configurações, na nova seção "Linhas visíveis na barra lateral", onde podem ser ajustados de 0 a 50.

### Removido

- A seção "Indicadores" saiu da barra lateral (o conteúdo está na janela própria).

## [0.59.0] - 2026-09-26

### Adicionado

- Refazer: o botao Desfazer ganhou o par Refazer, com os simbolos padroes de desfazer/refazer. Os dois ficam na regiao esquerda da barra, imediatamente ao lado do botao que recolhe a barra lateral; dicas de mouse simples ("Desfazer" / "Refazer"). Toda acao nova invalida o refazer.

### Alterado

- "Atualizar dados" trocou para o simbolo de duas setas em circulo (sync), distinto do desfazer, mantendo a posicao na direita.
- O botao "+" deixou de inserir um painel ao clicar: agora abre o menu com os nove tipos de grafico para escolher, e o submenu "Reabrir" (paineis fechados) continua dentro dele.

## [0.58.0] - 2026-09-26

### Alterado

- Os seletores "Ordenar" da barra lateral ficaram padronizados: as opções de uso e alfabética passaram a se chamar "Total" e "Alfabético" nos dois (Ferramentas e Modelos). "Personalizada" continua disponível apenas em Ferramentas, e a dica de mouse do seletor agora explica o que cada opção faz.

## [0.57.0] - 2026-09-26

### Adicionado

- Nas seções Ferramentas e Modelos da barra lateral, a linha do botão "Mais N com consumo" ganhou, à direita, um seletor da quantidade de linhas exibidas, de 0 até o total. Escolher um número volta ao modo compacto com aquela quantidade (0 esconde a lista); "Mais N" continua expandindo tudo e "Recolher" volta.

## [0.56.0] - 2026-09-26

### Alterado

- A opção de ordenação da barra lateral deixou de ser "TOTAL do periodo" e passou a ser "Total do período" (inclusive nas dicas de mouse). Os rótulos de tokens IN/OUT/TOTAL nos paineis e banners seguem como estavam.

## [0.55.0] - 2026-09-26

### Alterado

- Barra de ferramentas padronizada e mais discreta: "Redesenhar" saiu da barra (segue disponível no menu Gráfico da barra do sistema); "Atualizar dados" virou um símbolo de atualização com a dica ao passar o mouse; "Paineis" ficou com apenas Recolher todos e Expandir todos.
- "Novo painel" virou o botão "+" da barra: o clique adiciona um painel novo e o clique e segure (ou a seta) abre a lista de painéis fechados para reabrir, que saiu do menu "Paineis".

## [0.54.0] - 2026-09-26

### Adicionado

- Seção "Modelos" na barra lateral, no mesmo formato do seletor de ferramentas: linhas com interruptor na cor do modelo, TOTAL na faixa de cima e eventos/IN/OUT embaixo, seis visíveis antes de "Mais N com consumo" e um seletor "Ordenar" com duas opções: Por uso no período (padrão) e Alfabético.
- Todos os modelos ficam marcados (ligados) por padrão; desligar um modelo o oculta dos gráficos de modelo (incluindo as variantes que somam nele), do total que serve de base aos percentuais e dos "Mais usados" do mapa de calor. O modelo desligado continua listado, apagado, para voltar com um clique, e o botão Desfazer reverte a alteração.

## [0.53.0] - 2026-09-26

### Alterado

- A faixa de datas personalizadas (De e Até) ficou recolhida na barra lateral: por padrão a seção Período mostra só o menu de presets e a linha de status com o intervalo. Como De e Até só são editáveis com o preset "Personalizado", eles reaparecem sozinhos quando esse preset é escolhido e voltam a se recolher ao trocar de período.

## [0.52.0] - 2026-09-26

### Alterado

- Cada linha de ferramenta da barra lateral passou a ocupar duas faixas em vez de três: nome e TOTAL na de cima; na de baixo, o número de eventos fica encostado à esquerda e IN/OUT colados à direita. Fontes, textos e cores não mudaram.
- O espaço ganho mostra mais ferramentas no mesmo lugar: seis linhas visíveis antes do botão "Mais N com consumo", em vez de quatro.

## [0.51.0] - 2026-09-26

### Removido

- A barra de ferramentas exibida acima do primeiro gráfico aberto saiu do painel: ela mudava de gráfico conforme os painéis eram recolhidos ou expandidos e duplicava a lista da barra lateral. Ligar e desligar ferramentas continua na barra lateral e na janela Ferramentas, que também cobre as sem programa instalado.
- Nas Configurações, o interruptor "Exibir seletor acima do primeiro gráfico" deixou de existir junto com o seletor; "Exibir lista na barra lateral" segue como estava.

## [0.50.0] - 2026-09-26

### Corrigido

- O período escolhido não volta mais ao padrão de 1 semana quando o app é reaberto ou atualiza os dados: preset e datas personalizados ficam gravados nas preferências. Era o que fazia o mapa de calor trocar de formato (diário com colunas de 1 h para semanal com faixas de 4 h) só por atualizar dados, sem o período ter mudado.
- O texto de resposta de IA colado no campo de título deixou de permanecer como título do painel: colagem que enche o limite de 80 caracteres (ou título vazio) volta ao nome do próprio tipo de gráfico, como "Mapa de calor". A correção vale na edição, no carregamento do layout já gravado (o slop reportado sai do disco na mesma abertura) e cobre painéis fechados.

### Protegido

- Desfazer do período também grava a escolha revertida; as datas do período personalizado passam pelos mesmos guardas de undo e gravação do preset.

## [0.49.0] - 2026-09-26

### Adicionado

- Temas Paper, Mint e Win98 no seletor de Aparência, cada um com paleta completa (fundo, cartão, borda, texto, destaque e rampa do heatmap); o seletor passa a ter 24 opções.
- Seletor de tema na barra lateral, acima de "Ferramentas neste Mac": dropdown simples com os temas escuros em ordem alfabética e depois os claros, igualmente em ordem alfabética (Sistema no topo).
- Lista de modelos do heatmap dentro da área do gráfico, no estilo do slopmeter: cartão translúcido sobreposto à grade com "Mais usados" e "Uso recente" completos; as sequências continuam abaixo do gráfico.

### Protegido

- Colagem acidental de texto longo (resposta de IA) não vira mais título de painel: na edição o título é sanitizado (sem quebras de linha, sem travessão, espaços colapsados, limite de 80 caracteres) e ao carregar o layout os títulos já persistidos também são saneados. Um teste cobre a colagem real relatada.

### Alterado

- Nome do arquivo de exportação de PNG não contém espaços nem caracteres fora de ASCII e ganha carimbo ISO até segundos (ex.: `TokenGraph-Barras_por_modelo-2026-09-26T024000.png`).

### Segurança

- Rampa do heatmap deixou de ser um dicionário com força-unwrapping (um tema sem entrada travaria no primeiro gráfico) e passou a ser um switch exaustivo: tema novo sem rampa não compila. Testes novos garantem rampa de 4 passos distintos para todos os temas e a política de esquema de cor.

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
