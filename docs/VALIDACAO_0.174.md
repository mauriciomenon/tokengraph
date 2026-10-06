# Rotulos dos graficos verticais 0.174

Continuacao do pedido: corrigir a sobreposicao observada apos separar as versoes DeepSeek, mantendo dados, pinos, selecao e SQLite.

| Item | Antes | Depois | Estado |
| --- | --- | --- | --- |
| Eixo por modelo | Nomes de 14 modelos se sobrepunham | Prevencao nativa de colisao, com ancoras nomeadas nas extremidades | Entregue nas larguras observadas |
| Eixo por ferramenta | Mesmo padrao automatico vulneravel | Mesma regra de colisao e ancoras | Entregue nas larguras observadas |
| Legenda PNG | HStack comprimia os nomes em varias linhas estreitas | WrapLayout existente quebra a legenda em linhas completas | Entregue nos renders |
| Legenda GUI | Rolagem horizontal | Mesma rolagem e nomes completos | Conservada |
| Consumo e versoes | Valores calculados pelo Core 0.173 | Os mesmos 18 arquivos fonte/teste e os mesmos 14 valores sinteticos | Conservados |
| Persistencia | SQLite schema 2 / snapshot 18 | Sem alteracao de banco, leitores ou resolucao DeepSeek neste slice | Conservada |

A regra nativa greedy omite apenas textos do eixo que colidiriam com outros. Todas as barras, valores, nomes acessiveis e itens da legenda continuam presentes. Nao encurta Flash 4.0/4.1 para um alias generico. A legenda de exportacao usa o WrapLayout ja existente; nao foram criados estados de geometria, helpers de negocio ou calculos adicionais. A ancora usa topLeading/topTrailing/top, sem UnitPoint customizado. API conferida no SDK instalado e na [documentacao da Apple](https://developer.apple.com/documentation/charts/axisvaluelabelcollisionresolution).

## Validacao focada

Seis testes existentes em duas suites passaram em 0.007 s. Comando: `swift test --filter 'barrasAgrupadasComLayoutManualDoGrupo|DeepSeekModelTests'`. Verificam politica de barras/eixo Y e invariantes DeepSeek de versao, consumo, metadados, pinos, selecao e Undo. Strict SwiftLint de VerticalCharts.swift e diff check passaram. Sem novos testes que espelham o patch, suite completa ou scanners pesados.

O probe sintetico compilou e renderizou as views reais VerticalModelBarChart/VerticalToolBarChart com isExport=true, 14 modelos/ferramentas, nas larguras 560 e 1100 pontos. Baseline e render final tem exatamente os mesmos 14 nomes/valores. A primeira correcao revelou o ultimo nome saindo da borda; ancoras nas extremidades corrigiram esse caso e os quatro renders foram repetidos. O eixo pode mostrar menos nomes para evitar colisao; legenda completa e acessibilidade preservam identificacao.

Erros intermediarios nao contaram como sucesso: caminho de busca do modulo do app ausente no primeiro compile, enum de ferramenta incorreto na fixture e flag SwiftLint --path nao suportada. Corrigidos usando caminhos/flags reais. Logs e fixture estao no JSON.

Antes, 1100 pontos:

![Nomes sobrepostos no eixo](EVIDENCIA_VERTICAL_0.174_baseline_1100.png)

Depois, 1100 pontos:

![Eixo sem sobreposicao e legenda completa](EVIDENCIA_VERTICAL_0.174_final_1100.png)

Depois, 560 pontos:

![Legenda em linhas na largura menor](EVIDENCIA_VERTICAL_0.174_final_560.png)

Esses renders verificam charts/export, nao todos os controles de uma janela estreita. A captura da GUI real confirma o painel denso sem nomes sobrepostos, 14 nomes/valores acessiveis, quatro grupos DeepSeek separados e legenda com rolagem. Dados pessoais ficaram em /tmp/tg-174-native-dense-private.png e nao foram versionados/enviados ao revisor.

## Banco e app instalado

SQLite readonly, transacao consistente: 5.216 linhas DeepSeek antigas e 17 campos basicos identicos ao baseline, SHA256 `93453e49561847f3d7cabd790024a9811b4ed1014acef95d7e1316230f48f048`. Cinco snapshots e cinco contents BLOB legados identicos. Archive com 718.174 linhas apos importacao normal; manifesto 65.434 = SQL 65.434, schema 2/snapshot 18, failedTools vazio, quick_check OK. Nao houve escrita manual em dados ou preferencias.

No periodo 06/09/2026 16:16:09.673421 a 06/10/2026 no mesmo horario UTC-3, V4.1 Flash 1.417.422.908, V4.0 Flash 57.108.574, V4.0 Pro 55.505.153 e transicao 14.443.427 coincidem com SQL. Outros totais cresceram durante importacao normal; nao sao usados como prova de igualdade antes/depois do desenho. Undo restaurou Hoje e todas as preferencias semanticamente, incluindo os Sets do inventario. Posicao de rolagem inicial restaurada pela GUI.

Build release completou em 9.25 s; pacote 0.174.0/build 221 instalado em /Applications/TokenGraph.app, arm64, fonte dc35bef. Assinatura deep/strict e hash fonte=copia `abed77928c4fedd0ac23c955e3557f3f4374c024394ea134c13fb584571330b0` conferidos. App anterior preservado em /tmp/TokenGraph-before-build221.zip. Sobre 0.174/X/retorno a janela principal conferidos apos carga. Primeiro About durante carga apareceu no AX, mas a captura seguinte retornou janela principal; imagem pessoal preservada em /tmp e descartada da evidencia publica. Causa nao isolada, nao atribuida automaticamente a defeito do app. Ocorrencia registrada para reproducao dirigida.

Uma amostra de repouso, 275 s apos iniciar: CPU instantanea 0.0%, RSS 177.792 KiB, stderr vazio. Nao representa perfil prolongado ou footprint. Smoke automatico do pacote desativado; GUI real verificada separadamente.

## Revisao e pendencias

Skill SwiftUI expert recuperada aplicada; referencias adicionais do backup ausentes. SDK/documentacao Apple usados para confirmar a API. CodeRabbit CLI 0.8.2 revisou somente VerticalCharts.swift em uma chamada de aproximadamente 98 s: findings 0, exit 0, outcome completed_with_warnings, mensagem unverified findings. Arquivo mudou durante a revisao ao receber as ancoras, portanto o resultado nao atesta o hash final. Esse delta foi lido pelo revisor local; compilacao e renders finais o verificaram. NDJSON/stderr/hash originais preservados no JSON. Nenhuma nova chamada externa Pi/OMP: timeouts DeepSeek anteriores permanecem incompletos.

P23, sobreposicao vertical, entregue no escopo testado. Permanecem os 59 aliases sem prova de uma unica versao, janela futura de aliases exigindo evidencia primaria, pedidos amplos anteriores e 175 Devin incertos. A ocorrencia do About durante carga requer distinguir comportamento da automacao e do app. Fontes reais nao apagadas, sem nova migracao, SIGKILL, validacao pesada ou outras plataformas.

Commit de codigo dc35bef e commit documental local separado, autoria humana configurada, sem assinatura por comando autorizado. Sem push, branch nova, PR, worktree, merge ou reescrita. Proxima atividade: reproducao dirigida da ocorrencia About/carga e evidencia individual dos aliases incertos, sem atribuir versao por suposicao.
