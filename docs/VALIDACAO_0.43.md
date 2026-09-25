# Validacao 0.43

Data: 2026-09-25. Build 0.43.0 (35).

## O que foi verificado

- 307 testes em 21 suites (Swift Testing, DEVELOPER_DIR do Xcode-beta): suite
  completa passando, incluindo o novo teste de modelo efetivo por resposta do
  Devin (troca de modelo no meio da conversa, auxiliar compactor e campo
  ausente ou vazio).
- Diagnostico no banco real do Devin (`~/.local/share/devin/cli/sessions.db`):
  2.389 respostas com etiqueta trocada e 456.494.691 tokens re-rotulados no
  historico, incluindo `claude-opus-5-5-medium` (573 respostas; 181,0M de
  tokens), `gemini-3-8-flash-medium` (1.063; 192,5M) e `claude-fable-5-1-medium`
  (277; 26,8M). O campo `generation_model` esta presente em 100% das 24.726
  respostas com metricas desde 06/07; o fallback para o modelo da sessao segue
  de guardiao para respostas futuras sem o campo.
- Cache real do usuario apos a varredura das 22:07 UTC: devin agora registra
  `claude-opus-5-5-medium` (573), `gemini-3-8-flash-medium` (1.063) e
  `claude-opus-5-high` (130); o detail do loader informa 82 respostas
  auxiliares atribuidas ao modelo da sessao, conferindo com a contagem crua do
  banco (65 compactor + 17 summarizer).
- A normalizacao existente cuida da exibicao: `medium`/`high` sao sufixos de
  esforco e somem (`claude-opus-5-5-medium` exibe como claude-opus-5-5);
  `flash` nunca e fundido (`gemini-3-8-flash-medium` exibe como
  gemini-3-8-flash). Opus 5.5 e Opus 5 permanecem modelos distintos, como deve
  ser.
- Empacotamento 0.43.0 com smoke test de abertura; app instalado em
  /Applications substituindo o 0.42 e reaberto.
- zcode recuperou na varredura pos-reinicio (eventos fresh ate 19:08 local, 38
  novos apos as 00:25). A falha anterior ficou comprovada no log unificado:
  ENOENT ao abrir `~/.zcode/cli/db/db.sqlite-wal` dentro do TokenGraph as
  18:39:18, 18:41:21 e 18:42:18, um segundo antes de cada `recarga concluida`
  das tres varreduras consecutivas, com escrita concorrente do CLI ativo; o
  mecanismo exato do escritor (checkpoint ou encerramento de conexao que remove
  o WAL) nao e observavel no nosso log. Nao foi um evento unico, e sim corrida
  recorrente durante uso pesado; banco saudavel antes e depois (WAL presente e
  consultavel).
- Cursor segue com timeout de exportacao (30 s) preservando dados anteriores.
  Nao e transitorio: o cancelamento -999 as 18:42:17.8 fecha exatamente os 30 s
  da varredura iniciada as 18:41:47; o sistema tem WPAD/PAC ativo
  (ProxyAutoConfigEnable=1, `http://wpad/wpad.dat`) e o log mostra avaliacao
  do PAC expirando (-1001) na mesma janela. Continuou falhando na varredura
  das 22:07; pendencia externa de rede, sem perda de dados.

## Limites

- A re-rotulagem vale para todo o historico porque o devin e recarregado
  integralmente a cada varredura; nao ha migracao de cache nem acao do
  usuario.
- A lista de geradores auxiliares e fechada (compactor, summarizer); um
  auxiliar novo criado pelo Devin apareceria como modelo proprio ate ser
  catalogado na lista.
