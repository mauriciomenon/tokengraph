# Validacao 0.67.0 (build 63)

Correcao reportada pelo usuario: tres toggles da secao Modelos na sidebar estavam da mesma cor e nao correspondiam as cores dos graficos.

## Causa raiz

- A sidebar de modelos usava `Palette.modelColor` — o tom BRUTO derivado por hash do nome. `glm-5.3-flash`, `swe-2` e `gpt-6-astra` caem no mesmo slot da tabela base (o acinzentado), e os graficos nao mostram esse tom porque usam `Palette.distinctHexes`, que resolve colisoes de vizinhanca com candidatos derivados do proprio nome.

## Correcao

- Sidebar de Modelos: o tint de cada toggle vem de `distinctHexes(for: models.map(\.name))` — a mesma resolucao dos graficos, na mesma ordem de uso.
- Sidebar de Ferramentas: o tint vem de `distinctSeriesColors` (modo marca) sobre a lista em ordem alfabetica, igual as series; antes usava a cor configurada bruta, que pode divergir quando vizinhos recebem variantes de luminosidade.
- Vertical por ferramenta (0.62): migrou de `Palette.color` para `distinctSeriesColors` pelo mesmo motivo.
- `Palette.modelColor` foi removido (era a armadilha que causou o bug); a API unica para cor de modelo e `distinctHexes`.

## Verificacao

- 325 testes (23 suites) passando, com teste novo: `modelosDaColisaoDeBaseRecebemCoresProprias` (a tripla colidente recebe tres cores distintas via distinctHexes).
- SwiftLint sem violacao nova em relacao ao baseline.
- Validacao ao vivo na janela real: toggles de glm-5.3-flash, swe-2 e gpt-6-astra nas mesmas cores das series dos graficos.
- Empacotamento com smoke test de abertura e instalacao em /Applications.
