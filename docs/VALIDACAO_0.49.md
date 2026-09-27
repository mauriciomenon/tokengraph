# Validacao 0.49

Data: 2026-09-26. Build 0.49.0 (42).

## O que foi verificado

- 314 testes em 21 suites (Swift Testing, DEVELOPER_DIR do Xcode-beta): suite
  completa passando, incluindo os 3 testes novos:
  - `todoTemaTemPaletaDeHeatmapCompleta`: todos os 24 temas (21 anteriores +
    Paper, Mint, Win98) produzem rampa de heatmap com exatamente 4 passos
    distintos.
  - `esquemaDeCorSeguePoliticaDoTema`: colorScheme nil apenas no tema
    Sistema; os demais declaram claro ou escuro.
  - `nomeDeExportacaoSemEspacoComCarimboISO`: nome de PNG com prefixo
    TokenGraph-, titulo saneado (sem espacos, apenas ASCII, pontos e afins
    viram sublinhado) e carimbo ISO ate segundos em formato basico de 17
    caracteres (yyyy-MM-ddTHHmmss).
- Ponto fragil eliminado: a rampa do heatmap deixou de ser dicionario com
  force unwrap (`heatmapColors[self]!`) e virou switch exaustivo de
  expressao — tema novo sem rampa NAO compila. O caso .system ficou dentro
  do switch (o if anterior nao dispensava a exaustividade exigida pelo
  compilador; descoberto na compilacao desta rodada).
- Novos temas conferidos por codigo em todas as superficies: colorScheme
  (claro nos tres), errorColor e cardBorder (derivados do colorScheme,
  automaticos), background (paper 0xF7F5F0, mint 0xF0FAF5, win98 teal
  0x008080), card (branco, branco, cinza 0xC0C0C0), text (0x1C1B18, 0x123B2E,
  preto), accent (0x3B6EA5, 0x10B981, navy 0x000080) e rampa propria do
  heatmap.
- Exportacao de PNG: o seletor de salvamento abre com
  `TokenGraph-<titulo saneado>-<carimbo>.png` (ex.:
  `TokenGraph-Barras_por_modelo-2026-09-26T024000.png`); o teste pegou de
  imediato um bug do primeiro rascunho (interpolacao de [Character] no
  lugar do String).
- Seletor de tema na sidebar (acima de Ferramentas neste Mac): dropdown com
  Sistema, grupo Escuros e grupo Claros, ambos em ordem alfabetica; os grupos
  derivam de colorScheme (nenhuma lista manual para manter).
- Lista de modelos do heatmap movida para DENTRO da grade (overlay top-
  trailing, cartao material 240pt, estilo slopmeter a pedido do usuario):
  "Mais usados" e "Uso recente" completos; sequencias ficam abaixo. Reversivel
  por ser um overlay isolado (heatmapModelsOverlay).
- Guarda de titulo de painel: colagem acidental de resposta de IA virou titulo
  real do heatmap (persistido no settings). Sanitizacao na edicao
  (UsageStore.editPanel) e no carregamento do layout: sem quebras, travessao
  vira hifen, espacos colapsados, limite de 80 + ellipsis. Teste usa o slop
  real reportado e cobre paineis abertos e fechados. Auditoria de campos de
  texto similares: caminho em ToolsWindow (baixo risco), nome de colecao e
  HEX em Settings (avaliados, sem guarda adicional).
- Empacotamento com smoke test de abertura e instalacao em /Applications.
- Refinamento por inspecao ao vivo (computer use, build 44): o cartao do
  overlay passou de subheadline/regularMaterial/240pt para caption2/
  ultraThinMaterial/210pt com borda cardBorder e valores em secundario —
  proporcional ao estilo slopmeter; insightModelsBlock removido por ficar sem
  uso. Conferido por captura da janela real: cartao compacto no canto
  superior direito da grade, celulas visiveis ao redor.

- Os tres temas novos foram APLICADOS E VERIFICADOS AO VIVO via computer use
  (settings.json trocado e app reaberto por tema, restaurado para Sistema ao
  final): Paper (papel quente, cartoes brancos, rampa verde-creme legivel),
  Mint (fundo menta, texto verde-escuro, rampa menta) e Win98 (desktop teal,
  cartoes cinza C0C0C0, heatmap cinza->navy com pico azul-marinho). O seletor
  da sidebar foi aberto ao vivo e mostra Sistema no topo, grupo Escuros
  alfabetico (Ayu a Tokyo Night) e grupo Claros alfabetico (Catppuccin Latte a
  Win98), com marcador no tema atual.

## Limites

- As rampas novas sao escolha de design (verde de papel, menta, cinza-navy
  do Win98); nao ha referencia oficial de heatmap para esses estilos.
- A varredura visual dos temas novos na tela real nao foi feita (o seletor
  e o mesmo testado por codigo); trocar de tema na UI e verificado pelo
  usuario em um clique.
