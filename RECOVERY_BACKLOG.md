# Pendencias de recuperacao

- Acumulado por modelo: grafico novo (`ChartKind`), ainda nao feito.
- Leituras completas que restam por recarga: OpenCode (2,5 a 3 s), Claude (cerca de 2 s), Zcode (3,7 s) e Cursor (3,7 s, vem da API).
- Codex: a copia do historico do pai segue a janela de 1 s. Uma copia futura maior que 1 s passaria sem sinal; `Scripts/codex_replay_window.py` repete a medicao nas sessoes reais.
- Devin: leitura completa de seguranca a cada 24 h; a edicao de linha antiga e detectada a cada recarga pela impressao digital do conteudo.
- Eixo e rotulos de barra: nenhuma pendencia aberta.

- Reviews 0.29: alertas estruturais Qlty (SidebarView, AxisAggregation, HermesLoader, JSONSupport), API/cache modelGrandTotal sem consumidores no app e organizacao de AggregationSettingsTests ficam para avaliacao focada. Nao justificam refatoracao transversal sem beneficio demonstrado.
- Avaliacao Qlty: priorizar cobertura de saldo parcial, excesso e agregados orfaos no Hermes, e de ticks na volta do horario de verao. A complexidade nesses fluxos aumenta o risco de manutencao, mas nao demonstrou defeito ou gargalo. Sidebar e JSONSupport nao precisam ser divididos apenas para reduzir a pontuacao. Avaliacao por leitura de codigo e testes existentes.
- Integracoes: Bito staging habilitado, revisao efetiva ainda nao comprovada; Sourcery privado e CodeRabbit detalhado dependem do plano. Revisar controle do Qodo Fixer, que criou/fechou PR #2 automaticamente. Nao aplicar patch integral: altera contratos e pode introduzir crash. Qlty com acesso corrigido e resultados publicados.

- Revisao completa preparatoria 0.28 concluida; os dois caminhos de falha confirmados foram corrigidos. Sugestoes nao bloqueantes de reutilizacao de DateFormatter e centralizacao do caminho Cursor ficam para avaliacao focada, com evidencia de custo/risco antes de refatorar. Alertas de estilo e estados nao alcancaveis foram triados no relatorio 0.28.

- Validacao visual 0.23 encerrada na 0.24 por renderizacao nativa das views nas larguras minima/larga, incluindo caminhos longos e seletor expandido. Arraste real de janela continua sem evidencia por limitacao da automacao; nao foi contado como aprovado.

- Perfil de memoria executado na 0.25: 1.000 ciclos de agregacao com 500 mil eventos e amostragem do app. Cache de largura do heatmap corrigido. leaks ainda aponta ciclos NSXPCConnection/AppKit no macOS 27 beta: 35.872 bytes na abertura e 48.592 apos interacoes. Restricoes do processo limitam inspecao; nao afirmar ausencia de vazamentos nem atribuir todos ao app. Confirmacao em macOS estavel depende de ambiente disponivel; nao remover acessibilidade para esconder o achado.

- Deteccao de instalacao 0.22 cobre executaveis e aplicativos nos locais conhecidos. Extensoes de editores, comandos com outros nomes e diretorios externos precisam cobertura dedicada; ausencia no inventario nao prova desinstalacao. Historicos continuam disponiveis no segundo nivel.
- Omissao de ZCode.app, OpenCode.app, Devin.app e MiniMax Code.app corrigida na 0.27, com zcode validado visualmente. Correspondencias de outros bundles com CLIs e historicos precisam evidencia de identidade; instaladores e atalhos nao devem ser tratados como programa instalado sem validar o destino.

- Pico de persistencia reduzido na 0.21 com plist binario e agregacoes sem vetores temporarios; evidencias documentadas na rodada. Ensaio repetido executado na 0.25; limite de inspecao dos ciclos do sistema descrito acima. Primeira leitura do JSON legado ainda tem custo elevado; arquivos antigos permanecem como alternativa e ocupam disco.
- Fontes locais alem do Codex reutilizam cache por ferramenta; um banco SQLite alterado ainda exige sua releitura. Inicializacao precisa decodificar o snapshot persistido uma vez.
- Zcode sem IDs comuns usa maior TOTAL por sessao, informando divergencias. Uniao exata de fontes complementares exige identidade confiavel fornecida pelo produtor.
- Hermes e Grok possuem agregados por sessao/prompt, sem horarios de chamadas individuais. Nao inferir distribuicao diaria ausente na fonte.
- CodeWhale grava o uso so em sessoes interativas, ao fechar a sessao (cerca de 1 min depois), e so o TOTAL por sessao: sem IN/OUT nem horario por chamada. `codewhale exec` (com ou sem `--auto`) nao grava nada em disco; esse uso nao e medido. O registro fica na data da ultima atualizacao da sessao.
- Skills: o Cursor Agent nao grava horario nem modelo por chamada (vale o inicio da conversa, modelo vazio); o Antigravity nao grava modelo por passo; CC Mirror, CodeWhale, Qwen, Gemini, Kimi, Freebuff e WorkBuddy nao registram uso de skill no disco. Skills digitadas como comando de barra no Claude Code nao sao contadas (nenhuma no historico atual). Skill injetada por hook so conta quando o texto do hook cita o nome ("full content of ... skill") ou tem marca conhecida (`injectionMarkers`, hoje so o ponytail); no Zcode a injecao so aparece no rollout de 46 GB e no Cursor nas transcricoes; os dois entram so pela Leitura completa de skills (Ajustes > Deteccao). Sessoes do Copilot abertas pelo autopilot nao gravam consumo local, entao nao aparecem na origem.
- Kimi CLI e Cursor Agent sem contador local reconhecido: uso nao medido. Cursor Agent inclui armazenamento binario com schema nao decodificado. Nao inventar tokens a partir do texto dos transcripts.
- Pi usa as raizes padrao; diretorios externos configurados por variaveis do CLI precisam selecao explicita de fonte no app. Gemini JSONL de versoes mais recentes ainda nao tem leitor dedicado; formato JSON existente corrigido na 0.20.
- Redesenho semantico dos eixos do heatmap depende de proposta visual aprovada. Grade completa preserva a distribuicao temporal atual, inclusive celulas sem intersecao horaria.
- Gravacao de settings corrigida e testada. Falhas de leitura/migracao ainda precisam tratamento explicito em rodada especifica.
- SwiftLint continua zerado na 0.26. Semgrep sem achados, com parsing parcial de macros em AggregationHeatmapTests, CodexLoaderTests, SourceSelectionTests e SurfaceLoaderTests; nao contar linhas nao analisadas como verificadas. Testes de permissao exigem usuario sem privilegios de root; foram executados sob UID 501.
- Empacotamento seleciona motor native do SwiftPM com scratch separado por arquitetura em .build/package-ARCH. Esse motor esta depreciado no toolchain atual; migrar para produtos isolados do swiftbuild antes de sua remocao.
- Build release e 227 testes da 0.26 validados em macOS arm64. Intel fora do escopo por pedido do usuario; Windows/Linux nao suportados pela interface SwiftUI atual.

## Pendencias da importacao 0.161 a 0.177

Nao apagar registros incertos nem atribuir versao ou horario sem evidencia. Cada item comeca por um caso reproduzivel: fonte, SQLite, agregacao e GUI, com teste focado.

| ID | Pendencia | Proxima verificacao |
| --- | --- | --- |
| P01 | 175 registros Devin (TOTAL 21.840.364) sem identidade ou horario proprio | Exigir evidencia individual; nao redistribuir. |
| P24 | 58 eventos DeepSeek Flash em 10/09 e um alias sem versao unica provada (TOTAL 14.515.584) | Falta hora da troca e prova da rota na epoca. |
| P26 | Diario DSH cuja fonte foi removida | Criar fixture sem fonte antes de decidir patch; reimportacao ja corrige quando a fonte existe. |
| P02 | 103 requests Zcode ausentes e reconciliacoes Codex antigas | Confrontar fonte individual e SQLite antes de mudar soma. |
| P06 | DSH: tentativas, variantes de schema e cobertura diaria ambigua | Fixtures por variante. |
| P21/P05 | Pi/OpenCodex e gooeypi: camadas cliente e gateway | Falta identidade compartilhada para deduplicar. |
| P03/P04/P14 | Claude Desktop LevelDB, Kimi Desktop/CLI, MiniMax Agent, PISource, Gemini JSONL, Cursor Agent binario | Shell Electron ou tabela vazia nao prova ausencia de consumo. |
| P09/P10/P13/P15 | Desempenho e concorrencia da importacao | Sem repro propria; medir em Release. |
| P25/P20 | About durante a carga e redimensionamento real da janela | Sem causa isolada. |
| P12 | Empacotamento usa o motor native do SwiftPM (depreciado) | Migrar em mudanca separada. |
