# Validacao 0.31

16/09/2026. TokenGraph 0.31.0, build 22, branch dev. macOS 27 beta arm64, UID 501.

## Solicitacao original

A implementacao da deteccao estava fraca: nao detectava ferramentas novas, falhava na obtencao dos dados e nao era confiavel. Reconstruir a deteccao e a coleta com maturidade, sem patch pontual.

## Entregue

- Registro unico no ToolID: commandNames, applicationNames e directoryAliases ficaram ao lado de sessionRoots. Adicionar ferramenta nova deixou de exigir edicoes espalhadas em ToolDetection; o scan consome o registro. Teste impede comando ou aplicativo reivindicado por duas ferramentas.
- Deteccao acompanha as recargas: bootstrap e refreshFromDisk rodam a deteccao em paralelo com a leitura. Programa instalado com o app aberto aparece ao clicar Atualizar, sem depender so da abertura nem do botao de Settings.
- Raizes de descoberta: discoveryRoots soma as raizes canonicas de uso as variantes ~/.<alias>, ~/.local/share/<alias> e ~/.config/<alias>. Deteccao e disponibilidade usam discoveryRoots; leitores e stamps continuam em sessionRoots, sem varrer pastas que nao produzem eventos.
- Agentes sem integracao: lista curada de CLIs de agente conhecidos fora do enum (crush, goose, gptme, openhands, sweep, github-copilot-cli). Encontrados no PATH aparecem em Settings como "Encontrados sem integracao", sem criar ferramenta ficticia nem inventar totais.
- Aquisicao tolerante: withSnapshot ganhou timeout parametrizavel e o banco do Devin usa 30 segundos para a copia consistente, apos tentar leitura direta. Teste novo mantem o banco aberto em WAL durante a leitura e confirma os eventos.
- Tests: 262 em 15 suites, incluindo registro sem colisao, variantes XDG sem duplicar, filtro de comandos ja conhecidos no scan de candidatos, refresh atualizando deteccao e banco vivo em WAL.

## Limites

- Atribuicao de tokens continua exigindo leitor por formato; a descoberta de agentes sem integracao e informativa, sem leitura.
- A lista de candidatos e curada no codigo; nao ha varredura generica de nomes arbitrarios.
