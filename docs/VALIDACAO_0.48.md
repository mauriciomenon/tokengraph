# Validacao 0.48

Data: 2026-09-26. Build 0.48.0 (41).

## O que foi verificado

- 311 testes em 21 suites (Swift Testing, DEVELOPER_DIR do Xcode-beta): suite
  completa passando, incluindo os dois testes novos:
  `falhaSemDadoAnteriorNaoAlegaPreservacao` (ferramenta sem span no cache
  recebe a mensagem crua; ferramenta com dado preservado recebe o prefixo) e
  `withSnapshotReportaFalhaOriginalEFallback` (corpo falha com LoaderError,
  backup falha com SQLiteError.open, diagnostico contem as duas causas).
- Auditoria externa (handoff de outro agente) verificada item a item antes de
  aplicar; nenhum finding foi aceito sem prova no codigo e no dado real:
  - CONFIRMADOS e corrigidos: warning de preservacao indevido (#1), aviso
    "uso nao medido" restrito a duas ferramentas (#6), erro do snapshot
    descartado (#8).
  - REFUTADOS com prova: #2b (UsageStore.swift:135-136 semeia allCases),
    #7 Hermes (s.input == soma das linhas task-vazias; task usage vive fora
    do agregado; query de composicao em 6 sessoes reais).
  - SEVERIDADE DERRUBADA: Amp (~/.config/amp so tem plugins/ vazio; sem dado
    local; raiz XDG adicionada por correcao) e Kilo (kilo.db tem esquema
    estilo OpenCode com message/part JSON, mas 0 linhas; loader adiado ate
    haver dado).
- Claude Code Desktop: sem usage local (esqueleto com synthetic e cost-state
  vazio); agora o status do claude/catch-all informa "Uso nao medido na fonte
  local; nao equivale a consumo zero" quando a ferramenta esta presente sem
  eventos.
- Empacotamento com smoke test de abertura e instalacao em /Applications.

## Limites

- #5 (eventos aninhados no catch-all) permanece teorico: nao existe amostra
  real de uso nas ferramentas candidatas desta maquina.
- #2a (corrida de deteccao no bootstrap, autocorrige) e #3 (codigo morto em
  JSONValue.date) ficam em backlog, sem efeito no usuario.
