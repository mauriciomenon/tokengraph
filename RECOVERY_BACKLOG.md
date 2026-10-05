# Pendencias de recuperacao

## Importacao e persistencia 0.161

- Revisao em tres passagens externas e correcoes confirmadas entregues; primario/backup pessoais schema 2, cinco caches integrais incorporados, seis registros adicionais comprovados. Ver `docs/VALIDACAO_0.161.md` e `docs/EVIDENCIAS_MODELOS_0.161.json`.
- 1.522 representacoes antigas sem prova de consumo adicional permanecem arquivadas com aviso e fora dos totais. Nove sessoes Codex nao equivalentes e aliases Zcode com datas distintas exigem fonte/identidade nova; nao fabricar delta nem apagar evidencias.
- SwiftLint global atual: 574 alertas, 41 erros, exit 2; inclui novos avisos. Corrigir em slice focado, preservando os testes de migracao/concorrencia. Semgrep tem 20 erros/limites de parsing, apesar de zero findings nos trechos analisados.
- Custo inicial da migracao real: 85,41 s/RSS 1.426.604.032 bytes no harness debug; recarga sem reimportacao 0,40 s. GUI amostrada em 410.592 KiB/CPU 0,0%; perfil comparativo controlado e prova de ausencia de vazamentos continuam pendentes.
- Captura de tela e clique final no About bloqueados pelo Mac travado/desbloqueio automatico pausado. AX confirmou 0.161 e botao Fechar; aguardar desbloqueio manual antes de declarar validacao visual completa.
- Backup imediatamente atualizado apos migracao; rotina 24 h permanece. 15 SIGKILL e retomada isolada passaram; falta de energia/hardware e toda combinacao multiprocesso nao certificados. Nenhum novo coletor de ferramentas/alias de schema foi incluido nesta rodada.

## Importacao e persistencia 0.160

- Correcoes da auditoria entregues: historico SQLite, metadata opcional, preferencias estritas, somas verificadas, fila/cancelamento, snapshots consistentes, fallback readonly, custom roots/skills, stamps e reconciliacao parcial. Ver `docs/VALIDACAO_0.160.md`; auditoria original preservada como diagnostico anterior.
- SwiftLint global: 476 alertas na passagem final, incluindo novos alertas de estilo/estrutura. Resultado global falha; separar mudancas de estilo em slice proprio, evitando refatoracao transversal sem beneficio comprovado.
- Perfil controlado de memoria da GUI completa continua pendente. Metadata compacta reduziu RSS do harness de 489,6 para 269,3 MiB na mesma amostra; GUI intermediaria amostrada em 916.896 KiB. Nao afirmar ausencia de regressao ou ausencia de vazamentos a partir do harness.
- Backup SQLite tem intervalo de 24 h; o primario WAL/FULL e atual. Ensaios SIGKILL passaram, sem prova de durabilidade em falta de energia/hardware nem crash multiprocesso simultaneo.
- Dados sem fonte restante e ja descartados pelo cache antigo nao podem ser reconstruidos. Novas colunas/aliases de produtores e identidades compartilhadas exigem contrato e fixtures; requestedModel nao comprova effectiveModel.

## Fontes locais 0.158

- GUI0.158: captura dos graficos empilhados mostrou rotulos 23:00 e 05/10 sobrepostos na extremidade direita do eixo X. Nenhuma view/grafico foi alterado neste slice; comparar baseline e isolar a densidade dos ticks antes de propor patch. Memoria amostrada da GUI completa chegou a 879.536 KiB durante carga e 650.112 KiB em repouso; nao confundir essa medida com RSS 21.889.024 bytes do smoke dos leitores. Perfil comparativo controlado continua pendente.
- Claude Desktop: tres blobs IndexedDB Blink/V8/Snappy foram decodificados integralmente sem IN/OUT/cache comprovados. Replay completo de chaves ativas e tombstones LevelDB permanece pendente; nao afirmar ausencia global.
- MiniMax Agent: local_runtime_token_usage possui schema de consumo, mas nenhuma linha no banco atual e backup examinados. Kimi desktop/CLI tem backend e historicos, mas consumo ainda nao confirmado. Coletores dedicados exigem registros numericos e contrato demonstrado; quota e creditos ficam separados.
- gooeypi: PI/OMP ja possuem consumo local. Atribuicao exclusiva ao desktop exige identidade de sessao confiavel; nao criar categoria somavel que duplique esses backends.
- DSH: assistant/message e stream com usage, headers v0-v4 e cache v5 cobertos. assistant/attempt e futuros schemas precisam evidencia e fixtures. Quando transcript cobre parte do mesmo bucket diario, cache nao fornece identidade suficiente para completar a parcela ausente com seguranca; transcript prevalece.
- Lint global: baseline desta rodada com 187 alertas; primeira passagem final com 179, sem novos pares arquivo/regra. O resultado global continua falhando por alertas preexistentes, sem refatoracao transversal neste slice.
- Validacao desta rodada cobre macOS arm64. Intel, outros sistemas e scanners pesados ficam sem evidencia nesta entrega.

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
- Kimi CLI e Cursor Agent sem contador local reconhecido: uso nao medido. Cursor Agent inclui armazenamento binario com schema nao decodificado. Nao inventar tokens a partir do texto dos transcripts.
- Pi usa as raizes padrao; diretorios externos configurados por variaveis do CLI precisam selecao explicita de fonte no app. Gemini JSONL de versoes mais recentes ainda nao tem leitor dedicado; formato JSON existente corrigido na 0.20.
- Redesenho semantico dos eixos do heatmap depende de proposta visual aprovada. Grade completa preserva a distribuicao temporal atual, inclusive celulas sem intersecao horaria.
- Gravacao, leitura e migracao de settings corrigidas e testadas na 0.160, com arquivo ilegivel protegido e recuperacao explicita.
- SwiftLint continua zerado na 0.26. Semgrep sem achados, com parsing parcial de macros em AggregationHeatmapTests, CodexLoaderTests, SourceSelectionTests e SurfaceLoaderTests; nao contar linhas nao analisadas como verificadas. Testes de permissao exigem usuario sem privilegios de root; foram executados sob UID 501.
- Empacotamento seleciona motor native do SwiftPM com scratch separado por arquitetura em .build/package-ARCH. Esse motor esta depreciado no toolchain atual; migrar para produtos isolados do swiftbuild antes de sua remocao.
- Build release e 227 testes da 0.26 validados em macOS arm64. Intel fora do escopo por pedido do usuario; Windows/Linux nao suportados pela interface SwiftUI atual.
