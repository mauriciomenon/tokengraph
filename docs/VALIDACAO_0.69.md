# Validacao 0.69.0 (build 65)

Correcao do PNG exportado do mapa de calor vazio (reportado pelo usuario com o arquivo real: titulo, periodo e legendas apareciam, mas nenhuma celula da grade).

## Causa raiz

- O exportador (SwiftUI ImageRenderer) nao laid-outiza conteudo dentro de `ScrollView`: toda a grade do heatmap (cabecalhos de dia, rotulos de hora e o Canvas das celulas) vive dentro de um `ScrollView(.horizontal)` na tela e saia vazia no PNG. O cartao "Mais usados" tambem desaparecia porque materiais (`.ultraThinMaterial`) nao renderizam no ImageRenderer.

## Correcao

- HeatmapView, VerticalModelBarChart e VerticalToolBarChart ganham `isExport`: no export, a grade e renderizada solta (sem ScrollView), o cartao de modelos usa fundo solido do tema e as legendas dos verticais saem sem ScrollView (helper `legendScroll`).
- O corpo do export (PanelCard) monta as variantes `isExport` para heatmap e verticais; os demais tipos nao usam ScrollView/material e seguem inalterados.

## Verificacao

- PNG real exportado pelo menu do app 0.69 (arquivo em ~/Downloads, gerado na sessao do usuario) inspecionado: grade completa com celulas coloridas, cabecalhos 01/09 a 27/09, faixas 00h a 22h, banner IN/OUT/TOTAL, pico, legenda Menos/Mais, sequencias e cartao "Mais usados" presentes. Titulo e linha de Período corretos.
- 326 testes (23 suites) passando; SwiftLint sem violacao nova em relacao ao baseline.
- Empacotamento com smoke test de abertura e instalacao em /Applications.
