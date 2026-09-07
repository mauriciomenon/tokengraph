# Validacao 0.20

Rodada de 07/09/2026, versao 0.20.0, build 11, branch dev.

## Solicitacao original

Conferir a contagem de Cursor, Codex, zcode, Hermes, Pi, OMP, OpenCode, Qwen, Kimi, Grok e Cursor Agent; corrigir subcontagem, duplicacao, buffers e releituras. Concluir a conferencia visual dos graficos da rodada anterior.

## Dados e cobertura

Numeros abaixo sao historico reconhecido nas fontes locais e na exportacao Cursor, nao faturamento. O probe foi executado em 07/09/2026; sessoes ativas continuam crescendo. A semana do probe termina no instante da leitura; a interface trava seu proprio intervalo ao aplicar o preset.

| Fonte | Eventos | TOTAL historico | TOTAL na semana do probe |
| --- | ---: | ---: | ---: |
| Codex | 513.360 | 101.163.032.443 | Conferido na interface |
| Cursor | 2.224 | 1.288.659.161 | 386.014.209 |
| Zcode | 7.083 | 1.566.910.634 | 586.939.337 |
| Hermes | 37 | 62.184.567 | 1.047.257 |
| Pi | 919 | 107.072.215 | 12.150.019 |
| OMP | 1.286 | 110.459.476 | 20.548.995 |
| OpenCode | 3.455 | 410.720.830 | 0 |
| Qwen CLI | 451 | 20.589.583 | 1.175.667 |
| Grok CLI | 3 | 1.739.147 | 781.021 |

- Zcode antes lia apenas transcripts: 1.201 eventos / 82.008.340 tokens. Banco e ledger ampliam a cobertura; duas sessoes com banco incompleto exigiram mais 340.724 tokens dos transcripts. Sem ID comum, a maior fonte por sessao prevalece; empate preserva banco. Isso evita somar fontes sobrepostas, mas nao garante uniao exata de chamadas complementares.
- Hermes inclui consumo principal e auxiliar. As 19 sessoes fornecem agregados; data e encerramento ou inicio quando ausente (5 sessoes). Distribuicao diaria nao representa os horarios individuais de chamadas.
- Codex inclui 243 arquivos arquivados alem de 1.059 ativos, sem IDs de sessao repetidos na amostra. LAST explicitamente zero apos rollback nao vira consumo ficticio. Corpos `response_item` e `compacted` sao descartados durante streaming, sem perder os contadores seguintes.
- Qwen contabiliza o cliente, inclusive modelos de outros provedores; assinatura Qwen nao e requisito para esses registros. API e chat duplicavam 12 chamadas na semana, somando 1.175.667 tokens extras. API agora prevalece por sessao; cobertura parcial invalida gera erro explicito, preservando cache anterior.
- Kimi CLI e Cursor Agent: nenhum contador local reconhecido. Isso significa uso nao medido, nao consumo zero. O modelo `kimi-k3-max` aparece via Cursor, com 116.850.773 tokens na semana auditada; nome do modelo nao identifica o cliente utilizado.
- Grok usa total por prompt concluido, incluindo subagentes, sem criar timestamps de chamadas internas.
- OpenCode inclui bancos adicionais, deduplica IDs e incorpora raciocinio separado no OUT. Diferenca residual de 70 tokens entre componentes e TOTAL explicito foi preservada conforme a fonte.
- Cursor continua com 138 registros sem contadores, fora dos totais contabilizados; nenhuma estimativa adicionada. Pi e OMP mantiveram os totais conferidos.
- Datas numericas absurdas sao rejeitadas antes dos calendarios; `null` em TOTAL deriva dos componentes quando o schema admite ausencia. Zero explicito continua zero.

## Cache e desempenho

- Cache v7 mantem um vetor de eventos e intervalos por arquivo Codex. Cache carregado uma vez por execucao; atualizacao normal reutiliza arquivos inalterados. Fontes SQLite ainda sao relidas por banco alterado.
- Botao Atualizar consulta Cursor e fontes locais alteradas. Menu Reler todas as fontes forca reconstrucao. Inicializacao respeita TTL Cursor de 300 segundos.
- Falhas preservam eventos e stamps anteriores; Cursor nao renova TTL ao falhar. Falha Codex exige nova leitura antes de remover o aviso. Indices invalidos ou de outra versao sao reconstruidos.
- Probe Codex: leitura completa de 1.302 arquivos em 23,64 s; atualizacao seguinte em 54 ms, relendo quatro arquivos e reutilizando 1.298. Verificacao de 1.723 metadados levou 465 ms, fora dos 54 ms.
- Probe das fontes principais: 31,99 s; RSS maximo 389.021.696 bytes e footprint maximo 376.243.304 bytes. Nao e medicao da interface nem prova de ausencia de vazamento.
- JSONL usa blocos de 256 KiB e limite de 16 MiB por registro relevante. Registro relevante maior, UTF-8 invalido ou arquivo alterado durante leitura gera erro, sem publicar resultado parcial como completo.

## Referencias de formato

Semantica de contadores conferida no [protocolo Codex](https://github.com/openai/codex/blob/main/codex-rs/protocol/src/protocol.rs), no [getUsage do OpenCode](https://github.com/anomalyco/opencode/blob/dev/packages/opencode/src/session/session.ts) e nos [metadados de uso Gemini](https://ai.google.dev/api/generate-content#UsageMetadata). Formatos locais de zcode, Hermes, Qwen e Grok foram comparados com bancos, transcripts e codigo das instalacoes locais.

Exportacoes, credenciais, historicos privados e probes com acesso a dados pessoais nao fazem parte do commit.

## Status por pedido

| Pedido | Status | Resultado |
| --- | --- | --- |
| Subcontagem zcode/Hermes e historico Codex | Entregue com limites de fonte | Banco, ledger e arquivos arquivados importados; limites de reconciliacao e horario informados |
| Qwen/Grok e uso de modelos Kimi | Entregue | Fontes diferenciadas de provedores; duplicacao Qwen removida; Grok por prompt |
| Cursor, Pi e OMP | Entregue | Totais auditados e preservados; cobertura ausente do Cursor explicitada |
| OpenCode | Entregue para formatos locais auditados | Bancos adicionais, mensagens e fallback por sessao, com deduplicacao e WAL |
| Kimi CLI e Cursor Agent | Parcial | Ausencia de medicao informada; armazenamento binario sem schema nao decodificado |
| Buffer e releituras | Entregue | Streaming limitado, Codex incremental, cache unico em memoria, falhas e retries testados |
| Graficos | Entregue | Heatmap estreito, Log, acumulado e barras de modelos inspecionados na interface |
| Memoria e portabilidade | Parcial | Medicoes locais e bundle universal; perfil de longa duracao e execucao Intel pendentes; GUI Windows/Linux nao portada |

Nenhum pedido foi ignorado. Os limites de fonte nao foram preenchidos com estimativas.

## Validacao local e revisoes

- 201 testes passaram em 12 suites; depois, 21 testes focados passaram apos ajuste de fechamento de handles nas fixtures.
- Regressao cobre arquivo gigante, UTF-8, rollback Codex, cache por arquivo, rebase de indices, falha seguida de nova tentativa, migracao de versao, cobertura parcial Qwen, NULL/zero, WAL, datas invalidas e mensagens Gemini sem ID na mesma data.
- Builds release arm64 e x86_64; bundle universal confirmado por lipo, assinatura ad hoc verificada e minimo macOS 14 em ambas as arquiteturas. Empacotamento usa scratch separado por arquitetura em .build/package-ARCH, sem compartilhar cache de build com os testes.
- ShellCheck e git diff --check passaram.
- Semgrep: 109 regras, 38 arquivos, zero achados; parsing de aproximadamente 96,2%, limitado por macros Swift de testes.
- Gitleaks no diff preparado, TruffleHog e detect-secrets nos fontes/testes/scripts/documentacao: zero achados. Nao implica garantia absoluta de ausencia de vulnerabilidades.
- SwiftLint executado, com divida remanescente de estilo, tamanho e complexidade. Verificacao nao limpa; sem refatoracao transversal para apagar avisos.
- Ferramentas Python, Java, QML e PowerShell nao se aplicam aos arquivos Swift/Shell alterados; nao foram contabilizadas como executadas. Utilitarios auxiliares Python usaram uv.
- Quatro revisores independentes examinaram fontes, contagem, cache e integracao. Achados reproduzidos corrigidos: falha Codex sem revalidacao, cobertura Qwen parcial, TOTAL NULL e datas absurdas.
- CodeRabbit concluiu com 12 apontamentos. Ajustes aplicaveis de dados, fixtures, limpeza de handles e documentacao corrigidos. Timestamp sem ID Gemini substituido por indice estavel; aviso sem data preservado. Teste de data zcode ja existia na suite dedicada. Fallback de statuses sugerido nao foi adicionado: o engine ja completa statuses antes de retornar. Sugestao de ignorar arquivo desaparecido nao foi aplicada: falha de metadados preserva o snapshot e pede nova leitura, sem confundir inacessibilidade com remocao.

## Evidencia visual e desempenho da interface

Interface nativa 0.20 inspecionada por capturas: heatmap em janela estreita com celulas fixas e seis faixas horarias; barras Log com dominio positivo; acumulado discreto; modelos em barras compactas com percentual sobre TOTAL e cobertura de Outros. Escala Log restaurada ao estado anterior apos teste.

Capturas locais, sem adicionar dados privados ao repositorio:

- `/tmp/tokengraph-020-heatmap.png`
- `/tmp/tokengraph-020-log.png`
- `/tmp/tokengraph-020-modelos.png`
- `/tmp/tokengraph-020-refresh.png`

Na primeira carga, a interface mostrou Codex 791,2M, zcode 586,9M e Cursor 386,0M no periodo semanal encerrado as 00:36. Ao atualizar as 11:33, o inicio do periodo tambem avancou: Codex 773,7M e Cursor 364,6M. Isso nao e comparacao do mesmo intervalo.

A carga completa marcou 28,6 s; o botao Atualizar marcou 3,5 s com consulta Cursor e gravacao do cache. O probe do engine confirmou 4,46 s e 3,48 s em duas atualizacoes, com aproximadamente 0,73 s por serializacao e gravacao de duas copias. Decodificacao inicial do cache: 0,72 s. Tempos internos do engine nao incluem encerramento do processo auxiliar.

CPU em repouso: 0% na amostra. Footprint da interface: 331,3 MiB, pico de 1,2 GiB. O pico ainda exige perfil instrumentado; vetor completo e JSON persistido continuam contribuindo para o uso de memoria. Nao ha alegacao de ausencia absoluta de bugs ou vazamentos.

## Proxima atividade

Perfil de memoria de longa duracao e reducao do pico de serializacao, seguido de fontes configuraveis e formatos sem schema reconhecido, conforme RECOVERY_BACKLOG.md. Essas pendencias nao alteram os totais explicitamente medidos acima.
