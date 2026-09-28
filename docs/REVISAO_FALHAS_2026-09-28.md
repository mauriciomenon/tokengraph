# Revisao de falhas e estado das ordens (2026-09-28)

Documento de passagem para outro agente. Escrito pelo agente que executou as rodadas 0.78 a 0.103.
Ordem deste arquivo: (1) o que o usuario insiste e NAO foi atendido direito, (2) resumo dos pedidos,
(3) o que eu fiz errado, (4) o que considero certo, (5) pendencias com o que falta para fechar.

## 1. O que o usuario insiste e continua mal atendido

1. **Heatmap: grade sempre completa, quadrado sempre visivel.** Pedido repetido desde a 0.80
   ("sempre com quadrados, sem buracos", "tem que desenhar as bordas dos quadrados", "nao precisa
   pintar os dias sem uso"). Estado atual (0.103): a borda e desenhada em toda celula, o
   preenchimento indica uso, o quadrado e fixo em 24 pt e o conjunto grade mais legenda e
   centralizado. Eu cheguei aqui depois de quatro rodadas erradas; a avaliacao visual final e do
   usuario, nao minha.
2. **Legenda do heatmap.** Ele nunca pediu para mudar de lugar: eu movi para a linha de cima do
   painel, depois para o lado, depois para baixo, e ainda tentei crescer o quadrado ate 40 pt
   ("essa merda horrenda"). O correto era manter a posicao original e reservar espaco na grade, sem
   crescimento de celula. Feito na 0.103, mas com desgaste grande.
3. **Skills com numeros reais.** Falta Cursor e omp (as duas maiores fontes) e Codex. Minhas regras
   de leitura de SKILL.md nao passaram na validacao feita por mim mesmo: Cursor casou 0 chamadas e
   omp casou 453 contra ~104 validadas por dedupe. Ficaram desligadas. Falta: regra de leitura de
   SKILL.md que funcione no Cursor (os transcripts apontam para `~/.cursor/skills-cursor`, fora do
   padrao `/skills/<nome>/SKILL.md`), dedupe real por id de chamada no omp, e a regra do Codex
   (`~/.codex/thread_history_1.sqlite`, `thread_items.item_json`) que casou 965 itens contra ~24
   validados quando eu tentei.
4. **Aproveitar a area do painel.** Ele cobrou duas vezes ("aproveite a area", "tem espaco caramba").
   A regra do proprio projeto diz que o quadrado tem tamanho fixo e nao cresce para preencher a
   tela. Fica em aberto o que ele quer exatamente: centralizar (feito na 0.103), crescer celula
   (rejeitado por ele na 0.102) ou outro arranjo.
5. **Push no GitLab.** Nunca concluido nesta adversidade: SSH responde "access rights" e HTTPS
   devolve 403 (token sem escopo de escrita). Depende de PAT com `write_repository`.
6. **Rosa em itens pouco usados.** Pedido literal: rosa permitido para itens pouco usados, nunca em
   destaque. Implementado como regra posicional (proibido nas 5 primeiras posicoes, livre depois).
   Falta ele confirmar que e isso.

## 2. Resumo dos pedidos, por ciclo

### 0.29 a 0.48

- Totalizacao correta por ferramenta; nunca entregar pela metade; release com binarios; janela
  redimensionavel nos testes.
- Variantes de modelo (medium/high/fast) somam no modelo base, lista fechada.
- Fontes e espacos de graficos: nao encolher demais, espaco de guarda, legenda com respiro.
- Cores: mesma cor por modelo e por ferramenta em qualquer painel; nunca rosa em destaque;
  separacao global entre cores vizinhas; degrade topo/base e horizontal invertido.
- Ordem: modelos por uso sempre; reordenar paineis na sidebar com seta e tooltip.

### 0.49 a 0.77

- Titulo de painel sob guarda (slop de IA nao pode virar titulo).
- Temas: revisar politica e ampliar catalogo, seletor de tema na sidebar acima de ferramentas,
  escuros em ordem alfabetica e depois claros; heatmap em switch exaustivo.
- Seletor de modelos igual ao de ferramentas, todos ligados; ordenacao Total/Alfabetico; explicar
  "Personalizada" (removida depois).
- Barra de ferramentas padronizada; Redesenhar no menu; Atualizar como simbolo; Paineis so
  recolher/expandir; + com Reabrir; Desfazer/Refazer juntos.
- "TOTAL" em prosa vira "Total"; rotulos de token seguem em maiuscula.
- Quantidade exibida nos seletores da sidebar, persistida.
- Legenda dentro do grafico quando cabe, fonte um ponto maior, vidro por tema, contorno ultrafino.
- Periodo visivel no painel e no PNG exportado.
- Exportar PNG nao pode sair vazio.
- Sem bolha de titulo; "Tokengraph" escrito.
- Exportador em lote (menu Edit), grupos, nomes longos, sem "Sugestoes".
- Atualizacao automatica de 10 min a 24 h, exibindo horas acima de 60 min.
- Skills: grafico de chamadas, depois por ferramenta e por modelo, sem entrar no Adicionar.

### 0.78 a 0.103

- Rosa fora de destaque; chip de valor legivel sobre cor clara; titulo acompanha o tipo do painel.
- Heatmap: sem buracos (borda em todas as celulas), degrade que separe pouco uso de nenhum uso,
  legenda na posicao original sem invadir a grade, sem barra de rolagem, sem cortar coluna.
- Skills: 15 por pagina nas tres variantes; botao de expandir sempre visivel; sem nomes invalidos
  (`*`, `**`, `r*`); modelo real em todas as chamadas; atualizar pelo ciclo normal do app.
- Organizacao automatica dos paineis: ordem canonica cobrindo todos os tipos, acao no menu Grafico e
  no menu Paineis, ordem personalizada em Settings persistida, sem duplicar grafico.
- Preferencias tem que gravar de fato.
- Nada de crop, nada de invadir area, nada de vazio sem criterio.

## 3. O que eu fiz errado

1. **Interpretei errado e insisti no erro**: mexi na posicao da legenda do heatmap tres vezes, cada
   uma pior que a anterior, quando o pedido era manter a posicao e reservar espaco.
2. **Cresci o quadrado ate 40 pt** para preencher a largura, contra a regra documentada no proprio
   projeto e contra o que ele queria. Resultado: grade feia, cobrado na hora.
3. **Preferencias nao gravavam e eu nao vi por muitas rodadas.** O observador de `settings` nunca
   chamava a gravacao; so alguns caminhos salvavam. So encontrei quando ele cobrou de novo.
4. **Auditorias minhas ficaram incompletas.** Ele precisou pedir duas vezes a lista de pedidos nao
   atendidos; na primeira vez eu listei o que lembrava, nao o que o historico dizia.
5. **Numeros inflados ou zerados em fontes novas**: Codex com 965 itens contra 24 reais, omp 453
   contra 104, Cursor 0. Eu so percebi porque conferi depois; se nao tivesse conferido, teria
   embarcado dado falso.
6. **Entreguei rodadas sem verificacao visual**, dizendo "validei por codigo e teste" enquanto a
   janela do terminal cobria o app nas capturas. Isso nao e verificacao.
7. **Ajustes de UI feitos sem olhar o resultado**: borda em todas as celulas, chip, legenda,
   ocupacao da area. Cada um custou uma rodada de bronca.
8. **Perguntei pouco e presumi muito** no comeco das series (por exemplo, o significado de
   "envoltoria", "aproveite a area", "nao invade a area").

## 4. O que considero certo no que fiz

1. **Causa raiz com dado real**: paleta gerando rosa por rotacao de matiz (indigo +66 cai no
   magenta), cache do Codex com 13.116 eventos sem modelo (o `turn_context` chega depois dos
   primeiros `token_count`), preferencias sem gravacao, skills `*` vindas de glob do Hermes.
2. **Prova antes de afirmar**: sonda de cobertura do heatmap (372 celulas para 372 dias), contagem
   de fontes de skill contra amostra validada, teste de contraste da escala em todos os temas.
3. **Recusa a embarcar numero falso**: Codex, omp e Cursor ficaram desligados por nao passarem na
   validacao, com o motivo documentado no codigo e no HANDOFF.
4. **Regras verificadas por teste onde dava**: ordem canonica cobrindo os 13 tipos, dedupe de
   paineis, titulo acompanhando o tipo, paleta sem rosa em destaque, contraste por tema.
5. **Entrega completa em toda rodada**: build, 361 testes, dmg e zip, instalacao em /Applications,
   commit com autoria do usuario, tag, push no GitHub e no origin, release com binarios.
6. **Memoria do projeto atualizada** a cada achado (fontes de skill, ordem dos paineis, guardas de
   titulo, heatmap, erros que atravessam rodadas).

## 5. Pendencias com o que falta exatamente

| Pendencia | O que falta |
|---|---|
| Cursor nas skills | Regra de leitura que case os transcripts (`~/.cursor/projects/*/agent-transcripts/*.jsonl`); o padrao e leitura de `SKILL.md`, mas os caminhos usam `~/.cursor/skills-cursor/<nome>/SKILL.md`; dedupe por id de chamada e validacao contra amostra (~106 nomes distintos) |
| omp nas skills | Mesmo tipo de regra; a minha casou 453 contra ~104 validadas, ou seja conta leitura repetida no historico |
| Codex nas skills | `~/.codex/thread_history_1.sqlite`, `thread_items.item_json`; minha regra casou 965 contra ~24 validadas (conta grep/listagem de caminho como invocacao) |
| GitLab | PAT com `write_repository` (ou `api`); hoje SSH falha e HTTPS devolve 403 |
| Rosa pouco usado | Confirmar a regra posicional (proibido nas 5 primeiras posicoes) |
| Area do painel | Definir o que fazer com a sobra de largura sem crescer o quadrado (centralizar ja feito) |
| Bito Wingman | Entrou na 0.92 (35 requisicoes, sem modelo na origem) - conferir na tela |
