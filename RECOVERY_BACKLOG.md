# Pendencias de recuperacao

- Reviews 0.29: alertas estruturais Qlty (SidebarView, AxisAggregation, HermesLoader, JSONSupport), API/cache modelGrandTotal sem consumidores no app e organizacao de AggregationSettingsTests ficam para avaliacao focada. Nao justificam refatoracao transversal sem beneficio demonstrado.
- Avaliacao Qlty: priorizar cobertura de saldo parcial, excesso e agregados orfaos no Hermes, e de ticks na volta do horario de verao. A complexidade nesses fluxos aumenta o risco de manutencao, mas nao demonstrou defeito ou gargalo. Sidebar e JSONSupport nao precisam ser divididos apenas para reduzir a pontuacao. Avaliacao por leitura de codigo e testes existentes.
- Integracoes: Bito staging habilitado, revisao efetiva ainda nao comprovada; Sourcery privado e CodeRabbit detalhado dependem do plano. Revisar controle do Qodo Fixer, que criou/fechou PR #2 automaticamente. Nao aplicar patch integral: altera contratos e pode introduzir crash. Qlty com acesso corrigido e resultados publicados.

- Revisao completa preparatoria 0.28 concluida; os dois caminhos de falha confirmados foram corrigidos. Sugestoes nao bloqueantes de reutilizacao de DateFormatter e centralizacao do caminho Cursor ficam para avaliacao focada, com evidencia de custo/risco antes de refatorar. Alertas de estilo e estados nao alcancaveis foram triados no relatorio 0.28.

- Validacao visual 0.23 encerrada na 0.24 por renderizacao nativa das views nas larguras minima/larga, incluindo caminhos longos e seletor expandido. Arraste real de janela continua sem evidencia por limitacao da automacao; nao foi contado como aprovado. Ver docs/VALIDACAO_0.24.md.

- Perfil de memoria executado na 0.25: 1.000 ciclos de agregacao com 500 mil eventos e amostragem do app. Cache de largura do heatmap corrigido. leaks ainda aponta ciclos NSXPCConnection/AppKit no macOS 27 beta: 35.872 bytes na abertura e 48.592 apos interacoes. Restricoes do processo limitam inspecao; nao afirmar ausencia de vazamentos nem atribuir todos ao app. Confirmacao em macOS estavel depende de ambiente disponivel; nao remover acessibilidade para esconder o achado. Ver docs/VALIDACAO_0.25.md.

- Deteccao de instalacao 0.22 cobre executaveis e aplicativos nos locais conhecidos. Extensoes de editores, comandos com outros nomes e diretorios externos precisam cobertura dedicada; ausencia no inventario nao prova desinstalacao. Historicos continuam disponiveis no segundo nivel.
- Omissao de ZCode.app, OpenCode.app, Devin.app e MiniMax Code.app corrigida na 0.27, com zcode validado visualmente. Correspondencias de outros bundles com CLIs e historicos precisam evidencia de identidade; instaladores e atalhos nao devem ser tratados como programa instalado sem validar o destino.

- Pico de persistencia reduzido na 0.21 com plist binario e agregacoes sem vetores temporarios; evidencias em docs/VALIDACAO_0.21.md. Ensaio repetido executado na 0.25; limite de inspecao dos ciclos do sistema descrito acima. Primeira leitura do JSON legado ainda tem custo elevado; arquivos antigos permanecem como alternativa e ocupam disco.
- Fontes locais alem do Codex reutilizam cache por ferramenta; um banco SQLite alterado ainda exige sua releitura. Inicializacao precisa decodificar o snapshot persistido uma vez.
- Zcode sem IDs comuns usa maior TOTAL por sessao, informando divergencias. Uniao exata de fontes complementares exige identidade confiavel fornecida pelo produtor.
- Hermes e Grok possuem agregados por sessao/prompt, sem horarios de chamadas individuais. Nao inferir distribuicao diaria ausente na fonte.
- Kimi CLI e Cursor Agent sem contador local reconhecido: uso nao medido. Cursor Agent inclui armazenamento binario com schema nao decodificado. Nao inventar tokens a partir do texto dos transcripts.
- Pi usa as raizes padrao; diretorios externos configurados por variaveis do CLI precisam selecao explicita de fonte no app. Gemini JSONL de versoes mais recentes ainda nao tem leitor dedicado; formato JSON existente corrigido na 0.20.
- Redesenho semantico dos eixos do heatmap depende de proposta visual aprovada. Grade completa preserva a distribuicao temporal atual, inclusive celulas sem intersecao horaria.
- Gravacao de settings corrigida e testada. Falhas de leitura/migracao ainda precisam tratamento explicito em rodada especifica.
- SwiftLint continua zerado na 0.26. Semgrep sem achados, com parsing parcial de macros em AggregationHeatmapTests, CodexLoaderTests, SourceSelectionTests e SurfaceLoaderTests; nao contar linhas nao analisadas como verificadas. Testes de permissao exigem usuario sem privilegios de root; foram executados sob UID 501.
- Empacotamento seleciona motor native do SwiftPM com scratch separado por arquitetura em .build/package-ARCH. Esse motor esta depreciado no toolchain atual; migrar para produtos isolados do swiftbuild antes de sua remocao.
- Build release e 227 testes da 0.26 validados em macOS arm64. Intel fora do escopo por pedido do usuario; Windows/Linux nao suportados pela interface SwiftUI atual.
