# Validacao 0.21

Rodada de 07/09/2026, versao 0.21.0, build 12, branch dev.

## Solicitacao original e entrega

Investigar o pico de memoria e deixar o codigo limpo e facil de manter. Plano aprovado explicitamente antes das edicoes.

- Entregue: causa isolada na serializacao JSON do snapshot e copias temporarias nas agregacoes; persistencia binaria e limpeza pontual implementadas.
- Entregue: preservacao integral de eventos, metadados, falhas, filtros e contagem validada em testes e amostra real.
- Parcial: perfil prolongado de alocacoes/vazamentos e execucao Intel. Medicoes abaixo sao amostras locais; nao demonstram ausencia absoluta de vazamentos.
- Nenhum pedido ignorado. GUI Windows/Linux nao foi portada; produto continua macOS SwiftUI.

## Mudancas e impacto

- Persistence.swift: usage-cache.plist binario do Foundation, com os mesmos tipos Codable e schema v7. Duas copias binarias precedem duas JSON antigas. Erros de leitura sao registrados; versoes incompativeis sao recusadas. Gravacao atomica e propagacao de falha de qualquer destino preservadas.
- Arquivos JSON antigos nao sao apagados; entram no tamanho de cache exibido. Na primeira migracao, sua decodificacao ainda custa memoria. Settings, historicos de origem e contadores nao mudaram.
- UsageStore.swift: vetor original compartilhado quando nenhuma ferramenta esta desabilitada. Filtro ativo so e invalidado por eventos ou disabledTools; periodo/selecao continuam invalidando agregacoes.
- Aggregation.swift: predicado unico, iteracao preguicosa nos percursos unicos, totais em uma passagem e busca do primeiro evento sem ordenar. Insights materializa uma vez porque reutiliza o filtro em tres percursos. API publica filtered conserva array.
- Testes de persistencia, agregacao e refresh ampliados; version.env e documentacao atualizados. Backup de version.env feito antes da mudanca. Nenhuma dependencia nova, leitor de fonte ou interface redesenhada.

## Probes reproduziveis e comparacao

Builds Swift otimizados, Foundation nativo e tempo monotonicamente medido. Cache estavel de 528.937 eventos, copiado antes do ensaio; probes e dados privados ficam em /tmp.

| Operacao | JSON anterior | Binario |
| --- | ---: | ---: |
| Leitura real: pico RSS | 525,3 MiB | 149,7 MiB |
| Leitura real: tempo | 0,76 s | 1,41 s |
| Gravacao sintetica: pico RSS, 530.000 eventos | 639,1 MiB | 282,6 MiB |
| Gravacao sintetica: tempo | 0,83 s | 1,33 s |
| Tamanho sintetico | 65.278.412 bytes | 33.390.603 bytes |

Reducao de aproximadamente 71% no RSS de leitura real e 56% no pico de gravacao sintetica. Codec binario tem custo de CPU maior nesses ensaios; escolhido pela reducao de memoria sem formato customizado. Alternativa com colunas paralelas foi medida e descartada por exigir schema/mapeamento adicional.

Conversao real confirmou igualdade de todos os eventos e de version, savedAt, cursorSavedAt, stamps, fileRanges, statuses e failedTools. O processo de conversao e verificacao atingiu 713,8 MiB de RSS: migracao nao equivale a leitura binaria normal.

Ensaio de agregacoes: 20 repeticoes de totais, insights, buckets e corte inicial sobre a mesma amostra semanal. Codigo anterior: 0,60 s; primeira proposta: 0,99 s; final: 0,52 s. Checksum identico, 131608241160. CodeRabbit identificou repeticao do filtro nos insights; ensaio confirmou e ajuste manteve materializacao apenas nesse caso. Tempos sao amostras, nao garantia de ganho para todo intervalo.

## Interface e memoria

Footprint medido pelo vmmap, distinto de RSS dos probes. Referencia 0.20: 331,3 MiB em repouso e pico de 1,2 GiB. Sessoes locais seguem crescendo e janelas foram redimensionadas; comparacao da GUI nao e ensaio controlado sobre bytes identicos.

- Primeira abertura 0.21 com JSON legado: footprint 310,2 MiB, pico 711,0 MiB; leitura incremental exibida 2,0 s.
- Reabertura com binario: footprint 250,9 MiB, pico 546,1 MiB.
- Primeira releitura completa: 29,9 s; footprint amostrado 626,7 MiB, pico 633,9 MiB.
- Segunda releitura completa: 31,4 s; footprint posterior 507,4 MiB, pico 693,3 MiB. Medicoes anteriores ao ajuste final dos insights.
- Bundle final, apos ajuste dos insights: reabertura com footprint 266,8 MiB e pico 572,2 MiB. Releitura completa em 29,5 s, footprint posterior 344,8 MiB, mesmo pico de 572,2 MiB e CPU em repouso de 0% na amostra. Variacao de memoria apos refresh permanece; essas repeticoes nao bastam para diagnosticar vazamento.

Graficos e totais renderizados apos as cargas: heatmap com seis linhas, linha temporal, acumulado, barras por ferramenta e modelos. Semana continua padrao; ampliacao da janela preserva celulas fixas. Fontes com cobertura limitada continuam exibindo avisos.

Capturas locais: /tmp/tokengraph-021-migracao.png, /tmp/tokengraph-021-releitura.png, /tmp/tokengraph-021-modelos.png e /tmp/tokengraph-021-final.png. Dados de uso e capturas nao entram no commit.

## Validacao local

- 207 testes passaram em 12 suites, incluindo nova execucao apos ajuste dos insights.
- Regressao cobre limites inclusivos, eventos fora de ordem, zero/um/dois eventos, mudanca de periodo/selecao/ferramenta, compartilhamento de armazenamento, refresh pelo cache, JSON legado, binario corrompido, copia alternativa, Int.max, datas fracionarias e metadados completos.
- Builds release arm64 e x86_64; lipo confirmou ambas as arquiteturas, assinatura ad hoc verificada e minimo macOS 14.
- Semgrep: 109 regras, 38 arquivos, zero achados; parsing de aproximadamente 96,1%, limitado pelas macros de testes.
- Gitleaks no diff preparado, TruffleHog e detect-secrets em Sources/Tests/Scripts: zero achados. ShellCheck e git diff --check passaram.
- SwiftLint executado com Xcode explicito apos falha de localizacao do SourceKit no ambiente padrao. Verificacao nao limpa: divida preexistente de tamanho de arquivo/tipo, estilo e complexidade continua registrada.
- Ferramentas Python, Java, QML e PowerShell nao se aplicam aos arquivos Swift alterados; nao foram contabilizadas como executadas.
- Revisao independente de cache/agregacoes e CodeRabbit concluidas; unico apontamento do CodeRabbit confirmado e corrigido com medicao.

## Proxima atividade

Perfil prolongado de memoria/alocacoes durante varias atualizacoes e periodos, depois pendencias de fontes em RECOVERY_BACKLOG.md. Sem alegacao de confianca absoluta ou de ausencia de bugs.
