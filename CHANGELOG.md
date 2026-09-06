# Changelog

Formato baseado em [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).
Versionamento `0.x`: cada rodada sobe o minor. Não vai a 1.0.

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
