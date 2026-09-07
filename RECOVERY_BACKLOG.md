# Pendencias de recuperacao

- Validacao visual 0.23: configuracoes e paineis capturados com novo layout, mas redimensionamento pela automacao retornou noWindowsAvailable/timeout ou nao mudou a largura. Revalidar a largura minima, incluindo caminhos longos e seletor expandido. Sample do app durante o incidente mostrou thread principal em espera de eventos e CPU 0%; isso nao determina sozinho a causa da falha de automacao.

- Perfil 0.22: Instruments Allocations falhou ao anexar; trace sem coleta nao vale como validacao. leaks apontou 19.936 bytes na abertura e 31.984 apos interacoes. Ensaio separado com MallocStackLogging localizou ciclos NSXPCConnection em AppIntents/LinkServices e NSAccessibilityCustomAction em NSToolbarItemViewer do AppKit, no macOS 27 beta. Reproduzir em macOS estavel e medir sessao prolongada; nao remover acessibilidade nem ocultar achados. Footprint apos releitura completa: 361,8 MiB, pico 552,8 MiB; amostras nao provam ausencia de outros vazamentos.
- Deteccao de instalacao 0.22 cobre executaveis e aplicativos nos locais conhecidos. Extensoes de editores, comandos com outros nomes e diretorios externos precisam cobertura dedicada; ausencia no inventario nao prova desinstalacao. Historicos continuam disponiveis no segundo nivel.

- Pico de persistencia reduzido na 0.21 com plist binario e agregacoes sem vetores temporarios; evidencias em docs/VALIDACAO_0.21.md. Perfil prolongado de alocacoes/vazamentos continua pendente. Primeira leitura do JSON legado ainda tem custo elevado; arquivos antigos permanecem como alternativa e ocupam disco.
- Fontes locais alem do Codex reutilizam cache por ferramenta; um banco SQLite alterado ainda exige sua releitura. Inicializacao precisa decodificar o snapshot persistido uma vez.
- Zcode sem IDs comuns usa maior TOTAL por sessao, informando divergencias. Uniao exata de fontes complementares exige identidade confiavel fornecida pelo produtor.
- Hermes e Grok possuem agregados por sessao/prompt, sem horarios de chamadas individuais. Nao inferir distribuicao diaria ausente na fonte.
- Kimi CLI e Cursor Agent sem contador local reconhecido: uso nao medido. Cursor Agent inclui armazenamento binario com schema nao decodificado. Nao inventar tokens a partir do texto dos transcripts.
- Pi usa as raizes padrao; diretorios externos configurados por variaveis do CLI precisam selecao explicita de fonte no app. Gemini JSONL de versoes mais recentes ainda nao tem leitor dedicado; formato JSON existente corrigido na 0.20.
- Redesenho semantico dos eixos do heatmap depende de proposta visual aprovada. Grade completa preserva a distribuicao temporal atual, inclusive celulas sem intersecao horaria.
- Gravacao de settings corrigida e testada. Falhas de leitura/migracao ainda precisam tratamento explicito em rodada especifica.
- SwiftLint tem divida de estilo, incluindo tamanho de arquivos/testes e complexidade; nao esta limpo. Semgrep teve parsing parcial das macros de testes.
- Empacotamento seleciona motor native do SwiftPM com scratch separado por arquitetura em .build/package-ARCH. Esse motor esta depreciado no toolchain atual; migrar para produtos isolados do swiftbuild antes de sua remocao.
- Execucao validada em macOS arm64; build x86_64 verificado, execucao Intel pendente. Windows/Linux nao suportados pela interface SwiftUI atual.
