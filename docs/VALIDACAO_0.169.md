# Alocacoes da importacao e persistencia 0.169

Solicitacao: continuar a estabilizacao da importacao e do espelho SQLite, corrigir os problemas reproduzidos e validar em tres passagens externas, com commits locais por etapa. Esta continuacao investiga a memoria apontada pelo perfil 0.168.

## Entrega e impacto

App final 0.169.0/build 213, Release macOS arm64, fonte 1d92250, instalado em /Applications/TokenGraph.app. Assinatura deep/strict conferida; SHA-256 do binario do pacote e da copia: 5bddd79b127d612c76dd9583c9c065a38ac0b7e9d34903c71074ddeda9cb80cf. Smoke automatico de 12 s passou. Versao, graficos populados, X/Fechar do About e recarga conferidos por MCP Kimi CU. O app ficou aberto.

Tres arquivos de producao alterados:

- UsageEventValidation.swift: dois pools sequenciais, para evidencia JSON e validacao do horario. Checks escalares continuam fora. Cobre leitor, writer e validacao Devin direta.
- UsageArchiveJSONMerge.swift: pool em cada callback SQLite, incluindo retorno e tratamento do erro. Os resultados textuais usam SQLITE_TRANSIENT, que copia os bytes antes do retorno da API. sqlite3_result_error faz sua propria copia; essa API nao recebe SQLITE_TRANSIENT.
- UsageMetadataCapture.swift: pool nos corpos de preservingMetadata e capture. O retorno e UsageMetadata com valores retidos por ARC. Guards e regras de precedencia mantidos.

SQL, schema, identidade, deduplicacao, formato dos campos, ordem, cancelamento e deadlines permanecem com o comportamento anterior. Nenhum helper novo, truncamento ou descarte de evidencia. version.env atualizado com backup previo. Nenhuma escrita manual nos bancos pessoais; a abertura/recarga do app importa fontes vivas normalmente.

## Repro e controle local

Core real compilado em Release/WMO com Swift 6 e metricas nativas proc_pid_rusage V4; footprint, RSS e pico de vida medidos separadamente. O primeiro link contra objetos WMO falhou por simbolo interno eliminado; nao contou como medicao. O diagnostico seguinte compilou todas as fontes Core no mesmo modulo, sem alterar os contratos de producao.

No snapshot congelado, tres cargas que descartavam o resultado ao final acumularam temporarios: footprint de 413/668/950 MB. MallocStackLogging/malloc_history executados atribuiram 266.465.007 bytes de grupos vivos no pico a stacks de UsageEventValidation, dos quais 262.633.940 bytes envolviam JSONSerialization. Pico malloc/VM da ferramenta e pico de footprint sao metricas distintas. JSONDecoder tambem conserva Strings usadas pelos eventos; nao classificar esses valores retidos como vazamento.

A comparacao final do caminho real de snapshot mais historico usou o mesmo arquivo congelado e tres ciclos, sem compilacao/perfil concorrente:

| Medida | Antes | Depois da validacao |
| --- | ---: | ---: |
| Pico nativo de footprint | 1.827.997.928 B | 739.001.400 B |
| Footprint final | 1.819.298.024 B | 189.301.840 B |
| Eventos do snapshot | 58.968 | 58.968 |
| Eventos historicos | 293.722 | 293.722 |

Reducao de pico de 59,57% e de footprint final de 89,59% nesse caminho. Contagens, TOTAL e todos os campos Codable decodificados, inclusive Strings JSON originais e horarios, ficaram iguais. Hashes:

- Snapshot: 7da76378444b1a644ac6ab158ea1e9aa591f8179a34e4214a8bc641e16430c9b.
- Historico: 9f43e4970d8e43ed174d9d0c0479b85f6f07f49977d5af8bf02c13d34dc77e1d.

Isso cobre os campos decodificados, nao uma nova comparacao das 40 colunas SQL nem novo confronto dos produtores. O arquivo SQLite congelado conservou tamanho/mtime/ctime; o leitor usa modo readonly, mas pode criar lock/sidecars no diretorio temporario. Nenhuma mutacao manual no arquivo principal.

Tres validacoes diretas dos mesmos eventos retidos reproduziram 279/551/823 MB antes e 271/271/271 MB depois. Mediana de 1,114 s para 1,141 s, aproximadamente 2,4% de custo adicional nessa amostra curta. Nao afirmar aceleracao geral ou significancia estatistica.

O inventario encontrou o mesmo problema nas fusoes SQLite e na captura/reconciliacao. SQLite :memory: e dados exclusivamente sinteticos isolaram quatro caminhos. A variante real foi executada SEM pool externo do harness:

| Funcao | Pico antes | Pico com patch real |
| --- | ---: | ---: |
| tg_raw_usage_merge | 99,30 MB | 3,70 MB |
| tg_requested_model | 25,08 MB | 3,80 MB |
| preservingMetadata | 265,91 MB | 4,23 MB |
| capture | 109,07 MB | 3,83 MB |

Doze processos: quatro cenarios vezes baseline sem pool, baseline com pool externo de controle e patch real sem pool externo. Cada processo executou tres ciclos de 4.000 chamadas. Os 19 contratos/digests ficaram iguais entre todos os processos: bytes UTF-8, Unicode, nulls nested, SQL NULL, metadados tipados e erros. O cenario chamado capture no harness mede preservingMetadata; actualCapture mede capture. Strings UDF foram conferidas depois do retorno/drain, com digest independente entre binarios.

CPU do workload raw foi de 0,248 para 0,272 s, aproximadamente +9,8% nessa unica execucao curta. Requested 0,332/0,344 s; preservingMetadata 0,752/0,753 s; capture 0,531/0,527 s. Nao usar esses deltas como garantia de latencia ou como ruido estatisticamente provado. Startup do processo e workload separados. Evidencias e fontes dos harnesses estao em EVIDENCIAS_0.169.json.

## Validacao e revisoes

- Primeiro delta: 247 testes/26 suites PASS em 3,060 s, filtro Archive/Legacy/Refresh/RequestedModelRetention/UsageCache/ImportMetadata/Devin/SourceIdentityValidation.
- Segundo delta: 103 testes/11 suites PASS em 1,417 s, filtro ArchiveRawJSONMergeTests/RequestedModelRetentionTests/ImportMetadataTests/Devin/MiniMax/Claude. Ha sobreposicao; nao somar como testes unicos.
- SwiftLint strict dos tres arquivos e git diff --check PASS. CodeRabbit real concluiu tres revisoes: validador, callbacks/reconciliacao e delta capture, todas exit 0/zero issues. Nenhuma fixture unitaria permanente nova; novos harnesses de memoria/contratos executados e preservados na evidencia.
- Skills de diagnostico, coordenacao externa e verificacao apos entrega usadas; plugin CodeRabbit e MCP de GUI executados. Inventario/repros e revisoes receberam responsabilidades separadas.

Tres passagens independentes, cada uma com Pi/opencode-go GLM 5.3 high e OMP/opencode-go Kimi K3 high. Seis execucoes terminaram exit 0/stop, tools/fallback/mudancas de modelo zero; catalogos/overlays isolados. Os IDs dos modelos foram observados nos eventos do CLI. Pacotes de codigo, fixtures sinteticos e agregados tiveram validacao de egress com zero findings. Nenhum banco, registro, credencial, conversa ou imagem pessoal enviado.

1. Proposta experimental de pool por linha: contratos funcionais PASS; eficacia ainda inconclusiva naquela etapa. Implementacao final usa as funcoes compartilhadas existentes.
2. Pools sequenciais reais: contratos funcionais PASS; GLM deixou interpretacao estatistica inconclusiva, Kimi aprovou o escopo limitado.
3. Codigo final, quatro repros adicionais e testes: ambos PASS nos quatro criterios dentro do escopo medido. Essa passagem nao recebeu prova da GUI213; a verificacao instalada e local.

Triagem rejeitou erros factuais dos pareceres: array evidence alegado fora do pool, caller Devin alegado ausente, result_error alegado com parametro TRANSIENT e significancia/ruido sem variancia. Sugestao de proteger um hipotetico caller futuro direto de preservedRequestedModel nao justificou patch. Kimi descumpriu ASCII e, na ultima passagem, limite de palavras; GLM respondeu em ingles. Nao contar aderencia de formato como PASS universal. Manifestos, hashes, votos e limites preservados na evidencia.

## GUI e limites

Build intermediario 212 medido por 650,53 s/649 amostras, duas recargas: pico de vida 3.648.393.032 B, footprint final 1.264.635.600 B. O pico inclui startup anterior ao sampler. Readiness observada esparsamente nao e latencia exata de recarga. Fontes vivas, baseline incluindo conferencia do About e corpus diferente impedem comparacao causal direta com 0.168 ou com o ensaio congelado.

Build final 213: 302 amostras/302,20 s, startup observado, uma recarga e repouso. Pico nativo de vida 1.615.759.640 B (inclui inicio anterior ao sampler); footprint final 427.428.096 B, RSS final 1.856.372.736 B. CPU no trecho de recuperacao 0,0067% de um nucleo. Readiness esparsa nao fornece latencia exata; fontes vivas e baseline incluindo About impedem comparacao causal direta entre builds. Preferencias iguais em bytes e semanticamente ao backup anterior da rodada; stderr observado vazio. PID/fonte/assinatura/copia conferidos. Essa janela curta nao certifica ausencia prolongada de vazamento, energia, falta de energia ou todas as plataformas.

Nao foram executados suite completa, scanners pesados, novo SIGKILL pessoal ou testes de hardware nesta rodada. O smoke encerra sua instancia temporaria com SIGTERM; nao e ensaio de crash. Fechar janela conserva processo; Sair encerra importacao. Backup SQLite permanece diario; nenhum daemon ou novo schema.

## Status e proxima atividade

Entregue: acumulacao de temporarios reproduzida nos seis escopos corrigidos, contratos/erro/retorno conferidos, app final instalado e commits locais atomicos. Tres passagens externas e revisoes do plugin concluidas. Nenhum defeito confirmado por essas repros ficou sem correcao.

Parcial: atribuicao de toda memoria da GUI e estabilidade por horas. Parsecases anteriores a capture em DevinLoader/SkillUsageLoader, arquivos inteiros em LocalUsageLoaders/OpenCodeLoader/ExtraLoaders/DSHLoader/DSHDailyCache e serializacao ClaudeResponseCopies foram inventariados, sem repro propria nesta rodada. Nao afirmar que todo parse do app foi medido ou corrigido.

Os 175 registros historicos Devin sem prova individual permanecem preservados e nao reatestados. Campos ausentes nos originais nao foram inventados. P3 do tooltip Visivel continua no backlog; quantidade extra fixada ja tem explicacao pelo contrato.

Commits locais: c54cf4b (validacao), f860c59 (build212), 6e8e25d (callbacks/captura/reconciliacao), 1d92250 (build213), documentacao em commit separado. Identidade humana preservada, commits sem assinatura autorizados; nenhum push, branch, PR, worktree, merge ou reescrita.

Proxima atividade: perfil de alocacoes da GUI final e repro dos parses restantes com corpus congelado, depois perfil prolongado. Novas provas individuais do historico incerto continuam P1 no backlog.
