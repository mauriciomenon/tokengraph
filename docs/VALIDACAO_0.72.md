# Validacao 0.72.0 (build 72)

Rodada em duas frentes pedidas pelo usuario: (1) nao deixar ferramenta passar (deteccao, fontes de uso, varredura agressiva) e (2) legenda dentro do grafico para economizar linha.

## Varredura do sistema e fontes

- Inventario do disco executado (home + Application Support + XDG): dezenas de diretorios de agentes encontrados, incluindo nao instalados (copias de outra maquina: .bitowingman com bito-wingman.db, .codmate com sessionIndex-v4.db, .opencodex com spend-ledger-owner.sqlite, .ccassist com usage.db, .grokbot, .codeant, .lingma, .jules, .junie, .nao, .roo/.rovodev, variantes .kimi-code/.kimi-cu, .qoder-cn/.qodersec, .minimax-agent/.minimax-code, .antigravity-ide, entre outros).
- dsh (teste pedido): comando ~/.local/bin/dsh + apps "DSH Desktop.app" e "Open DeepSeek Harness Desktop.app" DETECTADOS — a ferramenta "DeepSeek Harness" aparece na janela Ferramentas (instalada, sem uso ainda: o ledger ~/.dsh/dsh-usage/usage-ledger.json existe com days vazio).
- UsageDeepScan: varredura por assinaturas de nomes com limite de profundidade e lista de podas; resultados na nova secao "Varredura do sistema" da janela Ferramentas e no menu Grafico > "Procurar fontes de uso no sistema". So nomes: nenhum conteudo e aberto.
- Qwen: usage_record.jsonl (formato novo do CLI) agora lido; verificacao com o dado real mostrou que as 9 sessoes do registro ja estavam cobertas pelos registros de API (que prevalecem por resposta) — nenhum token estava faltando; o caminho novo cobre sessoes que so existam no registro. Bug de accepts corrigido (arquivo na raiz da ferramenta = relative.count == 1).
- Pesquisa web exaustiva: o agente responsavel caiu por limite de 5 horas (reset 2026-09-28 01:36); a tabela com o inventario do disco esta em PESQUISA_FONTES_2026-09-27.md e a verificacao web das ferramentas fica pendente para a proxima janela.

## Legenda interna

- Series (Linha/Barras por ferramenta, Empilhado por ferramenta, Linhas por modelo, Tokens por modelo): a legenda flutua DENTRO do plot no topo quando a primeira (ou ultima) quarto do periodo tem pico abaixo de 60% do maximo global — o criterio usa os proprios dados (pico por data; empilhados somam). Sem folga, a legenda volta para baixo, alinhada ao zero. Verticais e heatmap mantem as legendas proprias (sobreposicao com barras/chips tornaria ilegivel, como o proprio usuario antecipou).
- Verificado ao vivo: "Tokens por ferramenta" com a legenda flutuante no topo esquerdo sobre a folga da serie, linha inferior economizada.

## Verificacao

- 334 testes (25 suites) passando; novos: UsageDeepScanTests (assinaturas conhecidas/desconhecidas, limite de profundidade, home vazia) e SurfaceQwenTests do registro de sessao (cobertura, precedencia da API, total divergente falha alto).
- SwiftLint sem violacao nova em relacao ao baseline.
- Empacotamento com smoke test e instalacao em /Applications (0.72.0 b72).

## Ajuste b73

- Botoes da grade Adicionar: rotulo em linha unica com minimumScaleFactor(0.8) e espaco fino de reserva no fim — texto nunca corta e nunca encosta na borda; icones, estilo, grade e mouse over inalterados. Verificado por captura: os dez rotulos completos com folga.
