# Validacao local 0.158

Solicitacao original: pesquisar e superar as limitacoes do levantamento anterior de consumo local; depois corrigir as omissoes demonstradas. Plano autorizado: Copilot, DSH e Codex, com descoberta, cache, reconciliacao e fixtures. Pedidos antigos de About/graficos no anexo permaneceram como historico.

Repositorio: `/Users/menon/git/tokengrafos`, branch `dev`, base `58b4a8decbf8a77875e3ba932eb6c637e6053477`, com alteracoes locais. Versao `0.158.0`, build `198`; snapshot `12`. SSA_Consulta_Rapida nao recebeu edicoes nesta rodada. Arquivos locais `.mimosa` preservados.

## Antes e depois por pedido

| Pedido | Antes | Depois | Estado |
| --- | --- | --- | --- |
| Copilot | Apenas data.db.sessions, vazio neste Mac | session-store.db.assistant_usage_events com WAL; shutdowns segmentados completam legado sem repetir chamadas | Entregue no codigo e smoke real |
| DSH | Ledger vazio e leitura generica sem Zstandard | JSONL Zstandard, headers v0-v4, mensagem canonica, dedup de espelhos/stream e cache diario v5 | Entregue no codigo e smoke real |
| Codex moderno | Apenas notificacoes token_count | token_usage_record por response_id, reconciliacao com legado, dedup entre arquivos e cache incremental | Entregue no codigo e smoke real |
| Horario SQL | Data com espaco podia perder hora | Hora UTC, fracao e offset preservados | Entregue, fixtures e fuso |
| Pesquisa da tabela | Ausencia no shell tratada como ausencia global | Backend, schema vazio, quota e consumo distinguidos com evidencias | Entregue; fontes adicionais parcialmente investigadas |
| Pacote local macOS arm64 | 0.157.0/b197 | 0.158.0/b198, Zstandard estatico e licenca BSD incluida | Build e assinatura entregues |
| Tela do pacote atualizado | Sem evidencia desta rodada | About 0.158, refresh concluido, inventario com31 eventos Copilot e1 DSH; tela principal e Ferramentas capturadas | Entregue no escopo dos leitores |

## Contratos mantidos

- Copilot moderno: IN ja inclui cache; CACHE = read + write; OUT permanece o contador canonico. Reasoning nao e somado novamente. IDs de chamada deduplicam copias. Legado data.db conserva seu contrato anterior de cache separado no IN e reasoning no OUT.
- Metadados sessions sem totais nao sao tratados como consumo quando a tabela detalhada e valida. Schema sem fonte de consumo gera erro explicito. Contador presente invalido, fracionario, booleano, negativo ou fora do limite numerico gera erro; NULL/ausencia em campos legados continuam zero.
- Shutdowns reconciliam segmentos start/resume por sessao/modelo/intervalo; chamadas detalhadas prevalecem. Acumulados incoerentes geram diagnostico. Nenhum nano AIU, credito ou quota foi convertido em tokens ou USD.
- DSH prefere assistant/message.data.usage, usa ultimo chunk de usage como fallback e deduplica por sessao/mensagem. Headers version0 somente com metadados nao bloqueiam sessoes medidas. IN inclui cache separado; reasoning nao aumenta OUT. Bucket diario sem transcript medido preserva o dia local. Ledger sem identidade nao e parcela adicional.
- Descompressao Zstandard ocorre por streaming: janela maxima 64 MiB, linha maxima 16 MiB, prazo 30 s e cancelamento. Dados truncados/invalidos falham explicitamente. Dependencia oficial facebook/zstd 1.5.7 fixada no Package.resolved; nenhum processo Homebrew necessario para o app.
- Codex usa usage por resposta; thread/turn acumulados e banco state nao sao parcelas adicionais. sourceEventID e codexModernFiles persistem identidade e controle de cache. Se todos os modernos anteriores permanecem com stamps iguais, seus ranges sao reutilizados. Mudanca/remocao de qualquer moderno provoca releitura do conjunto moderno para recuperar espelhos e validar conflitos; legado reusa individualmente.
- Stamps incluem banco novo, WAL, JSONLs e Zstandard. Versionamento do snapshot invalida os dados produzidos pelos leitores antigos.

## Evidencia dos dados reais

Smoke temporario compilado contra o Core atual. SQLite lido por backup consistente com WAL; bancos do produtor nao foram editados. Os testes permanentes usam somente fixtures sinteticas e settings injetados.

| Fonte | Eventos | IN | OUT | CACHE | TOTAL |
| --- | ---: | ---: | ---: | ---: | ---: |
| Copilot, banco detalhado e historico reconciliado | 31 | 6.641.274 | 30.179 | 5.251.354 | 6.671.453 |
| DSH, raizes canonica e desktop | 1 | 71.812 | 345 | 0 | 72.157 |
| Codex, arquivos de 2026-10-04 neste snapshot | 644 | 65.594.267 | 265.833 | 63.620.096 | 65.860.100 |
| Codex, reutilizacao do mesmo snapshot | 644 | 65.594.267 | 265.833 | 63.620.096 | 65.860.100 |

Conferencia independente: banco Copilot tem 27 chamadas, IN 1.097.372, OUT 11.987, CACHE 1.067.291. Dez shutdowns somam IN 6.641.274 e OUT 30.179, incluindo chamadas cobertas e quatro segmentos antigos complementares. O resultado reconciliado coincide com esses totais sem soma paralela. DSH canonico descomprimido tem uma mensagem de TOTAL 72.157; o espelho nao acrescenta outra. Codex verificou unicidade dos IDs modernos e igualdade de todos os contadores na leitura incremental. Totais podem crescer durante o uso do chat; estes numeros nao representam fatura ou toda a conta.

Tempos do smoke: Copilot 0,242 s; DSH 0,072 s; Codex inicial 1,107 s; Codex incremental 0,001 s. Processo completo: 1,89 s real, RSS maximo 21.889.024 bytes. Medicao focada destes leitores, sem caracterizar memoria da GUI completa.

Arquivos de evidencia locais:

- `/tmp/tokengraph-source-smoke.swift`
- `/tmp/tokengraph-source-smoke-20261004.json`
- `/tmp/tokengraph-source-smoke-performance-20261004.log`
- `/tmp/tokengraph-fontes-2026-10-04.md`, pesquisa anterior detalhada em varias passagens

## Validacao executada

- `swift test`: 549 testes em 43 suites passaram; execucao dos testes 2,288 s. Log `/tmp/tokengraph-full-final3-20261004.log`.
- `TZ=UTC swift test --filter 'JSONValueDateTests|DSHLoaderTests'`: 23 testes em duas suites passaram. Log `/tmp/tokengraph-tz-utc-final-20261004.log`.
- `TZ=America/Asuncion swift test --filter 'JSONValueDateTests|DSHLoaderTests'`: 23 testes em duas suites passaram. Log `/tmp/tokengraph-tz-asuncion-final-20261004.log`.
- Fixtures incluem WAL aberto, migracao parcial, resume, metadados sem totais, contadores invalidos/NULL, cache/raciocinio, v0/v3/v4 DSH, espelhos, frames concatenados, truncamento, limite de linha, dias locais, datas SQL, Codex misto/moderno/legado, resposta zero seguida de final, conflito, dono removido e zero parses de modernos estaveis.
- `swiftlint lint --strict --quiet --no-cache --reporter json`: resultado global falha, exit2. Baseline HEAD:187 alertas; final:179; nenhum novo par arquivo/regra. Nao declarar lint global aprovado. Novos leitores e fixtures receberam verificacao focada sem alertas. JSONs baseline/final em `/tmp/tokengraph-lint-baseline-20261004.json` e `/tmp/tokengraph-lint-final3-20261004.json`.
- `git diff --check`: passou. Diff e status conferidos ao final; novas fontes/testes/documento/licenca sao arquivos nao rastreados ainda.

## Revisao em tres passagens

Skills aplicadas: diagnosing-bugs, OpenAI Docs na pesquisa e coderabbit:code-review. Subagentes trabalharam com ownership separado dos leitores e revisao independente. Builds/testes Swift foram centralizados.

CodeRabbit CLI autenticado revisou somente o diff aprovado por indice Git alternativo; indice real preservado, .mimosa e dados pessoais excluidos. Primeira passagem apontou custo de releitura de todos os Codex modernos, corrigido com reutilizacao segura. Segunda apontou contador Copilot legado invalido virando zero, corrigido tambem no mesmo padrao dos shutdowns. Terceira revisou 24 arquivos e retornou zero findings, exit0. O envelope manteve completed_with_warnings e mensagem de findings nao verificados; zero findings nao comprova ausencia universal de defeitos. Este relatorio posterior nao pertence ao snapshot remoto revisado.

Evidencias: `/tmp/tokengraph-coderabbit-review-report-20261004.md` e `/tmp/tokengraph-coderabbit-review-third-20261004.jsonl`. Git Trace2 confirmou indice alternativo em 69/69 subprocessos na terceira passagem.

## Pacote e validacao visual

Comando: `swift build --build-system native --scratch-path .build/package-arm64 -c release --arch arm64`. Build passou em 20,12 s; avisos de codigo existente e depreciacao do motor native foram preservados, sem ocultar saida. Log `/tmp/tokengraph-release-final-20261004.log`.

Bundle local existente atualizado sem remover sua pasta: `/Users/menon/git/tokengrafos/TokenGraph.app`. Versao 0.158.0/b198, timestamp 2026-10-05T02:15:55Z, GitCommit 58b4a8d como base; o binario inclui alteracoes locais ainda nao comitadas. Info.plist e pacote anterior receberam backup antes da atualizacao. Recursos SwiftPM e licenca BSD incluidos.

`lipo -archs`: arm64. `otool -L`: bibliotecas do sistema, sem libzstd/Homebrew dinamico. `codesign --verify --deep --strict --verbose=2`: valid on disk, Designated Requirement satisfeito apos assinatura ad hoc. SHA-256 do executavel assinado: `17a6e4bedb9050acf52d7c000d1c80313bc3fbc5e8a25dddd1c4662635054eb7`.

A automacao CUA inicialmente falhou com ScreenCaptureKit -3811 e havia duas copias com o mesmo bundleID. A instancia antiga em /Applications produziu cache v11; esses dados nao foram contados como validacao. A sessao CUA foi reiniciada e as instancias foram encerradas pelos seus caminhos exatos, sem alterar o sistema de captura. Somente o bundle local 0.158 foi aberto depois, com caminho do processo conferido por CLI. A copia instalada em /Applications nao foi substituida.

About mostrou Versao 0.158.0 e o botao Fechar funcionou. A interface permaneceu responsiva durante a releitura inicial. Depois, Atualizar dados voltou a ficar disponivel. A janela Ferramentas mostrou em sua arvore AX31 eventos Copilot no disco e1 evento DeepSeek Harness. Ambos exibem TOTAL0 no filtro Hoje porque seu consumo medido pertence a setembro; nenhum preset, tema ou toggle de ferramenta foi alterado para forcar sua exibicao no dia errado. Capturas inline da tela principal e da janela Ferramentas foram obtidas nesta conversa.

O cache produzido pelo app ficou na versao 12, savedAt 2026-10-05T02:22:51.981570Z:304.935 eventos, failedTools vazio,311 arquivos Codex modernos. Copilot31 eventos/TOTAL 6.671.453 e DSH1 evento/TOTAL 72.157 coincidem com o smoke. Codex completo:237.115 eventos/TOTAL 104.104.069.053;18.093 eventos modernos com18.093 IDs unicos, zero duplicados. Esse snapshot completo tem escopo e instante diferentes do recorte usado no smoke; nao comparar esses totais como se fossem o mesmo conjunto.

Amostras de memoria da GUI mostraram RSS 879.536 KiB durante leitura e 650.112 KiB apos carregamento, CPU 0% em repouso. Nao sao pico controlado nem comparacao equivalente com o build anterior; a medicao focada dos leitores permanece separada. Uso elevado da GUI completa exige perfil proprio antes de atribuir causa ou afirmar ausencia de regressao.

Nao editei settings.json diretamente. A comparacao antes da abertura era igual ao backup. A persistencia normal posterior alterou panelLayout: conjuntos serializados em outra ordem, agy acrescentado em knownAvailableTools e gemini 3.8 flash (high) em pinnedModels de um painel. Preset e tema preservados; nao foi aplicado rollback dessas mudancas de estado. A captura mostrou sobreposicao de rotulos na extremidade direita do eixo X dos graficos empilhados, fora dos arquivos alterados neste slice; triagem registrada no backlog, sem afirmar ausencia global de problemas de interface.

Backups locais: `/tmp/TokenGraph-0.157-b197-20261004.tar`, `/tmp/TokenGraph-Info-20261004-2320.plist.bak`, `/tmp/tokengraph-0-usage-cache.plist-20261004-2313.bak`, `/tmp/tokengraph-1-usage-cache.plist-20261004-2313.bak`, `/tmp/tokengraph-0-settings.json-20261004-2313.bak`, `/tmp/tokengraph-Package.swift-20261004T224140.bak`, `/tmp/tokengraph-version.env-20261004T225246.bak`.

## Pendencias e proxima atividade

- Validacao visual dos leitores no bundle 0.158 concluida. Proxima atividade: investigar fontes ainda sem contadores comprovados e fazer perfil focado da GUI/eixo X conforme RECOVERY_BACKLOG.md; essas correcoes adicionais exigem plano proprio.
- Claude: tres blobs decodificados sem contadores comprovados; replay LevelDB ativo completo pendente. Kimi sem consumo confirmado no escopo examinado. MiniMax possui schema de consumo vazio no snapshot. gooeypi usa PI/OMP com uso real, sem atribuicao exclusiva a GUI. Nao foram criados coletores sem evidencia numerica.
- DSH assistant/attempt e futuros schemas sem cobertura comprovada. Bucket parcialmente coberto nao fornece identidade para completar cache com seguranca. Pendencias registradas em RECOVERY_BACKLOG.md.
- Somente macOS arm64 validado. Intel e outros sistemas nao testados; a interface SwiftUI atual e macOS. Scanners pesados, auditoria completa de dependencias e CI remota nao executados nesta rodada. Ferramentas Python/PowerShell/C++/QML nao se aplicam aos arquivos Swift alterados.
- Nao houve branch, worktree, PR, merge, commit, push, tag, reescrita de historico ou publicacao online. Foram adicionados testes de regressao. Nenhum arquivo de configuracao pessoal foi comitado. Nao afirmar confianca absoluta alem dos contratos e snapshots validados.
