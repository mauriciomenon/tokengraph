# Identidades historicas e caches integrais 0.168

Solicitacao: eliminar a perda de duas sessoes com horario/consumo iguais, validar a migracao e corrigir imediatamente o caminho confirmado. Estado: correcao, provas locais, revisoes externas e app macOS arm64 entregues. Commits somente locais, sem assinatura nesta rodada e sem push.

## Antes e depois

| Caminho | Antes do patch | Resultado validado |
| --- | --- | --- |
| UsageArchive.save historico direto, sem legacyImport | Planejamento de anonimos desligado; chave ordinal sem sessao colide. Duas sessoes A/B resultam em uma linha/TOTAL 10 | Planejamento inclui snapshots historicos com anonimos; chave exige identidade identificada ou planejada. Duas linhas/TOTAL 20, repeticao idempotente e ordem invertida |
| UsageCache.loadChecked com caches binarios | A reproducao atual ja preservava as duas sessoes antes do patch | Continua preservando sessoes, metadata, bytes originais e carimbos; lote e sequencial, recente/antigo primeiro |
| Replay sem arquivos originais | Repro atual ja passava antes do patch | Dois BLOBs com marcador pendente, originais removidos, replay repetido conserva duas sessoes/TOTAL 20 e ledger |
| Prova dos cinco caches pessoais | Check 0.167 comparava descritores usage_legacy_imports.snapshot sem eventos | Check integral usa usage_legacy_snapshots.content: cinco caches/155.053.995 bytes, chave/tamanho/SHA-256 iguais nos cortes comparados |

A afirmacao anterior de perda na migracao generica nao descrevia o leitor atual. A perda reproduzida nesta rodada estava na API de gravacao historica direta. O patch altera tres fontes, tres insercoes/sete remocoes; retira o fallback ordinal e seu contador. Nenhuma mudanca de schema, marcador de reparo, leitor ou interface. SQLite schema 2/snapshot 18/Devin reader 3 permanecem; nao foi disparado reprocessamento integral dos caches.

## Validacao local

- RED compilado: 28 issues no salvamento historico direto. A migracao/replay e LegacyScopedAnonymousTests passaram antes do patch. Log /tmp/tg-session-collision-red.log. Falha anterior de compilacao de fixture nao foi contada como RED funcional.
- GREEN inicial: 116 testes/oito suites, 1,063 s; arquivo, migracao, identidades, provenance e refresh. Log /tmp/tg-session-collision-green.log.
- GREEN ampliado pertinente: 202 testes/21 suites, 3,031 s. Comando: swift test --scratch-path .build/check-208 --build-system native --disable-automatic-resolution --filter 'Archive|Legacy|RefreshTests|RequestedModelRetentionTests|UsageCache|ImportMetadataTests'. Log /tmp/tg-session-collision-final-green.log.
- A revisao de Tests mostrou que a variante sequencial invertia sessoes e savedAt juntos, conservando recente primeiro. Fixture corrigida: A20/B10 fixos, somente captures invertido. Duas funcoes/seis casos passaram em 0,548 s, incluindo antigo primeiro e BLOB-only. Comando com o mesmo scratch/build flags e --filter LegacySessionCollisionTests; log /tmp/tg-session-collision-review-green.log. Apenas teste mudou depois do pacote externo; fontes instaladas identicas.
- SwiftLint strict dos tres arquivos de producao e da fixture: zero violations; fixture final reconferida. git diff --check PASS. Suite completa, scanners pesados e novos SIGKILL nao executados nesta rodada.

## Banco pessoal e campos

Snapshots consistentes pela SQLite backup API, bancos pessoais somente leitura durante a conferencia. O primario passou de 711.158 para 711.607 linhas fisicas: zero chaves antigas ausentes e 449 novas comprovadas nas fontes. Foram comparadas todas as 40 colunas de usage_events, incluindo 20 derivadas: identidade, datas, contadores, provider/modelos, requested/effective/session model, reasoning, custo, duracao, precision, raw e provenance.

- 369.088 linhas legadas e 175 Devin incertos/21.840.364 tokens identicos em todas as colunas. Nenhuma aposentadoria ou perda nova nesse conjunto.
- 344 Codex/43.166.076 tokens: IDs, datas, vetores, modelos, sessoes e raw conferem nos quatro JSONL reais. 188 identidades de resposta e 156 legadas. Quarenta e uma representacoes de timestamp usaram tolerancia de um microssegundo no checker, com identidade/ocorrencia originais intactas.
- 105 Devin/14.021.597 tokens: IDs, datas, vetores, modelos, request/session/contexto e campos tecnicos conferem no snapshot consistente do produtor. Zero copias divergentes nesse confronto.
- Os agregados das outras 17 ferramentas permaneceram iguais. Os deltas Codex/Devin equivalem exatamente as adicoes comprovadas. Nenhum horario de resposta, modelo, identidade ou contador anterior mudou.
- 53.051 linhas mudaram active_order com a recarga. Em 1.353 delas, rawUsageJSON/sourceUsageJSON.recordMetadata.created_at e sourceTimestampsJSON.created_at acompanharam a mudanca do horario auxiliar de armazenamento no proprio produtor: todos os valores anteriores conferem no snapshot antigo da fonte e todos os atuais no novo. responseMetadata e event_date permaneceram iguais. Nenhum campo tecnico nested removido; uma linha ganhou dois campos nodeMetadata e 33 ganharam aliases de reconciliacao. Nao afirmar JSON inteiro imutavel: o valor auxiliar anterior foi substituido no espelho atual e permanece no baseline readonly; nao existe aqui um diario de cada versao desse campo.
- usage_legacy_snapshots.content lido em transacao readonly, blobopen readonly/blocos 1 MiB: cinco BLOBs/155.053.995 bytes iguais antes/depois, primario/backup e baseline anterior ao build 210. Descritores e BLOBs integrais sao evidencias distintas; retificacao explicita adicionada ao relatorio/JSON 0.167.
- integrity_check=ok no primario/backup; cinco marcadores anonymous_scope_version=1, zero pendentes/erros/conflitos. Backup diario inteiro permaneceu igual ao corte anterior; nao representa o primario simultaneamente. Settings permaneceram iguais em bytes, sem alterar ordem ou preferencias.

Provas e hashes consolidados em docs/EVIDENCIAS_0.168.json; dados pessoais ficaram locais. O checker principal levou 38,92 s, percorreu cursores ordenados sem materializar todo o banco e nao escreveu nos bancos pessoais.

## Revisoes externas e plugin

Pacote congelado 5d2e535, oito arquivos de codigo/fixtures sinteticos, 59.388 bytes, SHA-256 4e1a7d726f92041fab20b9aca84247b78ea9bb6545ce8a8acbaa97e5b1689b1a; validador de egress zero findings. Skills de diagnostico, coordenacao externa, CodeRabbit e packaging aplicadas. Nenhum banco, conversa, credencial ou configuracao pessoal enviado.

- Pi/opencode-go GLM5.3 high: 117,28 s, exit 0/stop; OMP/opencode-go KimiK3 high: 96,14 s, exit 0/stop. Modelos observados nos eventos do CLI, ferramentas/fallback/mudancas de modelo zero. Ambos PASS para A/B historico e atomicidade/cancelamento/impacto restrito do patch; migracao/replay PASS limitado ao delta fornecido, pois o orquestrador nao fazia parte do pacote. A prova do replay completo e local, executada. Nao certificar o repositorio inteiro a partir desses pareceres.
- CodeRabbit delta bc7ae22..5d2e535: duas tentativas bloqueadas por quota; tentativa final concluiu Sources/exit 0/completed_with_warnings, uma issue trivial nao verificada. Sugestao de extrair predicado compartilhado nao aplicada: ha uma unica condicao em Writer.swift:107; o guard current em AnonymousPlanning.swift:37 deriva desse preparo. Helper extra nao corrige defeito concreto.
- Tests/exit 0/completed publicou uma issue trivial: antigo primeiro na variante sequencial. Corrigida e validada localmente apos a revisao. Nao declarar zero issues nem aprovacao limpa de Sources; nao repetir a ferramenta por uma mudanca apenas de fixture.

Kimi nao cumpriu ASCII integral no parecer; Pi emitiu 67 warnings de patterns de catalogo sem correspondencia para modelos alheios, sem impedir o GLM selecionado. Limites registrados no manifesto; nenhum deles equivale a uma certificacao do backend ou retencao do provedor.

## App e commits

0.168.0/build 211, origem 44a49c4, compilado Release macOS arm64 em 31,47 s, instalado em /Applications/TokenGraph.app. Assinatura codesign deep/strict exit 0; binario do pacote e copia SHA-256 df71eb710d47dfe436fd675cf06fbf37aaea280b7eb85ec64b38d463ca190b9f iguais. App anterior preservado em /tmp/TokenGraph-210-before211.zip; version.env teve backup com timestamp; bancos/settings anteriores preservados antes da abertura.

MCP Kimi CU observou graficos populados, sete dias, limites oito/seis, About Versao 0.168.0 e X/Fechar. Fechar acionado e ausencia do About reobservada. Abertura real da copia instalada foi o smoke; smoke automatico do script nao executado. Sem novo aviso Charts no stderr observado. Fontes nao mudaram depois do build; o commit 929ae51 altera apenas a fixture.

Commits locais: 5d2e535 (correcao e regressao), 44a49c4 (versao), 929ae51 (antigo primeiro); documentacao em commit separado. Autoria humana configurada preservada; nenhuma assinatura/coautoria de ferramenta. Sem push, branch, PR, worktree ou reescrita.

## Pendencias e proxima atividade

Nenhuma correcao funcional confirmada desta rodada ficou aberta. Os 175 registros Devin sem prova propria continuam preservados e nao reatestados; campos ausentes nas fontes nao podem ser inventados. Nao foi feita nova certificacao integral dos demais produtores por minuto nem de todas as versoes antigas possiveis.

Memoria continua parcial: GUI Release amostrada com RSS 3.737.136 KiB apos recarga, depois 1.729.456 KiB/CPU 0,0%; nao comprova estabilidade prolongada, ausencia de vazamento ou desempenho global. Novo SIGKILL, falta de energia/hardware e outras plataformas nao foram certificados nesta rodada. Fechar janela conserva processo; Sair encerra importacao; nenhum daemon novo.

Proxima atividade: perfil controlado Release e novas provas para os registros historicos incertos. Status por pedido: perda A/B corrigida e entregue; migracao/replay/caches integrais conferidos; conferencia pessoal entregue no corte documentado; certificacao universal de historico e desempenho prolongado parcial, nao anunciada como concluida.
