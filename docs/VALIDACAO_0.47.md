# Validacao 0.47

Data: 2026-09-25. Build 0.47.0 (39).

## O que foi verificado

- 309 testes em 21 suites (Swift Testing, DEVELOPER_DIR do Xcode-beta): suite
  completa passando, incluindo o novo teste do `Aggregation.dayUsageOrder`
  (data como criterio primario, uso decrescente dentro do dia, desempate por
  nome, duplicatas mantidas na ordem recebida).
- Validacao AO VIVO via computer use (arvore de acessibilidade + captura
  nativa da janela real, app 0.47.0 rodando, periodo Ultimos 7 dias):
  - Mapa de calor: Mais usados swe-2 551,9M > gpt-6-sol 400,8M > deepseek
    238,0M > gemini 192,5M; Uso recente oculto por redundancia (0.44).
  - Linha: legenda Devin, Codex, Oh My Pi / OMP, Zcode, Cursor, Pi, Open Code,
    Qwen CLI, Hermes, Claude Code, Grok (uso decrescente, bate com os totais
    da sidebar).
  - Card de mouse over do Linha com o mouse real do usuario sobre o grafico:
    card aberto AO LADO da linha de hover (direita, topo do plot), sem cobrir
    a barra; nomes coloridos na cor da ferramenta (OMP rosa, Codex azul);
    linhas em uso do dia (OMP 20,8M antes de Codex 603,0k).
  - Barras por modelo: linhas swe-2 551,9M | 27,5% > gpt-6-sol 400,8M |
    20,0% > deepseek 238,0M | 11,9% > gemini 192,5M | 9,6% > claude-opus-5-5
    181,0M > glm-5.3 164,1M > glm-5.3-flash 84,5M > astra 65,7M > luna 42,4M
    > cursor-grok 21,8M (uso decrescente; valores na arvore).
  - Barras verticais por modelo (pre-restart, mesma build): colunas e legenda
    em uso com valores descendentes na arvore (swe-2 543,4M ... cursor-grok
    21,8M).
  - Linhas por modelo (pre-restart): legenda em uso, valores na arvore
    ([62]-[71] descendentes).
  - Tokens por modelo (pre-restart): legenda em uso com Outros no fim.
- Tipografia do card unificada (build 40): nome, valor e percentual na mesma
  fonte proporcional de 11pt (caption2); os numeros deixaram de usar
  monospacedDigit, cujos digitos do SF Mono aparentavam corpo maior que o
  resto da linha (constatado por crop ampliado do card real: data > valor >
  nome). Data permanece semibold como titulo.
- Legenda do Linha no periodo Hoje lida ao vivo: Devin, Zcode, Cursor, Codex,
  Qwen CLI, Open Code, Pi, Hermes, Grok, Oh My Pi / OMP (uso decrescente,
  bate com os totais da sidebar de hoje).
- Por codigo + teste (mesmos componentes ja provados ao vivo): Barras
  (agrupada) e Acumulado compartilham do Linha a legenda
  (`chartForegroundStyleScale` com `usageTools`) e o card (`ToolHoverCard`);
  Barras por ferramenta e Tokens por modelo compartilham os segmentos
  ordenados por `dayUsageOrder`, coberto por teste unitario. A rolagem
  sintetica do computer use nao propaga ao ScrollView deste layout, impedindo
  a captura desses paineis especificos; a checagem manual do usuario na
  propria tela cobre o restante.

## Criterio unico final

- Tudo por UTILIZACAO (tokens decrescentes): legendas, cards de hover
  (incluindo dentro do dia), segmentos das empilhadas, listas e colunas de
  modelos. Tempo so como eixo X das series temporais. Nenhum criterio
  alfabetico permanece em rotulo de dados (desempate interno apenas).
