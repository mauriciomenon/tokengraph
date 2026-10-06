## Ultima ordem - cumprir a retirada dos avisos

- O assistente contrariou o pedido ao retirar a faixa dos paineis e decidir manter os avisos nos Indicadores sem autorizacao. O usuario rejeitou essa decisao. A retirada completa foi entregue em5138f75/2c6b9e5, app0.177.0/build225 instalado; fechamento documental anterior e999db7.
- Nao recolocar avisos temporais em outra tela, exportacao, tooltip, dialogo ou configuracao. A ordem nao esta em negociacao. Preservar os metadados SQLite e continuar as pendencias de dados, sem confundir retirada visual com validacao da base.
- Handoff para Claude: docs/HANDOFF_CLAUDE_0.176.md, atualizado em2026-10-06. Este pedido e somente documental; sem nova compilacao, testes pesados ou revisao externa. Proxima atividade tecnica: casos reproduziveis de confiabilidade registrados no handoff.

## Correcao 0.177 - retirada dos avisos

- Pedido explicito: retirar a faixa e nao transferir os avisos para outro local.5138f75 remove paineis/PNG individual/lote;2c6b9e5 remove o bloco de avisos dos Indicadores. Nao recolocar avisos temporais na interface.
- App0.177.0/build225, fonte2c6b9e5, instalado em /Applications, arm64; assinatura/hash e GUI conferidos. Seis testes temporais, compilacao, lint, PNG sintetico e diff focados PASS. Core/leitores/SQLite sem edicao de codigo nesta rodada. Dados historicos nao recebem certificacao pelo ajuste visual.
- Relatorio VALIDACAO_0.177.md. Handoff atualizado em docs/HANDOFF_CLAUDE_0.176.md e fila MD/JSON. Proxima atividade: Claude continuar casos de confiabilidade pendentes, sem recriar avisos. Commits locais somente; nenhum push.

## Encerramento 0.175/0.176 e transferencia

- App0.176.0/build223/fonte18cf1f3 instalado; commits locais758929c e18cf1f3, sem push. Parametros DSH, modelo solicitado/diario e leitor2 entregues. 40testes/5suites,28/2suites e6temporais focados PASS; sobreposicao nao somada.
- SQLite1DSH/TOTAL72.157/17colunas eBLOBs5+5 preservados; manifesto65.904=SQL,failedTools vazio,quick_checkOK; preferencias iguais semanticamente. About/X e aviso temporal113 presentes naGUI;113nao recontadoSQL nestaetapa.
- CodeRabbit1minor corrigida, null-zero corrigido na leitura manual; hashes finais posteriores nao atestados pelo servico. Cursor/OMP nao executados por pedido de encerramento, nenhum pacote enviado.
- P26: diarioDSH sem fonte nao recebe backfill offline de metadata; zero linhas desse tipo no arquivo pessoal. P25 nao reproduzido na recarga/carga inicial, causa nao isolada.175Devin/59aliases e pendencias anteriores preservados.
- Relatorio VALIDACAO_0.175_0.176.md, evidencia EVIDENCIAS_0.175_0.176.json. Proxima atividade transferida ao usuario/Claude: docs/HANDOFF_CLAUDE_0.176.md. Escopo encerrado a pedido, sem novas revisoes/scanners/suite completa.

# TokenGraph — handoff e ordens do produto

## Continuacao 0.174 - rotulos verticais

- dc35bef, 0.174.0/build 221 instalado em /Applications, arm64, assinatura/hash/About/X conferidos. Eixos de modelo e ferramenta usam prevencao nativa de colisao; barras/valores/nomes acessiveis conservados. Legenda PNG usa WrapLayout existente; GUI conserva rolagem horizontal.
- Seis testes focados/duas suites, lint do arquivo e diff check PASS. Quatro renders sinteticos finais 560/1100 pontos, 14 valores iguais antes/depois; GUI real densa sem sobreposicao e quatro totais DeepSeek iguais ao SQL. Core/leitores/schema nao alterados.
- 5.216 DeepSeek/chaves/17 campos e dez BLOBs legados intactos. Manifesto 65.434=SQL, failedTools vazio, quick_check OK. Hoje/preferencias restaurados semanticamente por Undo. About durante carga teve captura trocada para janela principal; captura correta e X apos carga conferidos, causa inicial nao isolada.
- CodeRabbit findings 0/completed_with_warnings, hash mudou durante revisao; nao e atesto final. Sem nova chamada Pi/OMP, suite completa/scanners/apagamento de fontes/push. P23 entregue no escopo observado; demais limites preservados em VALIDACAO_0.174.md/EVIDENCIAS_0.174.json.
- Proxima atividade: reproducao dirigida About/carga e evidencia individual dos aliases incertos. 59 DeepSeek incertos, 175 Devin e fila ampla continuam parciais.

## Continuacao 0.173 - versoes DeepSeek e evidencia SQLite

- Fonte5821f9b,0.173.0/build220 instalado /Applications, arm64, assinatura/hash/About/X conferidos. V4.0 Flash/V4.1 Flash/V4.0 Pro separados por nome/rota/data; Pro nao recebe redirecionamento antigo retirado. Alias antigo nativo no dia10/09 fica transicao, sem inventar hora. Regra verificada ate06/10;59registros sem versao unica comprovada preservados.
- SQLite continua historico ativo: original/raw/metadata desconhecida preservados; modelResolution versionada e tres colunas virtuais. Resolucao apos merge e dentro da transacao; migracao de todo historico sem fontes atualiza backup. Chaves/fingerprints nao mudam por rotulo. Captura tecnica ampliada; campos nunca capturados exigem fonte existente.
- 184 testes focados/dez suites0.741s, followup dez testes0.131s, strict lint18Swift/diff check PASS. Copia717.651linhas/hash imutavel;5.216DeepSeek/TOTAL1.554.460.617 iguais; segunda migracao sem mudanca. DB real chaves/17campos DeepSeek e dez BLOBs intactos, manifesto65.050=SQL/quick_checkOK; Codex mudou durante leitura e failedTools preserva falha/snapshot anterior.
- GUI quatro valores DeepSeek iguais ao SQL; V4.1off conserva V4.0/Undo, Hoje/preferencias restauradas semanticamente. CodeRabbit sete sugestoes triadas/completed_with_warnings; nao atesta hash final. Duas chamadas Pi/GLM/Kimi timeout260s, zero novos pareceres, revisao externa parcial. Sem suite completa/scanners/apagamento de fontes/push.
- VALIDACAO_0.173.md/EVIDENCIAS_0.173.json registram provas e limites. Sobreposicao de labels verticais com muitos pinos observada e pendente. Proxima atividade: slice visual e evidencia individual para aliases incertos; fila ampla/Devin/fontes/perfil continuam parciais.

## Continuacao 0.172 - qualidade temporal visivel

- 941c426 / 0.172.0/build 219 instalado em /Applications, arm64, assinatura/hash/About/X/export conferidos. F14: timePrecision nao individual ou ausente produz aviso memoizado na selecao, no painel e nos dois PNGs; Indicadores recompostos pelo historico. Status do pipeline nao recebe qualidade temporal e nao bloqueia novas importacoes.
- 71 testes focados/quatro suites, strict lint/diff check PASS. CodeRabbit fontes completed/zero findings; testes zero findings/completed_with_warnings, parcial. GLM/Kimi suplemento PASS; hashes iguais ao fonte instalado. VER VALIDACAO_0.172.md/EVIDENCIAS_0.172.json para limites e provas.
- GUI semana 384/dia 97, ambos iguais ao SQL; Undo restaura semana/384. Manifesto 64.835 igual ao SQL, failedTools vazio, quick_check OK. 175 Devin/TOTAL 21.840.364/vinte campos iguais ao baseline; preferencias semanticamente iguais, sem restauracao manual.
- Persistencia continua SQLite; nenhuma data/identidade redistribuida. Proxima atividade: proveniencia individual/camadas com evidencia. Pendencias amplas preservadas no backlog. Render estreito 500 pontos nao validado; refinamento do titulo de ressalvas legadas em Indicadores pendente. Sem push ou validacao pesada.

## Continuacao 0.171 - GUI nativa e gateway opt-in

- Build 218 / 0.171.0, fonte 7fc4333 instalado em /Applications, arm64, assinatura/hash/abertura conferidos. Correcoes opt-in OpenCodex/activeEvents/caches, SQLite e inventario preservados. Selecao explicita existente continua valendo; disabled prevalece.
- Retificacao: a afirmacao anterior de OpenCodex desligado era incorreta. O padrao o ligava por dados no periodo. Novo default exige selecao explicita, sem deduplicar por vetor ou aposentar registros. Politica para cliente/gateway explicitos juntos continua parcial.
- GUI 217: About X/Esc, Devin off atraves dos periodos, semana propria versus mes global, Log em dois empilhamentos e seis passos de Desfazer. GUI 218: About 0.171/X; gateway off/on/Undo e diferenca de 1.724.070 igual ao SQL. Sete valores exatos por build iguais ao SQL; manifesto 64.422 igual ao SQL / quick_check OK. Escolhas restauradas; inventario descoberto e ordem de Set diferem do backup.
- 53 testes em 7 suites, lint e diff check PASS. CodeRabbit: 4 arquivos, 0 issues, outcome completed. Suplemento externo GLM/Kimi PASS; total de 12 pareceres, 8 PASS / 4 inconclusivos conservados. Teste antigo SelectionObservation alinhado ao F12, validado localmente e fora desses pareceres.
- 175 Devin / TOTAL 21.840.364 / hash dos 20 campos preservados; inventario de 150 SQLite sem nova ponte identidade/horario. Sem fontes novas comprovadas nao redistribuir tempo, nem certificar historico. Fontes Kimi/MiniMax/Claude Desktop/gooeypi e perfil prolongado continuam na fila.
- Relatorios VALIDACAO_0.171.md/EVIDENCIAS_0.171.json; screenshot About versionado, graficos pessoais locais. Sem suite completa, scanners, novo SIGKILL, perfil de horas, energia/hardware ou outras plataformas. Commit de codigo 7fc4333 e fechamento documental local, sem push. Proxima atividade: proveniencia individual e politica de camadas com evidencia.


## Fila e consistencia 0.170 - historico

- Fila recuperada: 23 registros humanos do historico e dez turnos do anexo, sem lacunas nesse material. docs/FILA_PEDIDOS_RECUPERADA.md/.json conservam pedidos, ambiguidades e contratos indiretos.
- Doze falhas reproduzidas corrigidas no codigo: identidades/contextos, cobertura entre sessoes, overflow, manifesto, corte de modelos, periodos proprios, barras log, rotulos, eixo numerico, IDs Pi, modelo Pi retornado e selecao global explicita. Texto Visivel tambem corrigido. Schema 2/snapshot 18 preservados; versao Pi 2 invalida somente sua fonte.
- Pi 235ec52: responseId/parentId no JSON tecnico, sessao do header por arquivo sem substituir IDs explicitos, requestID separado. 64 testes/oito suites PASS. Teste de overflow b76c183 agora prova SUM com manifesto valido; oito metodos/duas suites PASS. Strict lint e diff check aprovados, sem suite pesada/scanners nesta rodada.
- Tres passagens externas focadas concluiram seis mensagens reais GLM/Kimi: dois PASS/quatro INCONCLUSIVO. Oito casos de triagem local passaram; corrida TOCTOU nao reproduzida permanece condicional. CodeRabbit anterior tres deltas sem issues; retry graficos completed_with_warnings com sete observacoes (cinco trivial/duas minor), triadas. Suplemento IDs Pi leitor 1 dois PASS; suplemento final leitor 2/selecao global dois PASS. Total dez pareceres, seis PASS/quatro inconclusivos. CodeRabbit Core final findings 0 com outcome completed_with_warnings, quatro Sources e testes excluidos. Pareceres nao certificam todo historico ou correcoes posteriores ao pacote.
- Confronto pessoal readonly: zero chaves antigas perdidas; cinco BLOBs e 175 Devin incertos intactos. Horarios auxiliares Devin atualizados sem alterar data escolhida/contadores; sete valores AX iguais ao SQL no corte observado, sem serem total global. Pi/OpenCodex tem correlacao forte cliente/gateway, sem ID compartilhado; OpenCodex desabilitado, sem dupla soma GUI desses pares. Nao aposentar por vetor.
- Build 215/fonte 0ef70a5 instalado, arm64, assinatura/hash conferidos. Build 216/fonte 3e39c1c instalado, assinatura/copia conferidas; importacao normal enriqueceu 1.722 Pi sem mudar chaves/17 campos basicos. Quinze IDs de resposta/sessao conferem exatamente; manifesto 63.542 igual ao SQL, zero failedTools, cinco BLOBs/preferencias intactos. Proveniencia responseModel corrigida no 74999dd/leitor Pi 2; modelo selecionado separado da resposta e historico explicito conservado. Periodo global 168af2a conserva vazio/subset; validacoes 71 testes/nove suites Pi e 69 testes/14 suites global PASS. Build 217/fonte ad93ded instalado, arm64, assinatura/copia conferidas; importacao normal e confronto pessoal concluidos. Confronto 217: 1.722 Pi iguais por campo, 236 rotulos declarados pela resposta / 1.486 sem prova do modelo do servidor, manifesto 63.785 igual ao SQL, zero failedTools, BLOBs/preferencias intactos e 175 incertos preservados. GUI/About/periodos e screenshots pessoais bloqueados pelo Mac; renders reais sinteticos nao os substituem.
- Fechamento documental em commit local. Proxima atividade: desbloqueio manual para GUI/About/periodos; fontes/SQLite Pi ja conferidos. Limites historicos exigem novas provas. Commits locais somente, sem push/branch/PR/worktree/merge/reescrita. Ver docs/VALIDACAO_0.170.md e evidencias; secoes anteriores preservadas como historico.

Documento canônico para agentes e humanos. Em caso de dúvida, **este arquivo manda** sobre improvisação. Interface em pt-BR. Sem travessão (em dash) em UI ou títulos.

## Alocacoes da importacao 0.169 - historico

- App 0.169.0/build 213, fonte 1d92250, instalado em /Applications/TokenGraph.app, arm64. Assinatura deep/strict e SHA-256 da copia 5bddd79b127d612c76dd9583c9c065a38ac0b7e9d34903c71074ddeda9cb80cf conferidos. About/versao/X/Fechar e recarga observados; preferencias iguais em bytes. Commits somente locais, sem push.
- Temporarios JSON reproduzidos e corrigidos em seis escopos existentes: validacao de evidencia/horario, dois callbacks SQLite, preservingMetadata e capture. Contratos de dados e SQL conservados. Snapshot mais historico congelados: pico 1.828 MB para 739 MB, final 1.819 MB para 189 MB; 58.968/293.722 eventos e hashes de todos os campos Codable iguais. Esse controle mede o delta de validacao.
- Quatro caminhos adicionais sinteticos, 12 processos/3x4.000 chamadas/19 contratos iguais, patch real sem pool externo. Picos 99,30/25,08/265,91/109,07 MB para 3,70/3,80/4,23/3,83 MB. CPU raw +9,8% em uma amostra curta, sem garantia estatistica. 247 testes/26 suites e 103/11 suites PASS com sobreposicao; lint zero, tres revisoes CodeRabbit sem issues. Seis pareceres Pi/GLM e OMP/Kimi em tres passagens; ultimo PASS restrito ao escopo medido.
- GUI final: 302 amostras/302,20 s, uma recarga; pico de vida 1,616 GB, footprint final 427 MB/RSS 1,856 GB, CPU de recuperacao 0,0067% de um nucleo. Fontes vivas e readiness esparsa nao provam latencia exata ou causalidade entre builds. Perfil intermediario 212 separado. Perfil de horas, suite completa, scanners pesados e novo SIGKILL pessoal nao executados.
- Relatorio docs/VALIDACAO_0.169.md e evidencia docs/EVIDENCIAS_0.169.json. P2: stacks da GUI, parses anteriores a capture, arquivos inteiros e ClaudeResponseCopies ainda sem repro propria. P1: 175 Devin incertos permanecem preservados/nao reatestados. P3: tooltip Visivel continua no backlog. Importacao depende do processo, backup diario, nenhum daemon. Secoes 0.168 seguintes sao historicas.

## Perfil GUI Release 0.168 - historico

- Perfil real de 693,417 s/692 amostras, duas recargas no app instalado build 211/fonte 44a49c4. Footprint pico 4,042/4,390 GiB; recuperacao final 1,767/1,620 GiB; CPU repouso/recuperacao aproximadamente 0,10% de um nucleo. Sem crescimento progressivo entre esses dois finais; degrau frente ao basal 0,936 GiB e causa continuam abertos. RSS e footprint distintos. Fontes vivas e readiness AX observada nao provam latencia exata ou ausencia prolongada de vazamento.
- Cinco BLOBs originais/155.053.995 bytes examinados readonly: 346 representacoes candidatas das 175 linhas possuem somente sete campos basicos, nenhuma omissao metadata/ID pelo decoder confirmada. Correspondencia individual e reatesto continuam inconclusivos, sem alterar consumo ou inventar identidade.
- Pi/GLM e OMP/Kimi concluiram exit 0/stop, contratos de medicao e limites PASS, causa INCONCLUSIVA. Erros numericos/inferencia dos pareceres rejeitados contra a evidencia local. Conferencia offline e GUI executadas; nenhum patch, novo build, suite completa ou scanner pesado nesta continuacao.
- Relatorio docs/PERFIL_GUI_0.168.md e evidencia duravel docs/EVIDENCIAS_PERFIL_GUI_0.168.json. Commits somente locais. P2 proximo: alocacoes/workload congelado para localizar pico/fragmentacao; P1: nova prova individual para historico incerto. Perfil de horas, energia e outras plataformas permanecem sem certificacao.

## Identidades historicas e caches integrais 0.168 - historico

- App 0.168.0/build 211 instalado em /Applications/TokenGraph.app, fonte 44a49c4, arm64; assinatura deep/strict e copia SHA-256 df71eb710d47dfe436fd675cf06fbf37aaea280b7eb85ec64b38d463ca190b9f conferidas. About/versao/X/Fechar e preferencias preservadas. Commits somente locais, sem push.
- Perda confirmada na gravacao historica direta sem legacyImport: sessoes A/B com fingerprint igual viravam TOTAL 10. Planejamento agora inclui historicos com anonimos; fallback ordinal removido. Duas linhas/TOTAL 20, replay/ordem e descritor corrente conservados. Migracao pelo leitor e BLOB-only ja passavam antes do patch; nao confundir os caminhos. Schema 2/snapshot 18/reader 3, sem novo replay integral.
- Retificacao 0.167: legacy_blobs comparava descritores sem eventos. Prova integral atual em usage_legacy_snapshots.content: cinco BLOBs/155.053.995 bytes SHA iguais entre baseline/primario/backup e antes/depois 211.
- Conferencia pessoal: 711.158 chaves anteriores conservadas, 40 colunas comparadas; 369.088 legados e 175 Devin incertos identicos. 449 adicoes provadas: 344 Codex/43.166.076 tokens e 105 Devin/14.021.597 tokens; outros 17 agregados intactos. 1.353 horarios auxiliares mudaram no produtor, comprovados nos snapshots antigo/novo; horario da resposta/modelo/contadores intactos, nenhum campo tecnico removido. O espelho atual acompanha esse valor auxiliar novo; anterior permanece no baseline readonly.
- 202 testes/21 suites PASS; fixture ampliada antigo primeiro passou em duas funcoes/seis casos. Pi/GLM e OMP/Kimi PASS nos contratos do pacote; migracao externa limitada ao delta, replay completo validado localmente. CodeRabbit Sources completed_with_warnings/uma sugestao trivial nao aplicada; Tests completed/uma sugestao corrigida. Nao declarar zero issues.
- Relatorio docs/VALIDACAO_0.168.md e evidencias docs/EVIDENCIAS_0.168.json. Os 175 incertos/perfil prolongado continuam parciais; backup diario, importacao depende do processo, nenhum daemon. Perfil curto e investigacao dos originais concluidos na continuacao acima; estabilidade prolongada e novas provas de identidade continuam pendentes. Secoes seguintes historicas.

## Confronto de fontes e controles 0.167 - historico

- App 0.167.0/build 210 instalado em /Applications/TokenGraph.app, origem 922967b, arm64; assinatura deep/strict e copia conferidas. SHA-256 7ca5a0ec06446567ca9d0e43e4a3b574ebe12db14824e9e71c6eb889f891c1d8. About/versao/X observados; Fechar confirmado. Preferencias semanticamente iguais ao baseline: sete dias, modelos 8/ferramentas 6. Commits somente locais, sem push.
- Leitor Devin 3: modelo comprovado por resposta/dimensao; papel auxiliar conserva contexto da sessao separado. Evidencias tecnicas originais conservadas; solicitado recuperado de prova explicita. Auxiliares legados conciliados somente por escopo unico, vetor e gerador comprovados. Horario corrigido nao permite promover vetor divergente; historico ambiguo conserva identidades/consumo e informa incerteza. Schema 2/snapshot 18 e cinco BLOBs legados conservados; persistencia ativa SQLite.
- Intervalos conservam horas repetidas, transicoes de meia hora e meia-noite inexistente. Limite zero mostra somente fixados; zerados obedecem ao controle. Skills usam periodo global e cache por tipo; periodos proprios correntes reancoram. TOTAL acompanha ferramentas selecionadas; Outros explica series/modelos fora do corte.
- 294 testes focados/17 suites, SwiftLint strict dos arquivos alterados e diff check PASS. CodeRabbit delta 01818eb..922967b: quatro fontes/duas fixtures, completed/exit 0/zero issues. Familias externas reais: Cursor/Grok, Pi/GLM 5.3 e OMP/Kimi K3; passagens FAIL produziram repros corrigidos. Pi e OMP concluiram PASS nos tres contratos finais, sem auditoria integral do repositorio ou dados pessoais. Tentativas falhas nao contam como parecer.
- Prova local: 16.861 respostas Devin congeladas e 1.707 Pi confrontadas com fontes, SQL e Swift; 56 combinacoes de periodo/selecao. Janela pessoal de dez minutos: 127 Devin/16.575.800 tokens, somas por minuto iguais. 175 registros Devin/21.840.364 tokens sem prova propria continuam preservados e nao reatestados. Outras fontes nao receberam nova certificacao integral por minuto. Ultimo postcheck: 17.014 respostas Devin atuais conferidas; uma posterior explica lag. Delta Codex 240 identidades/28.905.960 tokens comprovado em quatro JSONL; demais 17 ferramentas sem mudanca dos agregados. Detalhes no relatorio.
- Backup SQLite diario, nao espelho simultaneo. Importacao continua enquanto o processo existe; fechar janela conserva processo, Sair encerra. Nenhum daemon foi adicionado. Suite completa, scanners pesados, novo SIGKILL, perfil prolongado e outras plataformas nao executados nesta rodada.
- Relatorio docs/VALIDACAO_0.167.md e evidencias docs/EVIDENCIAS_0.167.json. Proxima atividade: perfil controlado Release e novas provas para historico incerto. Secoes seguintes sao historicas.

## Sincronismo de selecao e periodo 0.166 - historico

- App 0.166.0/build 209 instalado em /Applications/TokenGraph.app, origem 29567bd, arm64, assinatura deep/strict PASS, SHA-256 1015500be0cbf204ed3474e3eac858380a281c210016ac530c98e2355915fccb igual ao pacote. Commits locais, sem push.
- Agregacoes memoizadas registram dependencias de events/settings mesmo com cache quente. Inventario, cores e eventos ativos tambem preservam observacao. Skills aplicam periodo, selecao de ferramenta e modelos desligados, com alias mimocode para Mimo.
- Volta a Personalizado restaura datas salvas. Mudanca de periodo sincroniza ferramentas habilitadas na selecao dos paineis e persiste o layout; desligadas permanecem excluidas. Undo/redo e periodo proprio preservados.
- Cinco repros RED/13 falhas; oito testes novos com 17 entradas de cache; 225 testes focados/oito suites e lint dos cinco arquivos PASS. Suite completa e scanners pesados nao executados nesta rodada. CodeRabbit parcial: quota antes da analise, nenhum parecer.
- GUI confirmou sete/trinta dias, duas semanas, modelo/ferramenta desligados, skills filtradas, Desfazer, datas personalizadas exatas e About 0.166.0. Preferencias completas semanticamente restauradas ao baseline; app deixado aberto em sete dias. Ver docs/VALIDACAO_0.166.md e docs/EVIDENCIAS_0.166.json.
- Proxima atividade: CodeRabbit no mesmo diff quando quota liberar; perfil prolongado Release continua pendente. SQLite e leitores nao foram alterados nem receberam nova certificacao nesta rodada. Secoes abaixo sao historicas.

## Migracao e graficos 0.165 - historico

- App 0.165.0/build 208 instalado em /Applications/TokenGraph.app, origem 895050c, arm64, assinatura deep/strict PASS e SHA-256 8d1d53b0cf27bc4132c05f29d1abff767fe0b31be79a5b66bddf9a3dcaaaeabc igual ao pacote. GUI populada, About 0.165.0 e X/Fechar observados. CUA anterior foi substituido por MCP Kimi CU nesta conferencia; falha visual 207 nao e estado atual. Commits locais, sem push.
- SQLite pessoal antes da abertura: 708.435 linhas fisicas em principal/backup, integrity_check=ok, zero diferencas de eventos e tabelas de controle, zero chaves antigas ausentes e cinco BLOBs iguais ao baseline. Contagens/TOTAL ativos das 19 ferramentas preservados. Nenhum campo antigo ou chave de metadata/raw foi perdido ou alterado; preferencias identicas antes/depois da GUI. A abertura depois importou fontes vivas, corte separado da migracao; backup atualizado e confronto integral subsequente confirmou zero diferencas nas seis tabelas e 709628 linhas fisicas.
- Schema 2/snapshot 18 preservados. Reparo por BLOB/stamp com anonymous_scope_version 0 pendente, 1 concluido, -1 erro determinista e anonymous_scope_error. Replay nao altera descritor, ledger ou falha do arquivo atual. Todos os BLOBs historicos sao revisitados mesmo sem fontes originais; marcadores/eventos atomicos. SQLite e persistencia ativa; caches binarios completos sao evidencia, nao cache ativo.
- Matching anonimo preserva contexto e multiplicidade, com BFS iterativo compartilhado em colisao e reservas/flags de todo o caminho. Stamp/bytes conferidos antes de decodificar; BLOB vazio explicitamente armazenado. Hermes reativa residuo positivo mesmo com excesso em outra dimensao. Nove eixos com ancoras nomeadas resolveram Custom UnitPoint em 32 renders e execucao observada.
- 821 testes/71 suites, SwiftLint global strict, Semgrep 58 regras/141 Sources/parsing aproximadamente 100%/zero findings, Gitleaks Sources/Tests e diff check PASS. Tres SIGKILL efetivos em Release com rollback e retomada completos, sem kill pessoal.
- Reparo Release no clone 176,19 s; recarga 1,76 s. Reparo pessoal 202,56 s; recarga 1,92 s. RSS/peak altos no primeiro reparo; nao declarar desempenho global ou ausencia de vazamentos. Um clone Debug atingiu timeout, permaneceu integro/pending e nao contou como PASS.
- Passagens externas Claude/Gemini/Grok e CodeRabbit apontaram defeitos corrigidos. Pacote final: Gemini PASS, Grok UNVERIFIABLE sem findings; Opus/Sonnet quotas e MiniMax deadline, sem parecer. CodeRabbit delta final zero issues publicadas com unverified findings em Sources; nao e aprovacao limpa. Modelos externos receberam apenas codigo/fixtures sanitizados, nunca bancos/logs pessoais.
- Relatorio docs/VALIDACAO_0.165.md; evidencias docs/EVIDENCIAS_0.165.json e docs/EVIDENCIAS_MODELOS_0.165.json. Conclusoes antigas de completude da migracao e os dois harnesses ligados a objetos Swift antigos foram descartados. 175 registros Devin sem prova propria e historico sem fonte recuperavel permanecem explicitamente nao reatestados.
- Proxima atividade: medir memoria/importacao prolongada em Release e obter novas provas para registros antigos, sem inferir tokens, identidade ou horario. Nenhuma correcao confirmada de contagem/horario desta rodada pendente. As secoes abaixo sao historicas.

## Base e fontes 0.164 - historico

- App 0.164.0/build 207 macOS arm64 instalado em `/Applications/TokenGraph.app`, codigo `40d667e`, assinatura deep/strict PASS e SHA-256 igual ao pacote. Commits somente locais, sem push. GUI 207 nao certificada: servidor CUA falhou com -10005, inclusive apos reset.
- SQLite schema 2/snapshot 18, 20 colunas virtuais consultaveis de identidade/modelos/raciocinio/custo/duracao/proveniencia. Captura original sanitizada separada de raw historico enriquecido; nulls preservados. Linha final apos merge validada antes do COMMIT. Fluxo ativo SQLite; cinco caches antigos sao evidencias BLOB, nao cache ativo.
- Banco pessoal migrado: 670.055 linhas fisicas em primario e backup, zero diferencas de registros/estados, integrity_check=ok. Baseline pessoal tinha 668.408 linhas; zero chaves antigas ausentes e zero BLOBs legados alterados. Preferencias identicas. 55.495 provas de campo temporal conferidas; historico sem prova propria continua explicitamente nao reatestado.
- Horario/identidade Devin da 0.163 preservados. Novas correcoes: campos Codex/Qwen/Zcode/OpenCodex, blocos Claude, modelo/precificacao de sessao Hermes, uma representacao Cursor incerta fora da soma com evidencia preservada, merge raw e indice de reativacao. Modelos de sessao, solicitado e efetivo nao sao intercambiaveis.
- Suite 801 testes/68 suites PASS, SwiftLint estrito zero alertas, Semgrep final 58 regras/114 Core/zero findings/parsing aproximadamente 100%, Gitleaks Sources/Tests zero findings. CodeRabbit CLI autenticado: revisao inicial 35 fontes/17 testes; diff final 3 fontes sem findings e 2 testes com duas sugestoes triviais de assertions, registradas no backlog.
- Claude Opus 5.5 low, Gemini 3.1 Pro low e Grok 4.6 off concluidos com PASS no mesmo pacote final sanitizado de Claude/guardas/raw. Nao e aprovacao do repositorio inteiro; tentativas falhas e finding Opus corrigido documentados. Skills de modelagem/migracao e coordenacao externa usados.
- Relatorio: `docs/VALIDACAO_0.164.md`; provas: `docs/EVIDENCIAS_BASE_0.164.json` e `docs/EVIDENCIAS_MODELOS_0.164.json`. As conclusoes antigas de cobertura integral de metadados ficam superadas pelo confronto desta rodada.
- Proxima atividade: recuperar conferencia visual quando CUA responder e medir custo da leitura Zcode em Release. Historico sem fonte restante, agregados sem horario individual, energia/hardware e outras plataformas nao certificados. As rodadas abaixo sao historicas.

## Horarios e persistencia 0.163 - historico

- App 0.163.0/build 206 macOS arm64 instalado em `/Applications/TokenGraph.app`, codigo `e8969b4`, assinatura deep/strict PASS e SHA-256 igual ao pacote. GUI/contagens/periodo completo e fechamento do About conferidos. Somente commits locais, sem push.
- Devin usa horario proprio de `chat_message.metadata.created_at` e identidade session/message. O horario de materializacao do node agrupava indevidamente respostas; 39.747/40.924 linhas identificadas tinham desvio superior a um minuto. Conclusoes temporais da 0.162 ficam superadas: conferir node/vetor nao comprovava horario/unicidade da resposta.
- Na conferencia final, 16.273 respostas Devin bateram por identidade/data/vetor com o produtor; 175 registros antigos/TOTAL 21.840.364 sem prova propria permanecem preservados com aviso. MiniMax: 119 chamadas unicas, 26 copias de snapshots aposentadas com prova exata de origem, mantendo snapshots exclusivos e contexto. Identidades historicas bloqueiam ambiguidades e nao fabricam prova de arquivo ausente.
- SQLite schema 2/snapshot 17, primario e backup iguais/integrity_check=ok; nenhuma chave fisica antiga removida, cinco caches legados completos preservados com hashes, preferencias identicas ao baseline. Fluxo ativo grava SQLite; plist com destinos explicitos e compatibilidade/testes, nao duas copias binarias ativas.
- Intervalo pessoal 12:21:10.828828 ate 12:31:10.828828: Devin: 127 eventos/TOTAL 16.575.800; MiniMax: 11 eventos/TOTAL 714.088 coincidem em fonte/SQLite/GUI. Rotulos compartilhados mostram segundos/fracao sem mudar filtros ou preferencias. Hover usa um intervalo resolvido. Regravar raw identico preserva nulls e bytes, inclusive via helper.
- Suite 748 testes/60 suites PASS, SwiftLint global zero alertas, Semgrep por escopo, 58 regras/zero findings/zero erros, Gitleaks Sources/Tests zero findings. Quinze ensaios de interrupcao passaram: 11 SIGKILL efetivos e quatro gravacoes concluidas antes do sinal; nenhum kill pessoal. Aberturas e Quit normal conferidos. Memoria/hardware/plataformas nao certificados universalmente.
- Tres familias externas tiveram resposta PASS:Claude Opus 5.5 low/Gemini 3.1 Pro low no pacote backend selecionado e Grok 4.6 off em pacote reduzido. Tentativas falhas preservadas sem contar aprovacao; rotulos posteriores do build 206 tiveram testes/revisao interna. CodeRabbit e skills utilizados; detalhes de escopo/limites em `docs/EVIDENCIAS_MODELOS_0.163.json`.
- Relatorio atual:`docs/VALIDACAO_0.163.md`; provas agregadas:`docs/EVIDENCIAS_TEMPO_0.163.json`. Aliases Zcode preexistentes tambem foram reaplicados em fullsave, com vetores/correspondencias preservados e linhas mantidas; nao prometer contagens globais de outras ferramentas imutaveis.
- Proxima atividade: obter prova propria dos registros incertos e acompanhar alteracoes de schema do produtor. As rodadas abaixo sao historicas.

## Rodada local 0.162 - historico

- App 0.162.0/build 202 macOS arm64 instalado em `/Applications/TokenGraph.app`, codigo `f6a0eef`, assinatura deep/strict e SHA-256 iguais ao pacote. GUI e About capturados; X/Fechar acionado e fechamento confirmado. Commits somente locais, sem push.
- SQLite canonico schema 2/snapshot 15. Primario e backup pessoais integros/sincronizados na conferencia: 320.493 visiveis/TOTAL 118.755.519.071. Cinco caches antigos completos em BLOB, 155.053.995 bytes e hashes preservados. 38.129 promocoes Devin contabilizadas; zero registros anteriores sem correspondente. 1.522 representacoes incertas permanecem arquivadas fora da soma, com aviso.
- Cutoff legado fixo em v13; Devin usa session/node_id. Reservas anonimas anteriores aos IDs, proveniencia compativel, metadata preservada e recuperacao delimitada de ciclos Zcode. Repetir IDs conhecidos nao consome outra chamada anonima. Novos indices reduzem 5.000 promocoes de 15,9 s a 234 ms; grupos intercalados tambem passaram.
- Suite completa: 713 testes/55 suites PASS; SwiftLint global zero alertas, API publica preservada. 15 ensaios do writer passaram: 11 SIGKILL efetivos e quatro processos terminados antes do sinal. Semgrep final nove arquivos/58 regras/zero findings; parsing global parcial permanece documentado.
- Tres passagens anteriores tiveram nove respostas reais Claude/Gemini/Grok. Fechamento atual teve cinco respostas validas, incluindo Gemini PASS do pacote final; ultimas tentativas Claude/Grok falharam por quota/conexao, sem contar como aprovacao. CodeRabbit e revisao independente utilizados; limites preservados.
- Preferencias primarias/previous semanticamente identicas ao baseline apos restauracao de acao AX temporaria, com backup timestamp. Importacao pertence ao Store: fechar janela conserva o processo; Quit termina, sem daemon. Ausencia visual da janela apos fechamento nao certificada pela automacao CUA.
- Relatorio completo e evidencias: `docs/VALIDACAO_0.162.md`, `docs/EVIDENCIAS_MIGRACAO_0.162.json`, `docs/EVIDENCIAS_MODELOS_0.162.json`. Pendencias limitadas a dados sem prova, ambientes e verificacoes nao certificados em `RECOVERY_BACKLOG.md`. As rodadas abaixo sao historicas.

## Rodada local 0.161 - historico

- Schema SQLite v2 com importacao de todas as origens/carimbos e BLOBs integrais dos caches antigos. Funcionamento normal grava SQLite; cinco arquivos pessoais (incluindo snapshot historico completo) foram preservados byte a byte, com primario e backup integros. Migracao legada acrescentou apenas seis registros/245.946 tokens. A abertura leu fontes atuais e acrescentou 3.025 registros nativos; estado conferido 312.548/TOTAL 117.857.582.344. A quinta origem nao alterou esse consumo.
- Identidades e produtores distintos preservados; legado coberto e incerto permanece arquivado fora da soma. Existem 1.522 representacoes incertas e um aviso persistente; nao inventar consumo adicional. Abertura estrita e retry protegem historico nao carregado.
- Recuperacao retomavel com hashes MAIN/WAL, estagio validado e locks; preferencias copiadas atomicamente, com protecao de parciais/previous invalido e evidencia por conteudo. Saldo Hermes conciliado por sessao.
- Tres passagens externas, nove respostas reais de Claude/Gemini/Grok, CodeRabbit e confrontacao independente. 687 testes e 15 SIGKILL passaram. SwiftLint global permanece falhando (574 alertas/41 erros); parsing Semgrep parcial. Metadados e respostas finais sanitizadas em `docs/EVIDENCIAS_MODELOS_0.161.json`.
- Build macOS arm64 0.161.0/b201 instalado em `/Applications/TokenGraph.app`, origem `0361b96`, assinatura e hashes iguais. About/AX confirmou versao e Fechar; captura e clique final dependem de desbloqueio manual do Mac. Preferencias mantiveram hash. Evidencias/limites em `docs/VALIDACAO_0.161.md`. Somente commits locais sem assinatura; sem push.

## Rodada local 0.160

- Persistencia agora usa historico SQLite proprio em `usage.sqlite3`, separado do indice das fontes atuais. WAL/FULL, schema v1, snapshot v13, transacao por lote e backup em `.tokengraph/usage-backup.sqlite3`. Fonte removida nao apaga consumo importado; agregados substituidos ficam arquivados sem dupla soma.
- Reasoning, cache read/write, modelo solicitado/servido/origem, identidades, proveniencia, duracao, custo e uso bruto limitado sao opcionais e preservados quando fornecidos. Metadados parciais nao apagam campos anteriores. Modelo selecionado nao prova modelo servido.
- Preferencias com leitura estrita, backup/recuperacao registrados, gravacao imediata e conflito entre instancias. Overflow e dados invalidos viram erro; fila de bootstrap, remoto seletivo, cancelamento e retry de save foram estabilizados. Importacao pertence ao Store: fechar janela conserva o processo; Quit termina, sem daemon externo.
- Fontes SQLite usam uma transacao de leitura por callback e nao abrem a fonte READWRITE. O antigo fallback READWRITE/query_only descrito na 0.154 foi substituido. Banco checkpointado sem WAL/journal admite copia temporaria somente com stamps estaveis e quick_check.
- Reconciliacao parcial consulta o historico em seis ferramentas. Hermes inclui rota de cobranca na identidade; Devin distingue mensagens do mesmo request; Bito sem chave unica usa chave anonima. OpenCodex preserva IN/OUT inclusivos sem adicionar cache/reasoning outra vez.
- 626 testes em 49 suites e 15 interrupcoes do writer isolado passaram. Dados pessoais anteriores foram preservados e migrados, incluindo snapshot de 305.327 eventos que o app antigo depois reduziu a 70.821. Evidencias, limites, commits locais e entrega em `docs/VALIDACAO_0.160.md`. SwiftLint global permanece falhando; sem push.

## Rodada local 0.159

- Regra de esforco cumprida tambem para nomes entre parenteses: `Gemini 3.8 Flash (High)` aparece como `gemini 3.8 flash`. A lista fechada da 0.37 continua vigente; Flash, Pro, versoes e anotacoes desconhecidas permanecem distintos. Loader e eventos brutos nao mudam; cache de uso continua v12.
- Preferencias antigas em disabledModels e pinnedModels sao comparadas pelo nome base. Habilitar remove aliases; undo restaura a lista anterior. Skills tambem agregam modelos normalizados em eventos de cache antigo, uma vez por nome bruto distinto.
- 556 testes em 43 suites passaram; CodeRabbit revisou 31 arquivos sem apontamentos nem avisos de conclusao. Lint global permanece com 179 alertas preexistentes, sem novos pares arquivo/regra.
- Build macOS arm64 0.159.0/b199 entregue em `/Applications/TokenGraph.app`, com backup, assinatura e SHA-256 iguais ao pacote local. About e fechamento conferidos; grafico real mostrou `gemini 3.8 flash`, TOTAL 3.001.799, preservando 56 eventos. Filtro Hoje restaurado apos conferencia temporaria de 7 dias. Evidencias e limites: `docs/VALIDACAO_0.159.md`. Sem commit ou push.

## Rodada local 0.158

- Copilot: fonte detalhada `~/.copilot/session-store.db`, tabela `assistant_usage_events`, incluindo WAL. IN ja inclui cache; OUT e canonico, sem soma de reasoning. CACHE inclui read e write. `session-state/*/events.jsonl` reconcilia shutdowns por segmentos start/resume; `data.db` fica como compatibilidade legada, sem soma paralela de historico coberto. Contadores invalidos geram erro; acumulados incoerentes geram diagnostico.
- DSH: sessoes `~/.dsh/sessions` e espelho desktop `dsh-home/sessions`, em JSONL ou JSONL Zstandard, com dedup por sessao/mensagem. Fonte `assistant/message.data.usage`; stream e ledger nao sao parcelas adicionais. Cache v5 fornece fallback diario para cobertura sem transcript medido, preservando o dia local. IN inclui cache separado; reasoning nao aumenta OUT. Pacote oficial `facebook/zstd` fixado em 1.5.7, estatico, sem executavel Homebrew.
- Codex: eventos modernos `token_usage_record` por response_id, com dedup local e entre arquivos. Notificacoes legadas continuam cobrindo os trechos restantes. Acumulados thread/turn, banco state e espelhos nao representam consumo adicional. `sourceEventID` e `codexModernFiles` persistem identidade e controle do cache; ranges estaveis continuam reutilizaveis. Se qualquer arquivo moderno anterior mudar ou desaparecer, o conjunto moderno e relido para recuperar espelhos e validar conflitos.
- `UsageSnapshot.currentVersion = 12`. Descoberta e stamps cobrem banco novo, WAL, eventos e sessoes comprimidas. Horario SQL com espaco preserva UTC e hora, em vez de virar meia-noite.
- Pesquisa anterior corrigida: tabela vazia, pasta Electron ou busca por nome nao provam ausencia global de consumo. Claude teve tres blobs Blink/V8/Snappy integralmente decodificados sem contador numerico nesses objetos; replay completo do LevelDB permanece fora do escopo. MiniMax tem schema SQLite de consumo vazio no snapshot. gooeypi usa PI/OMP com uso real, mas sem atribuicao exclusiva a GUI. Kimi continua sem contador comprovado nos registros examinados.
- Validacao: 549 testes em 43 suites, dois fusos, smoke real e tres passagens CodeRabbit. GUI 0.158 confirmada, cache v12 sem ferramentas com falha, inventario com 31 eventos Copilot e um DSH. Capturas obtidas apos resolver erro temporario do CUA e isolar as duas copias do app. Limites e evidencias: `docs/VALIDACAO_0.158.md`. Nenhum commit ou push faz parte desta entrega.

## Rodada local 0.157

- **Agy com modelo** (`AntigravityCLILoader.modeloDaNota`): o passo nao traz o modelo; ele vem da nota `<USER_SETTINGS_CHANGE>` com `Model Selection` que o CLI grava no transcript. A nota vale do passo em diante (por-registro). O corte do nome e em ponto seguido de espaco, senao o ponto da VERSAO ("Gemini 3.8 Flash") corta o nome. Medido no app: `gemini 3.8 flash (high)`, 56 eventos, TOTAL 3,0M = cru (312.457 + 2.671.720 cache; OUT 17.622).
- **REGRA que faltou cumprir (0.153/0.154)**: mudanca no que o LOADER produz exige subir `UsageSnapshot.currentVersion` (10 -> 11). O carimbo da varredura olha somente os arquivos aceitos, entao o cache antigo continuava valido e o dado novo nao aparecia — sintoma: ferramenta com totaiS certos e campo novo (modelo) vazio.
- Consequencia de metodo: validar o loader contra o ARMAZENAMENTO AUTORITATIVO (banco/tabela do app de origem) e contra o que o APP MOSTRA, nao contra a propria saida do transcript.

## Rodada local 0.155

- **Copilot com loader**: `~/.copilot/data.db`, tabela `sessions` (totais acumulados por sessao: `total_input_tokens`, `total_output_tokens`, `total_cached_tokens`, `total_reasoning_tokens`, `model`, datas ISO8601). Um evento por sessao datado no inicio; cache no IN, raciocinio no OUT (`CopilotLoader`, `UsageSources.extensions(.copilot) = ["db"]`). A pasta era varrida so por json/jsonl e o banco ficava de fora.
- **Codex desktop = mesmo `~/.codex`**: rollouts com `cwd` dentro de `Application Support/Codex` aparecem em `~/.codex/sessions`, entao app e CLI compartilham o armazenamento e o loader do Codex ja cobre os dois (verificado no disco).
- **Claude Desktop**: a conclusao antiga de ausencia local foi ampla demais. A 0.158 distingue metadados recuperados de contadores nao confirmados no escopo decodificado; nao houve prova de ausencia global.
- **Apps Electron**: a conclusao antiga foi corrigida na 0.158. Codex compartilha armazenamento do backend, DSH tem sessoes comprimidas, MiniMax possui schema de uso e gooeypi usa backends externos. A pasta do shell nao representa todas as fontes do produto.

## Rodada local 0.154

- `AntigravityCLILoader` sem SQLite: varre `brain/` com `contentsOfDirectory` (nao pula pasta oculta) e le `<conversa>/.system_generated/logs/transcript.jsonl`. O `conversation_summaries.db` fica so como carimbo. Medido no app: Agy = 56 eventos (os passos com token do transcript).
- Ferramenta em `disabledTools` nao aparece nem consome: `agy` estava la. Regra de operacao: ao reclamar de ferramenta invisivel, conferir `disabledTools` ANTES de investigar loader.
- Banco WAL sem `-shm` (mimo, agy) nao abre em somente-leitura: `SQLite.withDatabase` ja tem a reserva leitura-escrita + `PRAGMA query_only`, que recria o `-shm`; a leitura com `immutable=1` e o caminho de inspecao manual.

## Rodada local 0.153

- Agy (CLI do Antigravity) com consumo: raiz = `~/.gemini/antigravity-cli`; a varredura aceita SO o `conversation_summaries.db` (indice de conversas) e o `AntigravityCLILoader` le o transcript de cada conversa direto pelo caminho (`brain/<conversa>/.system_generated/logs/transcript.jsonl`) — o transcript esta em pasta OCULTA e `FileWalker` usa `skipsHiddenFiles`, entao a varredura nunca o alcancaria. Campos: `created_at`, `input_tokens`, `output_tokens`, `cache_read_tokens` (cache SEPARADO do input: `TokenExtractor` passou a aceitar `cache_read_tokens`/`cache_creation_tokens`). Testes em `AntigravityCLITests`.
- Ferramenta em `disabledTools` (preferencias) nao aparece na sidebar mesmo com loader correto — conferir antes de acusar o loader.

## Rodada local 0.151

- Automatico de LINHA deixa de usar o passo por DURACAO (um ponto por dia numa semana = 7 retas, desenho anguloso) e passa por `SampleInterval.automaticoParaLinha`: o passo MAIS FINO da escada que ainda cabe na largura (>= 12 pt por amostra — semana 6/6 h, 2 dias hora a hora, mes 12/12 h), NUNCA mais grosso que a regra por duracao (periodo longo nao piora). Nenhum valor inventado: mesmo dado real, passo menor, e a legenda "Cada ponto cobre X" acompanha. Vale para linha, acumulado, o PNG e o fallback direto.
- "Linhas por modelo" passou a receber `intervaloEfetivo` (lia `panel.bucketInterval` direto e ignorava a decisao unica do painel).
- O seletor Intervalo e POR PAINEL (conferido no `panelLayout`: cada painel guarda o seu `bucketInterval`).

## Rodada local 0.150

- Eixo X de LINHA pelo mesmo caminho da barra: o `AxisValueLabel` do Charts ancora pela ESQUERDA no tick, entao o texto de linha saia deslocado meia largura para a direita (medido: 7 de 7 rotulos depois da correcao a 0..1 px). O texto sai do `chartOverlay` com `position(forX:)`, com `Aggregation.labelsInStride` (stride pela largura: sem o AxisValueLabel o Charts nao faz mais a contencao de colisao) e limite de meia largura nas PONTAS (o tick de linha cai na borda do dominio).
- Legenda do "Linhas por modelo" com o respiro de 16 pt (era o unico grafico temporal sem ele desde a 0.146).
- "Sobre TokenGraph" (sheet) com X de fechar + Esc.

## Rodada local 0.149

- O grafico de BARRA reserva a faixa dos rotulos do eixo (8 pt abaixo do plot, `ChartTimeAxis.respiroDosRotulos`): o Charts nao reserva essa faixa (nao ha `AxisValueLabel`) e o rodape "Periodo:  ..." — item seguinte do VStack do painel — caia DENTRO dela, na mesma linha dos dias. Grafico de linha nao precisa (o AxisValueLabel reserva por ele). Medido: rotulos em 5,5..14,0 pt abaixo do plot; rodape passou de topo ~10 pt para 22,5..32,0 pt (8,5 pt de folga). Guarda `graficoDeBarraReservaAFaixaDosRotulos` (479 testes).

## Rodada local 0.148

- Rotulo de barra centrado: `ChartProxy.position(forX:)` e `value(atX:)` sao relativos a AREA DE PLOTAGEM, nao a view do grafico. O rotulo do eixo X de barra soma a origem do plot (`geo[proxy.plotFrame].minX`) antes do `.position(x:)`, como o hover ja fazia. Sem a soma, TODO rotulo saiu 30% da barra para a esquerda (medido na 0.147: -96,5 px em barra de 320 px at 2x; depois: +-0,5 px). Deslocamento constante entre painel estreito e largo = geometrico; deslocamento proporcional ao dominio = outro bug. Medicao obrigatoria: desvio do rotulo contra o CENTRO da barra no app rodando, nao no print.
- Guarda `rotuloDeBarraSomaAOrigemDoPlot` (478 testes). Mesmo modifier serve os graficos de barra e o Exportar PNG (painel de 1400 pt).

## Rodada local 0.117

- Heatmap no modo `brand`: a rampa e SEMPRE a do tema (`settings.theme.heatmapSteps(for:)`), com qualquer numero de ferramentas. A rampa derivada da cor de UMA ferramenta (em opacidades) foi removida: ela ignorava o tema e deixava a grade na cor da ferramenta (verde-agua do mimo em gruvbox/dracula/catppuccin). Teste cobre 21 temas x 6 conjuntos de ferramentas; `Palette.ramp` (mesma cor em opacidades) foi deletada.

## Rodada local 0.116

- Origens customizadas: `UsageSources.stampRoots` descarta so raiz IGUAL ou DENTRO de outra (a que CONTEM a canonica fica), e `usageSources.coveredSubroots` marca as canonicas dentro de uma origem extra para `ExtraJSONLLoader.loadWithCoverage(..., skipInside:)` pular — ler a origem sem pular contaria o mesmo arquivo duas vezes. Guarda de politica cobre o fio (`skipInside: cobertas`).

## Rodada local 0.115

- Skills por ferramenta usa a paleta de FERRAMENTAS (`Palette.distinctToolHexes`), nao a de modelos. Evento de skill sem data valida e ignorado com log, nunca datado em "agora".
- Rodape da sidebar compara e conta com o numero DESENHADO (`min(total, maximum)`), nao com o ajuste cru.
- Doc alinhada ao codigo: celula do heatmap e de altura fixa com largura esticada (`AGENTS.md` e o handoff); percentual dos modelos e sobre o total do periodo e `modelGrandTotal` nao e denominador.

## Rodada local 0.114

- Nome da skill do Codex sai da acao de LEITURA (`codexSkillName`), nunca de varredura do `item_json`. Hermes deduplicado (`active=0`); modelo vazio fora de `statsByModel`.
- Fuso: qualquer cursor de dia passa por `startOfDay` depois de somar (virada de horario de verao a meia-noite), hora de bloco de 6/12 h e hora de RELOGIO, `mondayStart` normaliza, sequencia de dias compara DIA e nao instante. Testes em `FusoHorarioTests` (America/Santiago).
- Heatmap: TODA rampa (inclusive `brand`) passa por `Palette.heatmapDisplaySteps(..., surface:)`; `surface` e a superficie realmente pintada (cartao no app, fundo do tema no export). Guarda `heatmapNuncaUsaARampaCruaDoTema`.
- Export: o corpo do painel nao tem moldura/fundo/esquema proprios (quem decide e `ChartExport`); janela de export fixa o esquema no ambiente; guarda de politica cobre `PanelCard`.
- Lista completa de achados e pendencias: `docs/REVISAO_PROGRAMACAO_2026-10-02.md`.

## Rodada local 0.113

- Nome de skill: `validSkillName` exige identificador (alfanumericos e `. _ : -`); placeholder `<nome>` de texto de ajuda, caminho citado em transcricao, aspas e espaco sao recusados. Cache de skills na regra 6 (descartado na primeira abertura).

## Rodada local 0.112

- Nome de skill: `validSkillName` exige identificador (alfanumericos e `. _ : -`); placeholder `<nome>` de texto de ajuda, caminho citado em transcricao, aspas e espaco sao recusados. Cache de skills na regra 6 (descartado na primeira abertura). A extracao por acao de leitura do Codex ja excluia o placeholder; o caminho JSONL era a porta aberta.

- Export PNG com DUAS opcoes no menu do painel ("com o tema" e "sem o tema, transparente") e um seletor "Exportar com" na janela de exportar graficos. `ExportMode`/`ExportCanvas` (Core) resolvem o fundo (tema ou nil) e o esquema.
- O export fixa o esquema no AMBIENTE (`.environment(\.colorScheme, ...)`): o `ImageRenderer` nao herda o esquema da janela, entao titulo, eixos e legendas saiam na cor do tema CLARO sobre o cartao escuro. `.system` segue o esquema em uso no app. Nunca usar a preferencia de esquema da view no export.
- Largura UNICA do PNG (`ExportCanvas.width`, 1400): o desenho dos paineis no modo export e a moldura usam o mesmo numero. Com duas larguras (1160 dentro de 1200) o conteudo passava da moldura e as bordas saiam cortadas.
- Heatmap no export: os insights vao ABAIXO da grade. Lado a lado, com a grade ja ocupando a largura toda, o cartao ficava com a sobra e as palavras quebravam letra a letra.
- Contraste da grade do heatmap ancorado no fundo do PAINEL (`theme.card`), nao no fundo da janela: o painel pinta `theme.card` e, nos temas em que ele difere do fundo, o fio do quadrado ficava na cor do proprio painel. `.system` e resolvido para o tema concreto do esquema (`Palette.resolvedTheme`), porque cor dinamica do macOS nao converte para sRGB e escapava da garantia. Minimo de 0.09 de luminosidade, com teste por tema (agora incluindo `.system`) exigindo 0.075.

## Rodada local 0.111

- Seletor de periodo: ordem unica em `PeriodPreset.allCases` com a regra "quebrado antes do ultimos X" (Hoje, Ultimas 24 h, Semana atual, Ultimos 7 dias, Ultimas 2 semanas, Mes atual, Ultimos 30 dias, Ultimos 3 meses, Ultimos 6 meses, Ano atual, Ultimos 365 dias, Personalizado). `weeks2` substitui `fifteenDays` (janela movel de 14 dias) e `migrated` traduz o preset aposentado.
- "Semana atual" usa `calendar.mondayStart(of: now)` a `now`, como os demais correntes.
- Ancora de segunda-feira unica: `Calendar.mondayStart` (Core) e usada pelo preset Semana atual, por `SampleInterval.floor` (semanas) e pela grade diaria do heatmap. Nunca recalcular `(weekday + 5) % 7` no meio do codigo.

## Rodada local 0.110

- Mouse over do mapa de calor preso a celula: `HeatmapCell.hover` (modelos e ferramentas mais usados do bloco, teto `HeatmapHover.maximumEntries = 8`, ordem de uso) e `spanStart`/`spanEnd` mostram o bloco real. O cartao mede o proprio tamanho, escolhe abaixo ou acima da celula, fica preso a largura da grade e nao captura o ponteiro. Regra: o cartao nunca recalcula a janela por fora da grade.
- Semanas: o piso de 1/2/4 semanas e SEMPRE `SampleInterval.floor` ancorado na segunda; `Aggregation.blockFloor` memoriza por indice so nas grades que coincidem com o epoch (hora e dia). Usar o quociente do epoch para semana (uma quinta) juntava dois pisos no mesmo slot e jogava segunda a quarta para a semana anterior, no grafico por ferramenta e na serie por modelo.
- Skills do Codex: `codexSkillName` exige acao `type = read` em `commandActions` e tira o nome do `path`/`command` dela; o caminho citado no conteudo lido (ou no comando) nao conta. Sem `commandActions`, vale o campo `command`.
- Banco de terceiros: `SQLite.withDatabase` abre SOMENTE-LEITURA primeiro (leitura-escrita + `query_only` como reserva para WAL sem `-shm`). Em leitura-escrita, o fechamento como ultima conexao checkpointa o `-wal` dentro do banco do dono e apaga os auxiliares. `withSnapshot` so copia em falha de ABERTURA (erro de SQL nao dispara copia de centenas de MB).
- `UsageSources.extraRoots` e a fonte unica das extras (dedupe nos dois sentidos, sem repetir raiz canonica), usado pelo complemento do `collect`; a varredura de raiz explicita aceita `json`/`jsonl` mesmo em ferramenta de banco.
- Bancos com versao no nome (`state_N.sqlite`, `thread_history_N.sqlite`): vale o maior NUMERO (`maiorNumerado`), nao a maior string.
- Fila de recarga carrega `pendingRemoteRefresh` junto de `pendingForcedRefresh`; `UsageRefreshIO.beforeRun` e o ponto de suspensao para teste deterministico da fila.
- Cache de skills ilegivel/nao gravado e falha de migracao de pasta logam em `AppLog`; falha de carimbo por ferramenta e de fonte de skill usam nivel de erro.

## Rodada local 0.109

- Barra de bloco (`Aggregation.barSpan` + `Aggregation.drawnRange`): a barra e sempre a mesma (85% do intervalo, centrada no bloco do calendario) e e desenhada INTEIRA. Quando o primeiro ou o ultimo bloco nao caem inteiros dentro do periodo, quem cede e o EIXO X, que recua/avanca ate a borda da barra (`drawnRange`), com 8 pt de recuo visual na ponta esquerda (`xDomainWithPadding`, so desenho). A grade do calendario e restaurada com `SampleInterval.floor` antes de posicionar, porque a data do primeiro bloco chega limitada ao inicio do periodo. Cortar a barra na borda (aparecia pela metade) e deslocar o centro para dentro (encostava uma na outra) foram recusados pelo usuario.
- Cartoes de hover: bolinha na cor da serie (`SeriesDot`) e nome no texto do tema, o mesmo padrao das legendas. Nunca colorir o nome: nos tons escuros o contraste cai sobre o cartao escuro e o usuario le como fonte menor.
- Recuo visual de 8 pt na ponta esquerda do eixo X dos graficos de barra (`Aggregation.xDomainWithPadding`), para a barra do primeiro bloco nao encostar na calha do eixo Y. E so desenho: os dados e as larguras nao mudam.
- Legenda flutuante decide o lado livre pelo pico das barras DESENHADAS (`Aggregation.drawnPeaks`), nao pela data do bloco. Num periodo de quatro semanas com barra semanal o ultimo ponto tem data tres dias e meio antes do centro da barra, entao o ultimo quarto parecia vazio e a legenda ia justamente para cima da barra mais alta; com muitos itens, a ponta direita dela passava da borda da janela.
- Teto do eixo com folga para a legenda (`Aggregation.chartTop`): com a legenda flutuando dentro do plot, o pico fica em no maximo `1 - 2 * folga` da altura (folga = altura da legenda / 320 pt, hoje 24/320), deixando a caixa dela inteira livre acima da maior barra. Sem legenda flutuante o teto continua `max * 1.1` nas duas escalas; em log a folga entra no espaco dos logaritmos.
- Skills: fonte Codex entrou pela acao de LEITURA do `.../skills/<nome>/SKILL.md` no indice do proprio app (`~/.codex/thread_history_N.sqlite`, tabela `thread_items`, campo `commandActions` com `type = read`), sem varrer os 7 GB de rollout e sem heuristica de texto: `grep`, listagem e o eco do comando no historico nao contam. Validado contra os rollouts em 2026-09-29 (718 leituras em 1.545 sessoes; 663 itens na consulta do banco). O modelo vem da coluna `model` da tabela `threads` do banco de estado do Codex (`state_N.sqlite`), pela mesma `thread_id` (661 de 663 itens tem modelo; o da sessao e o rotulo, como nas outras fontes). A tela de uso do Codex mostra outros numeros: aquela contagem vem do servico remoto, nao do disco.
- Falha de origem e por FERRAMENTA: `UsageCache.scanStamps` devolve `failedTools`; a recarga preserva os eventos das que falharam e segue com as outras. `UsageCache.currentStamps` continua estrito (lanca) e e o caminho dos testes de permissao.
- Periodo: `store.range` e getter PURO. A reancoragem de Hoje/Mes/Ano acontece em `performRefresh` e no `scenePhase == .active`; nunca dentro do getter.
- Carimbo das fontes de skill inclui o `-wal` (e o banco de estado do Codex), senao gravacao sem checkpoint nao invalida o cache e o painel congela. Abertura de banco: SOMENTE-LEITURA primeiro; leitura-escrita com `PRAGMA query_only` só como reserva (banco em WAL sem `-shm`). Abrir em leitura-escrita como ultima conexao checkpointa o WAL dentro do banco do dono e apaga os auxiliares.
- Modo injetado (testes) neutraliza `detectionScan`, `unsupportedScan` e `skillEventsLoader`; o guarda confere cache de tokens e de skills. Suite roda em ~2,6 s.
- Semanas (`SampleInterval.weeks1/2/4`) ancoradas em SEGUNDA-feira pelo proprio dia: `deslocamento = (weekday + 5) % 7`. Nunca usar `dateInterval(.weekOfYear)` como inicio de bloco sem esse ajuste (dava grupo da semana anterior para segunda a sabado).
- Preferencias: decode TOLERANTE campo a campo (`tolerante(_:padrao:)` em Theme, `ChartPanel.init(from:)` para tipo e ferramentas). Valor desconhecido cai no padrao e loga; arquivo invalido vai para `settings.corrupt-<carimbo>.json` antes do reset.
- Cursor: export remoto so em pedido explicito (`force`/`refreshRemote`). `UsageCache.canReuse(..., requiresFreshCursor:)` aceita o cache do Cursor vencido na recarga de fundo.
- Origens customizadas entram em qualquer ferramenta via complemento no `collect`, lendo SO as raizes extras (`ExtraJSONLLoader.loadWithCoverage(tool, roots: extras)`) com `UsageSources.extraRoots` (mesmo dedupe do carimbo, nos dois sentidos). Raiz explicita e lida mesmo em ferramenta cujo catalogo nao tem `json`/`jsonl`.
- Mapa de calor: `heatmapHoverTop` (0 a 8, default 3) define quantos modelos e ferramentas aparecem no cartao do mouse over. O conteudo vem da PROPRIA celula (`HeatmapCell.hover`, calculado na mesma passada da grade, com `spanStart`/`spanEnd`): nunca refazer a janela por fora (dia + faixa) — dava os modelos da hora ao lado.
- Campo de titulo grava so ao sair do foco (`titleDraft`/`commitTitle`); guarda `acceptedTitle` devolve o nome do tipo para rabinho colado em minusculas.
- Itens exibidos: `VisibleLimits` (Core) e a fonte unica (`maximum = 12`; `tools`, `modelBars`, `modelSeries`; `skills` cresce com o botao de exibir mais). Sidebar, rodape, cabecalho, grafico e menu de fixar leem o mesmo acesso, e o menu "Adicionar modelo" usa o limite da familia do painel. Contadores do settings.json tem clamp na leitura e os steppers vao ate 12. Regra: nunca escrever `min(store.settings.toolVisibleCount, 12)` espalhado; use `VisibleLimits`.
- Skills seguem o periodo do painel via `UsageStore.skillStats(range:kind:)` (memoizado). A lista de eventos continua sendo carregada all-time; o recorte acontece na agregacao.
- Controle "Visivel: N" tambem no cabecalho dos paineis Empilhamento por modelo e Linhas por modelo, ligado no MESMO ajuste de "Modelos visiveis" (Settings, piso 5, teto 12). Os paineis que desenham pelo numero da sidebar (barras por modelo na horizontal e na vertical) seguem ligados na lista da sidebar.

## Rodada local 0.85

- Skills no ciclo normal: `performRefresh` chama `ensureSkillEvents(force: true)` — abrir, Atualizar dados e recarga de fundo releem as fontes (stamp por banco). Sem rotulo inventado: modelo desconhecido fica vazio, nunca "?".
- Fonte Hermes entrou (`~/.hermes/state.db`, `tool_calls` com `skill_view`). Codex ficou PENDENTE: filtro por `commandExecution` com `/skills/<nome>/SKILL.md` casou 965 itens contra ~24 validados (conta grep/listagem como chamada) — so entra com regra validada. Idem Cursor (~106 nomes), omp (~104), pi (~17), grok (~20): exigem heuristica de leitura de SKILL.md e dedupe por id.
- Heatmap: dia sem uso usa o tom mais baixo da ESCALA do tema a 32% + fio `secondary` 0.45. A tentativa anterior (tom vazio do tema a 55%) se confundia com o fundo e o usuario cobrou de novo.
- Toolbar "Paineis" ganhou Organizar paineis e Abrir graficos principais, no mesmo menu de Recolher/Expandir todos.

## Rodada local 0.84

- Fontes de skills por banco estruturado (`SkillUsageLoader.sources()`): zcode (`part` com `$.state.input.skill`), Devin (`tool_call_state.tool_call_json` com `rawInput.skill`, filtro pela chave `cognition.ai/inferenceToolName`, e `sessions.model`), mimocode (`part` com `$.state.input.name` + `message.model.modelID`) e opencode (idem). Uma fonte pode ter mais de um banco (Devin CLI + CLI Next) e o stamp e combinado. Resultado no dado real: 46 -> 135 invocacoes. Nada de varrer rollout de 23 GB nem de adivinhar leitura de SKILL.md.
- `SkillEvent.tool` passa a ser a FERRAMENTA de origem (o prefixo virou `bundle`), entao "Skills por ferramenta" mostra zcode/devin/mimocode/opencode.
- Cache com `stamps` por fonte (o campo antigo `stamp` segue opcional para o cache velho decodificar); fonte ausente ou com erro nao derruba as outras.
- Pesquisa de fontes com registro de skill (agente, 2026-09-28, ainda NAO integradas por exigirem heuristica de leitura de SKILL.md): Cursor (106 nomes unicos em ~/.cursor/projects/*/agent-transcripts), omp (~/.omp/agent/sessions, 104), Codex (~/.codex/thread_history_1.sqlite, 24), hermes (~/.hermes/state.db, 22), pi (17), grok (20), qwen (3). Claude Code, gemini, kimi, copilot, factory, kilocode, openclaude, windsurf e cc-switch NAO tem registro de skill.

## Rodada local 0.83

- `ChartKind.defaultOrganizationOrder` cobre TODOS os tipos (heatmap, toolsVertical, modelsVertical, models, tres skills, dois empilhamentos, line, modelLines, cumulative, bar). `ChartKind.mainPanels` = os quatro primeiros. Abrir todos (`ChartPanel.defaultLayout`) segue essa ordem.
- `UsageStore.organizationOrder` usa `settings.customPanelOrder` (Settings, persistido) completada com o que faltar; `organizePanels`, `openMainPanels`, `setCustomPanelOrder`, `movePanelKind` e `closedPanelsInOrganizationOrder` (menu Reabrir) moram em `UsageStoreOrganization.swift`.
- Skills: 12 por pagina nas tres variantes (`SkillUsageChart.pageSize`).

## Rodada local 0.82

- Painel de skills sem altura minima fixa: `ChartKind.isSkills` dispensa os 320 pt do PanelCard e `SkillUsageChart` dimensiona a lista por conteudo (passo 31 pt por linha, piso 120, teto 420; acima do teto rola).

## Rodada local 0.81

- Heatmap: dia sem uso e desenhado (cor vazia do tema a 55% + fio `secondary` a 28%); o preenchimento das pontas fora do periodo continua em 22% sem fio. Motivo: a cor vazia pura ficava igual ao fundo e o periodo parecia picotado.

## Rodada local 0.80

- Titulo de painel: `normalizePanelTitles` roda na carga E em `flushPanelLayout`, antes de gravar. Estado do print reproduzido no settings real (skillByTool com titulo "Skills por chamada"), reinjetado, app reaberto e conferido: sai "Skills por ferramenta".

## Rodada local 0.79

- Codex: o modelo da sessao vive no turn_context, que chega DEPOIS dos primeiros token_count; o modelo lido preenche tambem os eventos anteriores do arquivo. Sem isso, 36,5 bi de tokens do cache real ficavam fora dos paineis de modelo. `UsageSnapshot.currentVersion = 8` forca a releitura unica.
- Versoes do snapshot (`UsageSnapshot`): 8 = modelo Codex; 9 = rota/provedor; 10 = leitura sequencial; 11 = modelo Agy; 12 = chamadas Copilot, sessoes DSH e respostas modernas Codex. A versao corrente e 12; leitores alterados exigem releitura dos caches anteriores.
- Export de skills saia vazio: o ImageRenderer nao espera a carga assincrona nem renderiza ScrollView. Eventos de skill agora vivem no `UsageStore` (`ensureSkillEvents`, carga injetavel nos testes) e o grafico tem variante `isExport` sem rolagem, com a lista inteira e altura pelo conteudo. Os dois caminhos de export aguardam a carga antes de renderizar.
- Titulo: `normalizePanelTitles` corrige titulo automatico de OUTRO grafico (painel que trocou de tipo antes da guarda) e `acceptedTitle` rejeita titulo com uma ou duas letras.
- Menu Grafico com as tres variantes de skills.

## Rodada local 0.78

- Rosa/pink fora de TODA a paleta, em qualquer posicao: faixa de matiz 278 a 358 graus (magenta, rosa, rose) nao e gerada nem aceita. Vale para a tabela de modelos, para a escada de variantes do modelo e para as rotacoes de matiz das ferramentas (indigo rodado 66 graus caia exatamente no magenta, o "codex rosa").
- Hex rosa guardado na colecao de cores passa por `Palette.dePinked` no desenho e por uma migracao unica em disco (`migratedNoPinkColors`): a paleta das preferencias mostra a mesma cor do grafico.
- Chip do valor nas barras verticais nunca fica claro com texto branco: `chipColor` escurece por passos ate dar contraste (fim do "1.4M" ilegivel).
- Troca de tipo do painel renomeia o titulo automatico junto (`ChartPanel.isAutoTitle`); titulo escrito pelo usuario nao muda.
- Skills: lista paginada em 25 com "Exibir mais 25"; o grafico Skills por modelo usa o mapa canonico dos paineis de modelo (mesmo modelo, mesma cor).

## Rodada local 0.29

- 0.29.0, build 20: correcoes de DST, corte de modelos, fontes Gemini/Qwen e edicoes durante bootstrap. Relatorio: [VALIDACAO_0.29.md](VALIDACAO_0.29.md).
- Eventos do periodo aparecem no inventario; eventos no disco permanecem no tooltip. Contagem e totais compartilham o passe memoizado.
- Preservar acesso explicito ao historico de nao instaladas e permitir desligar ferramentas sem consumo. Aparencia esmaecida nao implica bloqueio do historico.
- Bootstrap Cursor conserva TTL de 300s da 0.20; refreshRemote=false nao proibe carregamento quando o cache expirou. Nao aplicar a sugestao dos bots que muda esse contrato.
- Usuario autorizou commits locais desta rodada, mas proibiu push ate nova autorizacao. Nenhum merge autorizado.

## O que é

App macOS (SwiftUI / SPM) para visualizar uso de tokens. Le historicos locais e consulta a API autenticada do Cursor. Mostra heatmap, linhas, barras, acumulado e modelos.

- Nome do produto: **TokenGraph**
- Pasta local do repo: `tokengrafos`
- Alvos: `TokenGraph` (app) e `TokenGraphCore` (núcleo)
- Branch padrão: **`master`** (nunca `main`)
- Versionamento: **`0.x` forever** (sobe minor por rodada; proibido 1.0)

## Remotes e publicação

- Todo pedido de push abrange GitHub e GitLab por SSH, salvo excecao explicita. Conferir o hash da branch nos dois remotos antes de concluir.
- GitHub: `git@github.com:mauriciomenon/tokengraph.git` (remoto `github`)
- GitLab: `git@gitlab.com:mauricio.menon/tokengrafos.git` (remoto `gitlab`)
- Push e tags **só por SSH**. Não usar `gh` nem `glab`. OAuth só como último recurso.

## Heatmap (ordens sem contradição)

Estas regras substituem qualquer interpretação antiga que as contradiga.

### Quadrado

- Tamanho de exibição: ALTURA fixa em `HeatmapLayout.maxCell = 24` em qualquer período e LARGURA que estica ate 2x (48 pt, `maxCellWidth`) para a grade usar a largura do painel; painel apertado volta ao quadrado. **Nunca** crescer a ALTURA (o crescimento do quadrado ate 40 pt foi rejeitado pelo usuário).

### Escalas são independentes

| Eixo | Papel | O que adapta | O que é proibido |
|------|--------|--------------|------------------|
| **X (colunas)** | Progresso no tempo do período | Duração de cada coluna: **1 / 2 / 4 / 6 / 8 / 12 h** (e 24 h = 1 dia só quando o período é longo), conforme duração do range e largura disponível (`maxColumns`) | Forçar “1 coluna = 1 dia” em gráfico de **1 dia** (ficaria uma coluna só). Colapsar o tempo do período numa única coluna por dia quando dá para usar blocos menores e ocupar a largura com o **mesmo** tamanho de quadrado |
| **Y (linhas)** | Faixa da **hora do dia** | Em multi-dia: semana → faixas de **4 h** (`00h`…`20h`, 6 linhas); mês → faixas de **2 h** (12 linhas). Em **1 dia**: o tempo vai no eixo X (colunas de 1 h), Y pode ter 1 linha | **Multi-dia nunca vira uma única linha horizontal** de quadrados. Não misturar: não mover a faixa horária do dia para o eixo X no lugar das colunas de duração |

Resumo operacional:

1. **1 dia** → muitas colunas de **1 h** (não uma coluna).
2. **1 semana** → **7 dias de conteúdo** (duração, não 8 por calendário inclusivo) + colunas de **~4 h** para aproveitar largura **sem** mudar o tamanho do quadrado + **6 linhas** `00h`…`20h`.
3. Período longo → coluna = dia, linhas = faixas de 2 h.
4. Cabeçalhos de coluna: **`dd/MM`**, nunca nome de mês (“Ago.”).
5. Banner do heatmap: **IN / OUT / TOTAL** (só ali; sem duplicar a barra genérica de métricas).

API relevante: `heatmapContentDays`, `heatmapColumnHours`, `heatmapRowHours`, `heatmapPlan`, `HeatmapLayout.cell`.

### Insights do heatmap

- Sem “30 dias” fixo: `recentWindowDays = min(30, heatmapContentDays)`.
- Até **4** modelos em “Mais usados” e “Uso recente (N dias)”.
- `HeatmapInsights`: `topModels`, `recentModels`, `recentWindowDays` (`mostUsed` / `recentUsed` derivados).

## Período e UI gerais

- Período padrão do app: **1 semana**.
- Rótulos de tokens sempre **IN**, **OUT**, **TOTAL**.
- Formato de tokens: `180.5M` / `85.6B` / `1.0k` (ponto, uma casa, k/M/B).
- Totais do painel batem com ferramentas selecionadas (`totalsByTool` em passe único).
- Agregações só via métodos memoizados do `UsageStore` (nunca `Aggregation` direto com `store.events`).
- `store.range` estável (travado em `applyPreset`).
- `redraw()` só no botão Redesenhar e após `refreshFromDisk`.
- UI não trava em leitura de disco.
- **Não** usar AppleScript/`osascript` para controlar o TokenGraph em execução (dispara diálogo de permissão no macOS).

## Gráficos (não heatmap)

- Dominio Y linear `0...max*1.1`; Log por painel usa dominio positivo e barras agrupadas com base 1. Eixo X `chartXScale(domain: range)`. Com a legenda flutuando dentro do plot o teto ganha a folga da altura dela (o pico fica em ~85%), para a maior barra nao encostar na caixa da legenda.
- Hover: RuleMark + cartão via `chartOverlay` (nunca annotation).
- Eixo X de barra E de linha: rótulo desenhado por nós via `chartOverlay`, no pixel do centro do bloco (barra) ou do instante (linha), somando a origem da área de plotagem (`position(forX:)` e `value(atX:)` são relativos ao plot). `AxisValueLabel` do Charts ancora pela esquerda e nunca centra. Barra usa `barAxisTicks`; linha usa `axisTicks` + `labelsInStride` (stride pela largura). O gráfico RESERVA a faixa dos rótulos abaixo do plot (`ChartTimeAxis.respiroDosRotulos`, 8 pt): sem isso o rodapé "Período:" cai dentro da faixa. Testes `rotuloDeBarraSomaAOrigemDoPlot`, `graficoDeBarraReservaAFaixaDosRotulos`, `labelsInStrideCortaPelaLarguraSemPerderOFim`.
- Linhas com interpolação MONOTONE (curva suave que passa pelos mesmos pontos): reta entre amostras deixava o gráfico retilíneo e cheio de pontas (pedido do usuário). Monotone não cria extremo nenhum (nenhum pico falso acima do maior valor nem abaixo do zero). Buracos continuam virando 0 (sem diagonal falsa).
- Intervalo AUTOMÁTICO por família: BARRA usa a escada de largura de barra (`legivelParaBarras`, engrossa quando a barra ficaria fina); LINHA usa a escada fina de ponto (`automaticoParaLinha`, afina até caber na largura, nunca mais grosso que a regra por duração) — a linha LIGA ponto a ponto e um ponto por dia deixava o desenho anguloso. O seletor Intervalo é POR PAINEL; escolhido à mão, vale o escolhido. A legenda "Cada ponto/barra cobre X" sai da mesma decisão (`PanelCard.intervaloEfetivo`).
- Modelos: cores neutras/theme.accent; sem nulos; corte 1%; limite 5–12 em Settings.
- Cor nunca e rosa/magenta: `Palette.isPinkHex` (matiz 278 a 358) recusa o tom na tabela, na escada e nas rotacoes; `Palette.dePinked` corrige hex vindo de configuracao. Chip de valor sobre cor clara escurece ate o texto branco ficar legivel (`chipColor`).

## Ferramentas e Settings

- Ordem: uso no período / alfabética / personalizada.
- Visibilidade ligada só com dados no período; não instalada esmaecida (salvo Settings).
- Settings: padrões de painel, ordem, limite de modelos, zerados, cores por ferramenta.
- zcode: `~/.zcode/cli/agents/*/transcript.jsonl`, eventos `model_complete` com `payload.usage`.

## Dados no disco

- Ajustes/cache: `~/Library/Application Support/TokenGraph`
- Cópia portátil: `~/.tokengraph`
- Migração automática de `TokenGrafos` / `.tokengrafos`

## Fontes sem uso local (nao importar)

Levantado em 2026-10-04 com evidencia no disco. Nao criar loader para estas: ou
o dado nao existe local, ou ja esta contado por outra ferramenta.

- **Orca** (`~/Library/Application Support/orca`): e AGREGADOR dos outros. O
  `orca-codex-usage.json` tem `processedFiles` com 2162 caminhos, TODOS sob
  `~/.codex/sessions/...` (e o mesmo para claude e opencode). Importar conta duas
  vezes; o uso aparece em TokenGraph como Codex / Claude Code / Open Code.
- **Reasonix Studio**: na pasta so existe o perfil Chromium (`window-prefs.json`,
  caches). Nenhum arquivo de sessao/uso/token. O uso nao vive no disco.
- **Grok Bot** (`~/Library/Application Support/Grok Bot`): a persistencia e
  heartbeat/status do processo (`dune-reliability/sessions/*.clean.json`, sem
  tokens). Nada a ler; o uso passa pelo grok.
- **grok** (CLI, ja e ferramenta): o loader esta correto para o formato real
  (`_x.ai/session/update` + `sessionUpdate = turn_completed` + `update.usage` com
  `inputTokens`/`outputTokens`/`totalTokens`/`cachedReadTokens`), lendo
  `~/.grok/sessions/<cwd>/<session>/updates.jsonl`. So sessao com turn COMPLETO
  gera evento — sessao que terminou em 429 ("free-usage-exhausted") nao conta.
- **dsh** (DeepSeek Harness): o ledger vazio nao representava todas as fontes.
  A 0.158 importa consumo comprovado das sessoes `.jsonl.zstd` e do cache diario
  desktop, com dedup entre espelhos. Saldo em USD continua separado de tokens.
- **agy** (CLI do Antigravity, JA com loader desde a 0.153): consome
  `~/.gemini/antigravity-cli/conversation_summaries.db` como indice e le
  `brain/<conversa>/.system_generated/logs/transcript.jsonl` por caminho (pasta
  oculta). Detalhe operacional: ferramenta desabilitada nas preferencias nao
  entra na sidebar — conferir `disabledTools` antes de investigar o loader.

## Testes e build

```bash
export DEVELOPER_DIR=/Applications/Xcode-beta.app/Contents/Developer   # se aplicável
swift test
Scripts/package_app.sh
open TokenGraph.app
```

- Testes **nunca** leem `settings.json` real: sempre `UsageStore(settings: AppSettings())`.
- SwiftUI: skill `swiftui-expert-skill`.
- Referência visual do heatmap: slopmeter.

## Processo para agentes

1. Não implementar pedido pela metade; fechar todos os itens antes de parar.
2. Não fazer alterações não solicitadas.
3. Ao corrigir um bug, varrer o app pelo mesmo padrão.
4. Não contradizer este handoff: se duas frases parecerem opostas, aplicar a tabela de escalas acima.
5. Commit/push somente com autorizacao; SSH na branch autorizada. Branch padrao master; rodada atual autorizada em dev. Nunca criar branch ou PR por inferencia.

## Estado da rodada documentada

- Heatmap com eixos X/Y independentes, quadrado fixo, 7 dias na semana, insights com janela do período e até 4 modelos.
- Preferências espelhadas em `AGENTS.md`.

## Estabilizacao 0.18

- Periodos que atravessam dias usam origem no inicio do intervalo para as colunas; as linhas continuam representando horas civis. Horas repetidas no DST compartilham a faixa, sem duplicar tokens.
- Todos os eventos do intervalo fechado entram uma vez na grade; o limite final entra na ultima coluna.
- Janela recente: ancora menos N dias civis, limitada pelo inicio selecionado.
- Carimbos de bancos incluem tamanho/data do WAL; backup tem prazo monotonicamente limitado a 5 segundos.
- Falhas de gravacao do cache aparecem em lastError; dados lidos continuam na memoria.
- Pendencias de formato OpenCode e desempenho em RECOVERY_BACKLOG.md.

## Estabilizacao 0.19

- X fecha o painel e conserva sua configuracao durante a sessao; menu permite reabrir. Lixeira remove configuracao, nunca dados de uso. Recolher/expandir e desfazer disponiveis.
- Ao reabrir, periodo relativo usa o instante atual; intervalo personalizado permanece fixo. Filtros compartilhados atuais prevalecem se houver outro painel aberto. Layouts nao persistem entre execucoes.
- Sidebar destaca TOTAL do periodo; eventos em disco ficam na ajuda. Modelos horizontais compactos usam denominador total, cobertura desconhecida e corte de 1% explicitos. O percentual dos paineis de modelo e sobre o TOTAL DO PERIODO (`totals.total`), o mesmo numero do banner: modelo desligado continua no denominador. `UsageStore.modelGrandTotal` (que exclui desligado) NAO e o denominador e nao tem consumidor.
- Heatmap conserva celulas de 24 pt e seis faixas na semana; viewport determina colunas e permite rolagem horizontal. Insights adaptam disposicao.
- Cursor valida autenticacao, formato e integridade do CSV. Campos ausentes nao viram estimativas; detalhes informam cobertura. Prazo global de rede 30 segundos.
- Na 0.19, cache v6 por ferramenta; comportamento de atualizacao substituido pela 0.20 abaixo. Falha de fonte preserva dados anteriores com aviso.
- Leitor JSONL limita registros a 16 MiB e reporta leitura/UTF-8 invalidos. Arrays nao possuem limite arbitrario de 4000 eventos.
- Disponibilidade instalada e series densas memoizadas; filtros de periodo personalizado nao dependem da disponibilidade no periodo global.
- Relatorio: [VALIDACAO_0.19.md](VALIDACAO_0.19.md). Pendencias explicitas em RECOVERY_BACKLOG.md.

## Estabilizacao 0.20

- Cache v7 em memoria, com intervalos absolutos por arquivo Codex no vetor unico de eventos. Rebase dos intervalos quando fontes anteriores mudam; sem duplicar eventos na persistencia.
- Atualizar consulta Cursor e le fontes locais alteradas. Reler todas as fontes ignora cache. Inicializacao respeita TTL Cursor de 300 segundos; falha nao renova TTL nem stamps.
- Codex inclui sessions e archived_sessions, ignora corpos response_item/compacted durante streaming e rejeita mudanca de arquivo enquanto le.
- Zcode le db.sqlite, model_usage e transcripts. Com ID explicito, deduplica mensagens preservando subchamadas. Sem ID comum, maior TOTAL por sessao; empate prioriza banco. Pode omitir chamadas complementares: cobertura explicitada.
- Hermes usa state.db; agregados sao atribuidos ao encerramento da sessao ou inicio quando ausente. Nao equivalem a horarios individuais de chamadas.
- Qwen CLI mede cliente, inclusive modelos de outros provedores; API prevalece sobre chat da mesma sessao. Grok CLI usa prompt concluido. Kimi CLI e Cursor Agent sem schema reconhecido nao significam consumo zero.
- OpenCode inclui bancos opencode*.db e storage/message, com IDs para deduplicacao. Raciocinio separado soma ao OUT assinado da fonte; TOTAL explicito preservado.
- Relatorio: [VALIDACAO_0.20.md](VALIDACAO_0.20.md). Branch de trabalho autorizada permanece dev; sem merge ou PR.

## Estabilizacao 0.21

- Persistencia em usage-cache.plist binario; schema v7 preservado. Procura primeiro as duas copias binarias e depois as duas JSON antigas. JSON nao e apagado automaticamente e entra no tamanho de cache exibido.
- Falha de decodificacao/versao gera log e tenta a proxima copia. Gravacoes continuam atomicas e falha de qualquer destino continua visivel.
- activeEvents compartilha o vetor original quando nao ha ferramentas desabilitadas. Seu cache depende de eventos e disabledTools; caches de agregacao continuam invalidados por periodo/selecao.
- Agregacoes usam filtro preguicoso compartilhado. API publica filtered conserva retorno em array. Totais usam uma passagem; trimLeadingEmpty busca minimo sem ordenar.
- Relatorio: [VALIDACAO_0.21.md](VALIDACAO_0.21.md). Probes e capturas com dados locais ficam fora do repositorio.

## Estabilizacao 0.22

- isToolInstalled exige executavel/aplicativo; isToolAvailable inclui historico, eventos e status para preservar acesso aos dados sem programa instalado.
- ToolDetection consulta PATH, locais comuns de executaveis, Applications e raizes conhecidas. Scan fora da thread principal; nao executa ferramentas nem le historicos. Settings usa o mesmo inventario.
- Sidebar e seletor: compactado, instaladas, todas. Numero de Mais conta somente instaladas recolhidas. Nao restaurar showNotInstalled: foi substituido por expansao local.
- Defaults de cores/bestFit/hideZeroTools aplicados na abertura e novos paineis; paineis abertos preservam seus ajustes. hideZeroTools padrao true, false persistido respeitado.
- Cores de modelos usam paleta propria; seu seletor sem efeito removido. Cortar inicio vazio independente de periodo proprio. Selecao compartilhada vazia permitida.
- Avisos e detalhes ficam na sidebar, recolhidos por padrao; expandir fontes e detalhes sob demanda. Ordem customizada se chama Personalizada. HEX so aplica no Enter apos validacao.
- Series mantem zeros e interpolacao linear, com pontos positivos e unidade temporal. Nao suavizar agregados de sessao inventando consumo entre horarios.
- Relatorio: [VALIDACAO_0.22.md](VALIDACAO_0.22.md). Perfil de vazamentos com achados ainda sem origem conclusiva; ver backlog.

## Densidade visual 0.23

- Configuracoes: titulo unico, navegacao segmentada baixa e deteccao em colunas. Nome da ferramenta aparece uma vez; Programa e Dados ficam ao lado de seus caminhos, nunca em blocos verticais separados quando ha largura.
- Sidebar: nome e TOTAL na primeira linha, IN/OUT na segunda. Preservar contagem do periodo e ajuda com eventos no disco.
- Seletor expandido usa altura proporcional ao numero de linhas, com limite e rolagem. Nao reservar 300 pt quando o conteudo ocupa menos.
- Antes de entregar UI, comparar captura com largura usada, duplicacao de rotulos, hierarquia, alinhamento e espaco vazio. Usar skills de SwiftUI/layout; nao basta compilar nem presumir que o componente nativo ficou adequado.
- Relatorio: [VALIDACAO_0.23.md](VALIDACAO_0.23.md). Capturas confirmam layout largo; automacao nao concluiu redimensionamento nesta rodada.

## Fechamento visual 0.24

- Avisos: uma linha secundaria com contagem, fontes recolhidas e detalhes completos selecionaveis. Falha na leitura permanece identificavel em controle proprio.
- Sidebar com botoes em ate duas linhas; seletor expandido com fundo opaco do tema e camada compacta oculta, sem interceptar cliques ou duplicar acessibilidade.
- Renderizacao nativa: Settings em 640/900 pt; seletores em 640/1120 pt; paineis em 1100/1600 pt; sidebar em 300 pt. Caminhos longos completos com quebra.
- Relatorio: [VALIDACAO_0.24.md](VALIDACAO_0.24.md). Ensaio de layout encerrado; arraste da janela pelo sistema nao foi validado pela automacao.

## Estabilizacao 0.25

- SwiftLint estrito deve permanecer sem erros ou avisos. `.swiftlint.yml` inclui codigo do projeto e exclui gerados; nao usar supressoes para ocultar divida.
- Aggregation, HeatmapAggregation, ModelAggregation e AxisAggregation separam calculos. UsageStore conserva estado observado; extensoes separam agregacoes memoizadas, paineis e leitura assincrona.
- TokenTotals e HeatmapResult mantem campos nomeados dos retornos anteriores. UsageLoadResult transporta eventos, status e intervalos Codex. ToolID.piCLI continua codificando como `pi`.
- Chave do heatmap usa heatmapColumnHours no modo horario e uma constante no diario. Nao voltar a usar maxColumns bruto: capacidades diferentes podem produzir a mesma grade.
- Views de graficos separadas em HeatmapView, TimeCharts, ModelCharts e ChartSupport. Preservar controles e identidade dos paineis.
- AGENTS.md e configuracoes de assistentes sao locais, ignorados; contratos do produto e validacoes continuam em docs.
- Validacao Intel excluida por pedido do usuario. Relatorio: [VALIDACAO_0.25.md](VALIDACAO_0.25.md).

## Correcao de recarga 0.26

- A coleta de stamps omite somente fontes comprovadamente removidas apos a enumeracao. Falhas reais de metadados continuam visiveis e preservam o snapshot anterior.
- Quando um snapshot legado nao possui status, bootstrap e resultado da recarga derivam contagens e totais dos eventos preservados.
- Poda de diretorios deve usar a mesma politica de selecao nos stamps e carregadores genericos, sem excluir diretorios aceitos por carregadores dedicados.
- Heatmap diario associa buckets ao inicio do dia no calendario usado. Buckets dos outros graficos continuam recortados ao inicio efetivo do periodo.
- Novos testes devem continuar isolando cache, preferencias e fontes reais. Nao ocultar erros para tolerar rotacao de arquivos.
- Parecer do PR deve considerar todo o diff de `master` para `dev`, alem dos testes do ultimo patch. Relatorio: [VALIDACAO_0.26.md](VALIDACAO_0.26.md).

## Deteccao de aplicativos 0.27

- ZCode.app e evidencia de instalacao de zcode em /Applications ou ~/Applications, mesmo sem comando no PATH.
- OpenCode.app corresponde a opencode; Devin.app e Devin - Next.app correspondem a devin, apesar do identificador legado de Windsurf no bundle atual.
- MiniMax Code.app corresponde a minimax; reconhecer instalacao nao implica cobertura adicional dos historicos.
- Historico e consumo continuam separados da deteccao do programa. A ausencia de tokens no periodo nao remove um programa instalado do seu grupo.
- Correspondencias de bundles devem respeitar a identidade da ferramenta; nao inferir instalacao de CLI apenas pelo nome parecido de outro aplicativo.
- Relatorio: [VALIDACAO_0.27.md](VALIDACAO_0.27.md).

## Cards de hover e segmentos por uso do dia 0.47

- Criterio unico tambem DENTRO do dia: segmentos das barras empilhadas (ferramenta e modelo) e TODOS os cards de hover em ordem de uso do dia (tokens desc, desempate por nome), via `Aggregation.dayUsageOrder` (data e o criterio primario da serie temporal). Antes: segmentos e cards de ferramenta em ordem alfabetica (buckets ordena por rawValue); card do Linhas por modelo sem ordenacao. Card do empilhado por modelo ja era uso (o de referencia do usuario).
- Nome da ferramenta/modelo no card colorido com a cor da serie (alem do circulo); valores e percentuais ficam neutros.
- TimeHoverOverlay: card abre ao LADO da linha de hover (gap 10; direita por padrao, esquerda quando nao couber, preso dentro do plot), topo do gráfico com folga de 10, nao cobre a barra nem o eixo 0. Antes: card de 300pt CENTRALIZADO na linha de hover.
- Validacao ao vivo (computer use, arvore de acessibilidade da janela real) e obrigatoria para TODOS os tipos de painel, nao so os visiveis na selecao corrente, a pedido explicito do usuario.
- Relatorio: [VALIDACAO_0.47.md](VALIDACAO_0.47.md).

## Legendas por ordem de uso 0.46

- Toda legenda automatica agora em ordem de UTILIZACAO (tokens decrescente no periodo do painel): Linha, Barras por ferramenta, Empilhado por ferramenta (SeriesChart/StackedToolChart via dominio da `chartForegroundStyleScale` com cores recalculadas na ordem alfabetica e apenas reordenadas por titulo -> cor por ferramenta inalterada) e Linhas por modelo + Empilhado por modelo (dominio por `modelBars`, "Outros" no fim).
- Model line/stacked ganharam escala explicita com `Palette.distinctHexes` por modelo: cor deterministica por modelo em qualquer painel, antes cores automaticas do Charts.
- Barras por modelo (horizontal) e Barras verticais por modelo intocados por ordem explicita do usuario. Ordem de desenho das series (ForEach) e cards de hover tambem intocados.
- Relatorio: [VALIDACAO_0.46.md](VALIDACAO_0.46.md).

## Ordem de uso no grafico vertical de modelos 0.45

- Barras verticais por modelo agora em ORDEM DE UTILIZACAO (tokens decrescente, igual ao painel horizontal): sem dominio explicito, o Swift Charts ordena eixo categorico ALFABETICAMENTE e ignorava a ordem dos dados. Fix: `chartXScale(domain: rows.map(\.name))` com `rows` direto de `modelBars`; legenda segue a mesma ordem.
- Licao registrada a pedido do usuario: criterio de ordenacao de modelo e USO; cronologia so no eixo de tempo (linhas, acumulado, empilhados). Nao introduzir outra ordem sem pedido explicito.
- Relatorio: [VALIDACAO_0.45.md](VALIDACAO_0.45.md).

## Periodo no painel e no export 0.65

- PanelCard: linha "Período: X → Y" CENTRALIZADA no rodape de cada painel (fora do plot, caption secundaria), usando o resolvedRange do painel. Exportacao: exportBody agora mostra titulo + periodo CENTRALIZADOS sob o titulo antes do grafico — o PNG exportado se autodescreve (dor do usuario: exportava sem saber o periodo). Avaliacao: colocacao no rodape evita poluir o plot em TODOS os tipos, entao nao ha caso "somente export" (se surgir, virar flag por kind).
- Painel recolhido nao mostra a linha (o grafico tambem nao). Formatador igual ao da sidebar (dateStyle/timeStyle .short).
- Relatorio: [VALIDACAO_0.65.md](VALIDACAO_0.65.md).

## Legenda alinhada ao zero 0.64

- Os 4 graficos com legenda automatica inferior (SeriesChart, StackedToolChart, ModelLineChart, StackedModelChart) usam ChartZeroLegend (ChartSupport): HStack de chips (circulo 9 + caption) com padding .leading 48 — a legenda comeca ABAIXO DO ZERO do eixo Y, nao no canto esquerdo. Inset 48 calibrado por print; ajustar la se a calha variar muito. Os verticais mantem legenda manual propria (nao mexer sem pedido).
- Relatorio: [VALIDACAO_0.64.md](VALIDACAO_0.64.md).

## swe-2 com familia 0.75 (b78)

- normalizedModel: base "swe-2" vira "swe-2 (kimi k3)" (anotacao de familia pedida pelo usuario; apos stripping de esforco, variantes somam no rotulo anotado). Vale em TODA superficie (um ponto so). Migracao: disabledModels (Theme.decode) e pinnedModels (ChartPanel.decode) trocam a chave antiga pela nova.
- Padrao para futuras anotacoes de familia: tabela em normalizedModel, nunca espalhado na UI.

## Legenda flutuante: leitura 0.75 (b77)

- ChartInlineLegend: font .footnote (um ponto acima de caption), fundo em VIDRO DO TEMA (LinearGradient card 0.5 -> background 0.78 + strokeBorder cardBorder 0.5 — SEM material: export-safe) e contorno ultrafino de texto por contraste do tema (escuro: preto 0.55; claro: branco 0.9; quatro micro-shadows 0.6 pt) preservando a cor interna. Cor do texto: theme.text.
- LICAO de processo: pedido enviado no meio de outra rodada NAO pode ser engolido por ela — registrar em todo e fechar antes de trocar de assunto.

## Empilhamento 0.75

- Graficos que EMPILHAM tem nome "Empilhamento" em toda superficie (decisao do usuario: evita confundir com barras de verdade): .stackedTools = "Empilhamento por ferramenta" (Era: Empilhado por ferramenta; painel padrao era "Tokens por ferramenta"), .stackedModels = "Empilhamento por modelo" (era: Tokens por modelo). shortTitle: "Ferramenta (E)" e "Modelo (E)" (E = Empilhamento; B e B.v. ficam para barras). defaultPanelTitle agora e sempre kind.title (case especial do stackedTools removido).
- Migracao: ChartKind.renamedLegacyTitles (["Empilhado por ferramenta", "Tokens por ferramenta"] e ["Tokens por modelo"]) aplicada no restore ao lado do legacyDefaultTitle; titulos personalizados NAO sao tocados (verificado ao vivo: painel "um" do usuario preservado).
- Menu Grafico: "Novo empilhamento por ferramenta/modelo".
- Relatorio: [VALIDACAO_0.75.md](VALIDACAO_0.75.md).

## Skills v2: 3 graficos, cache persistente, cores 0.77 (b94)

- REESCRITO SkillUsageLoader: cache persistente em ~/.tokengraph/skill-usage-cache.json (stamps por arquivo + eventos); primeira varredura integral (assincrona em .utility), subsequentes SO leem arquivos novos/alterados (soft start). Leitura em chunks de 10 MB via FileHandle (nao forEachJSONL).
- SkillEvent (Codable): skill, model (extraido do model.modelId do rollout), date. Ferramenta derivada do prefixo (superpowers:xxx = superpowers; sem prefixo = zcode).
- TRES graficos no menu Grafico: Skills por chamada (puro), Skills por ferramenta (agregado por prefixo), Skills por modelo (agregado por modelId). Todos com cores por item (Palette.distinctHexes + degradue).
- addPanelOnce(kind): menu nao duplica painel de skills existente; rola ate ele.
- Controles de painel escondidos para os 3 tipos de skill (sem Cores/Periodo proprio/Log/Esconder zerados/metricas IN-OUT-TOTAL).

## Skills chart: assincrono e com limite 0.76 (b92)

- CAUSA do painel vazio: rollouts do zcode tem ARQUIVOS DE 9.3 GB e 7 GB; o loader original leia arquivo inteiro com forEachJSONL e o chart chamava sincronamente no body — main thread travava por minutos e o try? escondia o problema.
- FIX: leitura com FileHandle.read(upToCount: 5MB) por arquivo (skills aparecem no inicio das trocas; 5 MB captura o essencial); chart usa @State + .task para carregar em background; cachedStats() para o export (ImageRenderer nao roda .task). ProgressView enquanto carrega.
- 340 testes, lint 0 novas, b92 instalada.

## Auditoria externa aplicada 0.76 (b90)

- Fix 1 (COLISAO EXPORT): batch export com duas linhas do mesmo tipo no mesmo segundo sobrescrevia o primeiro arquivo. Agora suffixo sequencial (-2, -3...) quando o nome repete; filter com efeito colateral removido (loop for explicito).
- Fix 2 (PRESET DESTROI CUSTOM): persistPeriod() gravava customPeriodFrom/To mesmo com preset corrente (Hoje, Mes atual...), destruindo as datas personalizadas salvas. Agora so grava custom quando preset == .custom.
- Fix 3 (setToolsOnAllPanels): faltava pushUndo() — o undo de outra acao revertia a mudanca em massa silenciosamente.
- Fix 4 (MiMoLoader): ORDER BY p.time_created no SQL e events.sorted por data; teste nao depende mais da ordem de varredura do SQLite.
- Fix 5 (refreshToolDetection): guarda de reentrada (isRefreshingDetection) + seedPanelsIfNeeded() apos deteccao standalone (ferramenta detectada fora do refresh agora plota imediatamente).
- Fix 6 (oldStatus!): force unwrap substituido por if let chain com continue.
- Refutados/desatualizados do relatorio: swe-2 hardcode (pedido do usuario), 4 shadows (pedido), hasSuffix (pedido), Hermes (refutado com dado), race deteccao/seed (atenuado com re-seed), paleta nao-brand (by-design).

## Itens 1-7 da auditoria 0.75 (b87/b88)

- Item 1 (commit/push/release): commit db16436, tag v0.75, tres upstreams, release GitHub 397837563 com dmg.zip.
- Item 2 (OpenCodex): OpenCodexLoader le ~/.opencodex/usage.jsonl (por request; IN=input+cache, OUT=output+reasoning; dedup por requestId; usageStatus!=reported ignorado com log). ToolID.opencodex NOVO (roxo 0xA78BFA, raiz ~/.opencodex, accepts usage.jsonl na raiz). 398 eventos / 39M tokens (glm-5.3 e grok-4.6). Agrupado com mimo em databaseBackedEvents() no UsageLoaders. defaultHex movido para extension (limite de linhas do enum).
- Item 3 (dsh-home): a conclusao antiga de raiz extra desnecessaria foi corrigida na 0.158. Sessoes e cache diario do desktop possuem consumo e complementam as fontes CLI; espelhos precisam dedup por identidade, sem somar ledger agregado.
- Item 4 (CCAssist): usage.db tem api_usage_snapshots + cumulative_usage_stats mas AMBAS VAZIAS (0 rows) — ferramenta instalada sem uso ainda. Sem loader ate popular.
- Item 5 (Bito): llm_request_tracking tem 35 requests com tokens (kimi-k2.5 e 4 sem modelo), timestamps ago-mar/2026, dado do outro laptop. Formato perfeito para loader futuro quando houver demanda.
- Item 6 (dsh ledger): days=0, nao populou. Aguardar uso real do dsh.
- Item 7 (variantes): kimi-code/cu/work, minimax-agent/code, qoder-cli/cn/sec tem estruturas DIFERENTES do principal (config.toml vs user-history, projects vs agents, etc) — NAO somar na ferramenta principal. Se um dia tiverem historico proprio com tokens, viram deteccao de alias ou loader separado.

## Atualizacao automatica e grupo com sugestoes 0.75 (b87)

- Auto-refresh: AppSettings.autoRefreshMinutes (10-1440, nil=off); ContentView .task(id:) dispara refreshFromDisk(force:false, refreshRemote:false); piso efetivo = max(10, ceil(lastScanDuration*6/60)) min. Settings: Picker com passos [10,15,30,60,120,360,1440], label em h acima de 60 min (autoRefreshLabel), mostra piso efetivo.
- Menu Grupo: grupo1/2/3 SEM cabecalho "Sugestoes" (pedido era nao exibir o TEXTO, nao remover os grupos); Nenhum/Grupo/Personalizado com maiusculas; minimumScaleFactor 0.8 no rotulo para nao croppar.
- Sidebar: Modelos ANTES de Ferramentas neste Mac.

## Exportador: colunas e menu de grupo 0.75 (b81)

- Larguras FIXAS na janela (200/135/85/165 + checkbox 22 + menos 26): Grupo era maxWidth .infinity e croppava os pickers. Grupo agora e Menu (nenhum | Em uso | Sugestoes grupoN livres | Outro nome... com TextField por linha via editingGroup: UUID?). groupsInUse/suggestedGroups derivam das proprias linhas.

## Exportador em lote 0.74

- Edit > "Exportar graficos..." abre a Window id "exports" (ExportChartsWindow, ChartExportBatch.swift). Linhas: ChartExportRow (Core, ChartExportRow.swift) = enabled/kind/preset/grouped/group; persistidas em AppSettings.exportRows (decode sem a chave semeia factoryDefault de 6: heatmap+stackedModels+models no Mes atual, line+modelsVertical+stackedTools em 7d, todas habilitadas como Arquivo).
- Colunas: checkbox incluir | Picker kind (kind.title por extenso) | Picker preset (sem .custom) | Picker destino Arquivo/Grupo | TextField grupo (desabilitado fora de grupo) | botao menos. Header: Marcar/Desmarcar todos, Adicionar linha, Exportar… (borderedProminent). Tamanho minimo 760x420 com ScrollView (mesmo padrao da janela de Ferramentas).
- Export: NSOpenPanel escolhe a pasta UMA vez; singles = 1 arquivo por linha; grupos (mesmo nome) = 1 imagem vertical com todos os graficos (ChartExportItemView: titulo + periodo + chart nas variantes isExport). Nome: ExportNaming.batchName — grupo saneado ou kind.rawValue, carimbo ISO (curto, sem espaco). O switch de chart foi extraido para PanelChartBody (PanelCard usa o mesmo).
- Refinamentos futuros aceitos pelo usuario ("podemos posteriormente refinar"): preview, ordenar grupos, mais colunas.
- Relatorio: [VALIDACAO_0.74.md](VALIDACAO_0.74.md).

## Vertical por ferramenta na paleta separada 0.75 (b84)

- VerticalToolBarChart: REMOVIDO dicionario sombra com Palette.color cru — barras/chips/legenda consomem o distinctSeriesColors(alphabetical, panel.colorMode) que ja existia no corpo (o edit 0.67 tinha deixado a computacao morta). REGRA: nenhuma superficie de grafico usa Palette.color direto; editor (Settings/ToolsWindow) mostra o configurado de proposito.

## Cores por ferramenta: separacao global + rotacao de matiz 0.75 (b82)

- distinctToolHexes: separacao contra TODAS as usadas (era janela de 3) e escada de candidatos = luminosidade do proprio tom x rotacoes de matiz (0, ±22, ±44, ±66 graus) — a cor CONFIGURADA vence enquanto ha espaco (primeira ferramenta inalterada, teste cobre); rotacao so entra quando luminosidade nao abre. REGRA agora vale para modelos E ferramentas: nenhuma dupla da mesma lista fica a menos de ~70 de distancia RGB.
- Print do usuario que motivou: Linha por ferramenta com Codex e Qwen CLI quase iguais (mesmo matiz configurado, so luminosidade differente). Pos-fix com as cores reais: 257 de distancia.

## Cores por modelo: separacao global 0.73

- CAUSA das cores iguais de novo (print do usuario): distinctHexes antigo tinha tabela de 12 tons, janela de apenas 3 vizinhos e desempate por sal que voltava SEMPRE as mesmas 12 cores — com 30+ modelos, pomboeiros garantiam repeticao (claude-opus-5-5 repetia ao sair da janela).
- NOVO resolvedor (Palette.distinctHexes): cada modelo recebe o tom natural (hash na tabela de 12); se preciso, escolhe entre ESCADA de variantes HSL do proprio tom (luz em 6 passos x matiz em 7 rotacoes = 42 alternativas + base) a cor que MAXIMIZA a distancia minima a TODAS as ja atribuidas; cores exatamente iguais sao descartadas. Deterministico (ordem fixa da escada; max com primeiro-melhor). Conversores hex<->HSL em structs (HSL/RGB) para o lint.
- REGRA: separacao e GLOBAL (qualquer dupla da mesma lista), nao mais por vizinhanca. Teste listasGrandesNaoRepetemCorENemFicamPerto (24 nomes reais: sem repeticao, distancia minima >= 40, deterministico). Verificado ao vivo no vertical por modelo (12 cores distintas).
- Relatorio: [VALIDACAO_0.73.md](VALIDACAO_0.73.md).

## Varredura do sistema, qwen record e legenda interna 0.72

- UsageDeepScan (Core): BFS com limite de profundidade (home 3, App Support 2, XDG 2/3) sobre assinaturas de nomes (mimocode.db, dsh-usage, usage_record.jsonl, spend-ledger, bito-wingman.db, sessionIndex...); pruned node_modules/Caches/logs/runtimes etc. Resultado em store.deepScanFindings; menu Grafico > Procurar fontes de uso no sistema + secao na janela Ferramentas (caminho selecionavel). So nomes: nada aberto. Report-only (adicionar como origem segue manual pela secao Origens adicionais).
- Qwen usage_record.jsonl: totalTokens = input + output (thoughtsTokens e informativo, somar duplica — verificado no dado real); sessoes cobertas pela API prevalecem (as 9 do usuario ja estavam cobertas: nada foi perdido). CUIDADO com accepts: arquivo na raiz da ferramenta = relative.count == 1 (relative.isEmpty so quando a RAIZ e o arquivo) — bug que silenciou o stamp por 2 builds.
- Legenda interna: ChartInlineLegend + ChartInlineLegendPlacement.forSeries (pico < 60% do max na 1a/ultima quarta decide topLeading/topTrailing; senao .none -> ChartZeroLegend embaixo). Aplicado nos 4 graficos de serie via chartLegend(position: .overlay). Verticais/heatmap fora (sobreposicao).
- Pesquisa web de fontes: agente Explore caiu por LIMITE 5h (reset 2026-09-28 01:36); docs/PESQUISA_FONTES_2026-09-27.md traz o inventario do DISCO (verificado) e a lista web fica pendente.
- Relatorio: [VALIDACAO_0.72.md](VALIDACAO_0.72.md).

## MiMoCode com uso real 0.71

- FONTE (fornecida pelo usuario apos eu garimpar no lugar errado): SQLite `~/.local/share/mimocode/mimocode.db` — tabela `part`, registros `step-finish` em `data` (JSON) com tokens {input, output, reasoning, cache{read,write}, total} e custo; datas em ms; modelo efetivo na ultima `message` role=user anterior (`$.model.modelID`). CLI mimo e Xiaomi MiMo AI compartilham o banco (desktop = Electron sem dados uteis no Application Support).
- MimoLoader (MimoLoader.swift): withSnapshot 30s como o Devin; IN = input + cache.read + cache.write; OUT = output + reasoning; modelo por-registro via subconsulta (regra 0.43); passos sem consumo ficam fora. Registry: sessionRoot ~/.local/share/mimocode (mantidos ~/.mimo e ~/.mimocode para deteccao), extensions mimo = ["db"], accepts = mimocode.db direto na raiz (stamps cobrem o -wal pelo checkedStamp).
- Verificado com dado real: 550 eventos / 76,8M tokens; Mimo em primeiro na sidebar por uso; mimo-pro nos graficos de modelo.
- Licao: antes de declarar "sem fonte legivel", perguntar/verificar onde a ferramenta GRAVA (o usuario mostrou o caminho em 1 mensagem).
- Relatorio: [VALIDACAO_0.71.md](VALIDACAO_0.71.md).

## Composicao do export do heatmap 0.70

- Export do heatmap (isExport): HStack(top, 24) { gridBody | heatmapModelsOverlay } — grade e cartao Mais usados LADO A LADO (antes o overlay flutuava no vazio a direita; a grade de celulas fixas 24pt nao preenche a largura do canvas). Largura efetiva do export fixa em 1160 (GeometryReader/onAppear nao alimenta @State no ImageRenderer). Quadrado continua FIXO em 24 (regra do produto preservada tambem no export).
- VERIFICADO com PNG real (~/Downloads, 00:46): grade completa + cartao ao lado + titulo/periodo centrados.
- Relatorio: [VALIDACAO_0.70.md](VALIDACAO_0.70.md).

## Export com conteudo completo 0.69

- CAUSA do PNG do heatmap vazio: ImageRenderer NAO laid-outiza ScrollView (a grade inteira do heatmap vivia dentro de ScrollView(.horizontal)) e nao renderiza materiais (.ultraThinMaterial do cartao Mais usados). Saida: titulo/periodo/legenda apareciam, grade e cartao nao.
- FIX: views ganham isExport (HeatmapView, VerticalModelBarChart, VerticalToolBarChart). No export: grade solta (Group sem ScrollView), cartao de modelos com fundo solido (settings.theme.card em vez de material), legendas dos verticais via legendScroll(scrolls:) sem ScrollView. PanelCard.exportChart (extension) monta as variantes isExport; demais tipos seguem com `chart`. exportBody: heatmap sem altura fixa (nil), outros 360.
- REGRA: nada essencial ao grafico dentro de ScrollView/material na arvore do export; se um grafico novo usar ScrollView na tela, fornecer variante isExport.
- VERIFICACAO REAL: PNG exportado pelo menu (arquivo do usuario em ~/Downloads) inspecionado — grade, cabecalhos, faixas, banner, cartao presentes.
- Relatorio: [VALIDACAO_0.69.md](VALIDACAO_0.69.md).

## Legendas dos verticais alinhadas ao zero 0.68

- As legendas MANUAIS dos dois verticais (por modelo e por ferramenta, VerticalCharts.swift) ganharam o mesmo recuo das automaticas: .padding(.leading, 48) no HStack dentro do ScrollView — comecam sob o zero do eixo Y. Na 0.67 elas tinham ficado sem recuo (colavam a esquerda) porque o ChartZeroLegend so cobria as legendas automaticas.
- REGRA consolidada: TODA legenda inferior (automatica via ChartZeroLegend ou manual dos verticais) comeca no recuo do zero (48 pt da borda do card).
- Relatorio: [VALIDACAO_0.68.md](VALIDACAO_0.68.md).

## Cores consistentes nos toggles 0.67

- CAUSA do "3 toggles da mesma cor": SidebarModelsSection usava Palette.modelColor (cor BRUTA por hash — glm-5.3-flash/swe-2/gpt-6-astra colidem no mesmo slot 0x64748B) enquanto os graficos usam distinctHexes (desempate por vizinho com sal). FIX: sidebar de MODELOS usa distinctHexes(for: models.map(\.name)) (lista em ordem de uso, mesma cabeca dos graficos) e sidebar de FERRAMENTAS usa distinctSeriesColors(for: lista alfabetica, mode: .brand) — mesma resolucao das series. VerticalToolBarChart tambem migrou de Palette.color para distinctSeriesColors (alfabetica, panel.colorMode). modelColor REMOVIDO da Palette (era a armadilha; distinctHexes e o caminho).
- REGRA: cor de modelo/ferramenta em QUALQUER superficie vem do resolvedor com desempate (distinctHexes/distinctSeriesColors), nunca do hash/configurado bruto. Teste modelosDaColisaoDeBaseRecebemCoresProprias cobre a tripla reportada.
- Relatorio: [VALIDACAO_0.67.md](VALIDACAO_0.67.md).

## Titulo da barra 0.70 (b68)

- "TokenGraph" volta como TITULO DE JANELA (navigationTitle na detail): texto simples na esquerda, SEM capsula — e assim que o sistema renderiza o navigationTitle. A capsula de vidro do macOS 26 so ocorre em itens customizados de toolbar (ToolbarItem .principal com Text ou Button .plain: TODOS ganham bolha). NAO usar ToolbarItem para titulo em nenhuma forma; sempre navigationTitle. (b67 ficou sem titulo nenhum por um build, a pedido.)

## Titulo centralizado e textos curtos 0.63 (corrigido na 0.66)

- Titulo "TokenGraph" CENTRALIZADO via ToolbarItem(placement: .principal) envolto em Button com .buttonStyle(.plain) — o macOS 26 desenha uma capsula de vidro em volta de QUALQUER item da barra; o .plain remove a capsula e o texto fica puro no meio. O navigationTitle da detail foi REMOVIDO (com navigationTitle o titulo aparecia DUPLICADO: um na esquerda e o centralizado na bolha). NAO restaurar navigationTitle na detail nem trocar o .plain.
- Botao de recolher a sidebar intacto; par Desfazer/Refazer permanece com .navigation (esquerda). NAO mover o recolher nem desalinhavar o principal sem pedido.

- Titulo "TokenGraph" CENTRALIZADO via ToolbarItem(placement: .principal) (headline). Botao de recolher a sidebar intacto; par Desfazer/Refazer permanece com .navigation (esquerda) — com o titulo centralizado eles deixam de encostar no titulo. NAO mover o recolher nem desalinhavar o principal sem pedido.
- Textos encurtados com confirmacao por AskUserQuestion: botao "Mais N" (era "Mais N com consumo") e avisos "Nenhuma ferramenta." / "Nenhum modelo." (eram "... com consumo neste periodo"). As dicas "Mostra as demais..." e o restante NAO mudaram (usuario marcou so avisos de lista vazia).
- Regra da sessao: qualquer texto/escopo ambiguo passa por pergunta antes de implementar (usuario explicito).
- Relatorio: [VALIDACAO_0.63.md](VALIDACAO_0.63.md).

## Abreviacoes no Adicionar e vertical por ferramenta 0.62

- Grade Adicionar 5x2 na ORDEM confirmada pelo usuario: Heatmap | Modelo (B.v.) / Token (mod.) | Ferramenta (B) / Acumulado | Modelo (B) / Ferramenta (B.v.) | Linha (mod.) / Linha (F.) | Barras (F.). Rotulos curtos via ChartKind.shortTitle; mouse over = kind.title completo; sem celula largona (10 itens). Ordem explicita no array da grade (NAO eh allCases).
- Titulos com dimensao descrita: .line = "Linha por ferramenta", .bar = "Barras por ferramenta", .stackedTools = "Empilhado por ferramenta" (decisao do usuario no AskUserQuestion). defaultPanelTitle mantem o painel empilhado como "Tokens por ferramenta". Migracao no restore (normalizePanelTitles): paineis com titulo padrao antigo (Linha/Barras/Barras por ferramenta) migram por kind; titulos personalizados nao sao tocados.
- NOVO ChartKind.toolsVertical "Barras verticais por ferramenta" (Ferramenta (B.v.), symbol chart.bar.fill, logScale default ON como o vertical de modelo, usesModels false): VerticalToolBarChart em VerticalCharts.swift — coluna por ferramenta em ordem de uso (plottedTools + totalsByTool), cor por ferramenta (color.gradient), chip de valor, legenda manual; sem corte de 1% nem limite de modelos.
- Nao reordenar a grade nem voltar aos rotulos longos sem pedido.
- Relatorio: [VALIDACAO_0.62.md](VALIDACAO_0.62.md).

## Personalizada removida da ordenacao 0.61

- "Personalizada" SAIU das opcoes de ordenacao das ferramentas (sidebar e Configuracoes, que agora oferecem so Total e Alfabetico, iguais aos modelos). Persistida com toolSort=custom migra para .usage no decode. O bloco de ordem manual com setas (customTools/moveCustomTool) e o onChange que sembravam customToolOrder sairam de SettingsViews. O caso .custom permanece no enum/toolOrder (maquina preservada, sem entrada na UI) e customToolOrder continua no settings para eventual volta.
- Relatorio: [VALIDACAO_0.61.md](VALIDACAO_0.61.md).

## Visivel nos rodapes e Indicadores em janela 0.60

- Rodape dos seletores (SidebarListFooter): rotulo "Visível:" FORA da caixa (caption secundaria) e a caixa segue mostrando so o numero. Quantidade padrao e PERSISTIDA em AppSettings: toolVisibleCount=5 e modelVisibleCount=6 (0...50, clamp); mudar no rodape grava settings; nova secao em Configuracoes "Linhas visíveis na barra lateral" com steppers para os dois.
- Secao "Indicadores" SAIU da sidebar: mesma informacao na janela "Indicadores" (IndicatorsView, id indicators), aberta por Ajuda > Indicadores (CommandGroup replacing .help). Nao voltar a duplicar indicadores na sidebar sem pedido.
- Relatorio: [VALIDACAO_0.60.md](VALIDACAO_0.60.md).

## Desfazer/Refazer e + como menu 0.59

- Store ganha REDO de verdade: redoStack + canRedo + redo(); pushUndo limpa o redo (acao nova invalida); undo/redo compartilham applySnapshot (restaura paineis, ferramentas, modelos, periodo e persiste). Teste desfazerERefazerComNovaAcaoInvalidaRefazer.
- Toolbar: Desfazer (arrow.uturn.backward) + Refazer (arrow.uturn.forward) com placement .navigation — ficam na regiao esquerda, IMEDIATAMENTE ao lado do botao de recolher a sidebar (o sistema fixa o recolher como primeiro item; nao ha API para inserir ANTES dele). Mouse over simples: "Desfazer"/"Refazer".
- Atualizar dados com arrow.triangle.2.circlepath (duas setas em circulo), mesma posicao, help simples "Atualizar dados"; contextMenu Reler preservado.
- Botao "+" SEM acao no clique: Menu com os 9 ChartKind + submenu Reabrir (paineis fechados). NAO restaurar primaryAction no + (usuario detestou o painel aleatorio); escolher o tipo no menu e obrigatorio.
- Relatorio: [VALIDACAO_0.59.md](VALIDACAO_0.59.md).

## Ordenar padronizado e explicado 0.58

- Os DOIS Ordenar da sidebar usam rotulos "Total" e "Alfabetico"; "Personalizada" PERMANECE so em Ferramentas (usuario pediu para deixar ate decidir) e o help do Ordenar explica as tres: Total (mais tokens no periodo), Alfabetico (A a Z) e Personalizada (ordem manual montada em Configuracoes > Ordem das ferramentas, setas subir/descer). Picker do models segue com 2 opcoes.
- Relatorio: [VALIDACAO_0.58.md](VALIDACAO_0.58.md).

## Contador de linhas nos seletores 0.57

- Rodape compartilhado SidebarListFooter (SidebarSections.swift): Mais/Recolher a esquerda e, a DIREITA, Picker da quantidade exibida (0...total) — pedido do usuario para os DOIS seletores (Ferramentas e Modelos). visibleCount e @State por secao (default 6, sem persistencia); escolher N volta ao modo compacto com N (0 esconde a lista); Mais N = total - N. Ferramentas e Modelos viraram SidebarSections.swift para caber no limite de 400 linhas por arquivo.
- Relatorio: [VALIDACAO_0.57.md](VALIDACAO_0.57.md).

## Texto Total na ordenacao 0.56

- Opcao do Ordenar na sidebar (ferramentas): "Total do período" (era "TOTAL do periodo"); helps das duas secoes (Ferramentas e Modelos) em "Total". Rotulos de tokens IN/OUT/TOTAL (banners, linhas da sidebar e cabecalhos de paineis) PERMANECEM maiusculos — a convencao so mudou para a palavra em prosa.

## Toolbar padronizada 0.55

- Barra com 4 controles uniformes: Desfazer (icone), Atualizar dados (icone arrow.clockwise com help; contextMenu Reler todas as fontes preservado), Paineis (menu com SO Recolher todos e Expandir todos) e Novo painel = botao "+" (Menu com primaryAction addPanel; clique e segure abre Reabrir, que saiu do menu Paineis a pedido do usuario). Borda azul borderedProminent removida (mais discreto).
- Redesenhar NAO volta para a toolbar: fica so no menu Grafico da barra do sistema (ja existia la). isRedrawing segue na store para o estado interno.
- Relatorio: [VALIDACAO_0.55.md](VALIDACAO_0.55.md).

## Seletor de modelos na sidebar 0.54

- Nova secao "Modelos" na sidebar (Logo abaixo de Ferramentas neste Mac, mesmo gate showSidebarTools), copiada do seletor de ferramentas: Ordenar com DUAS opcoes (Por uso no periodo = padrao; Alfabetico; SEM Personalizada), linhas de 2 faixas (nome + TOTAL em cima; eventos a esquerda e IN/OUT a direita embaixo), toggle na cor do modelo (Palette.modelColor), compact prefix(6) + "Mais N com consumo" + Recolher.
- TODOS os modelos nascem LIGADOS (pedido explicito). `AppSettings.disabledModels: [String]` (normalizados) e `modelSort: ToolSortMode` persistidos; `setModelEnabled`/`isModelEnabled` na store; undo via UISnapshot.disabledModels.
- Desligar um modelo FILTRA eventos por nome cru (mapeamento raw->normalizado memoizado em disabledRawModelSet) ANTES das agregacoes: modelBars, allModelStats, modelBuckets e insights do heatmap ("Mais usados"/"Uso recente") perdem o modelo e suas variantes de esforco. Modelos fixados (pinned) desligados tambem saem: desligar vence. Inventario da sidebar (inventoryByModel) usa activeEvents: desligado continua listado, apagado; desligar FERRAMENTA tira os modelos dela da lista.
- Agregacao nova: `Aggregation.inventoryByModel(events:range:tools:)` (passe unico, [String: TokenTotals] com eventCount) memoizada como store.inventoryByModel; `sidebarModels(range:)` ordena por modelSort. ToolSortMode reutilizado; .custom cai em uso para modelos.
- Nao adicionar "Personalizada" ao seletor de modelos sem pedido (usuario questionou o que ela faz; la nas FERRAMENTAS ela usa a ordem manual de Settings > Ordem das ferramentas, com setas subir/descer).
- Testes em SeletorModelosTests (nascem ligados; desligar tira de bars/insights/grandTotal e undo restaura; inventario soma variantes com eventCount/IN/OUT e respeita ferramenta desligada; ordem uso/alfabetica). 320 testes.
- Relatorio: [VALIDACAO_0.54.md](VALIDACAO_0.54.md).

## Faixa personalizada recolhida na sidebar 0.53

- Secao Periodo da sidebar mostra por padrao SO o picker de preset e a linha de status (caption do intervalo). De/Até saem da vista default e aparecem automaticamente quando o preset e Personalizado (unico caso em que sao editaveis — antes ficavam visiveis, desativados e esmaecidos). Trocar para outro preset recolhe de novo. Sem estado persistido: todo launch nasce recolhido.
- Nao restaurar os DatePickers permanentes sem pedido explicito.
- Relatorio: [VALIDACAO_0.53.md](VALIDACAO_0.53.md).

## Linha de ferramenta da sidebar em 2 faixas 0.52

- toolRow (SidebarToolsSection): linha UNICA com nome + TOTAL em cima e, embaixo, "N eventos" grudado a esquerda e "IN ... | OUT ..." colados a direita (mesmo HStack com Spacer). PEDIDO EXPLICITO: sem mudar fontes, textos, cores ou espacamentos — so a disposicao. Nao voltar a 3 faixas nem mexer na tipografia.
- O espaco ganho e convertido em mais linhas visiveis: compact mostra prefix(6) (era 4; 4x3 linhas = 6x2 linhas na mesma altura) e o botao "Mais N com consumo" conta a partir de 6.
- Relatorio: [VALIDACAO_0.52.md](VALIDACAO_0.52.md).

## Barra de ferramentas do painel removida 0.51

- O ToolPicker (chips com toggle e IN/OUT) que aparecia acima do primeiro painel aberto foi EXCLUIDO a pedido do usuario: ele "pulava" de grafico em grafico (mostrava no primeiro painel nao recolhido, via showToolPicker no ContentView) e era redundante com a sidebar. Lig/desligar vive na sidebar (Ferramentas neste Mac) e na janela Ferramentas, que cobre inclusive ferramentas sem programa instalado (isToolAvailable inclui historico).
- Codigo morto removido junto: ToolPicker.swift, AppSettings.showPanelTools (setting e toggle "Exibir seletor acima do primeiro grafico" em Settings), UsageStore.selectableTools(range:), beginChipEdit/chipUndoOpen (agrupamento de undo exclusivo dos chips) e o teste selecionaveisExigemConsumoNoPeriodo, que cobria a API removida. ToolExpansion migrou para SidebarView.swift (uso da sidebar). sharedTools/setToolsOnAllPanels continuam (regra de reabrir painel e newcomers).
- Nao restaurar o seletor no painel nem o setting sem pedido explicito do usuario.
- Relatorio: [VALIDACAO_0.51.md](VALIDACAO_0.51.md).

## Periodo persistente e titulo sem slop 0.50

- O periodo escolhido pelo usuario agora persiste: `AppSettings` ganha `periodPreset`, `customPeriodFrom` e `customPeriodTo`; `applyPreset`, `setCustomPeriodFrom/To` (novos setters usados pela sidebar) e `undo()` chamam `persistPeriod()`. O init restaura o preset e reancora correntes no instante atual; custom restaura as datas gravadas. Sem isto, cada abertura voltava a `last7d` e o heatmap trocava de formato (diario 24x1h para semanal 6 faixas de 4h) so porque os dados foram atualizados. Janelas moveis continuam deslizando a cada recarga (contrato da 0.36 preservado); o que persiste e a escolha do preset, nao o instante.
- Titulo de painel e um NOME curto: `ChartPanel.acceptedTitle(_:kind:limit:)` rejeita texto que enche o limite de 80 (colagem de resposta de IA) ou vazio e devolve o titulo padrao do tipo do grafico (ex.: "Mapa de calor"). Vale na edicao (`editPanel`) e no carregamento do layout (abertos e fechados), e a limpeza e gravada de volta no settings na mesma abertura. SUBSTITUI a politica da 0.49 (sanitizar e manter o texto truncado), que deixava o slop reportado como titulo do primeiro grafico. `sanitizedTitle` continua como limpador interno (travessao, quebras, espacos).
- Init do UsageStore dividido em `restorePersistedLayout()` e `restorePersistedPeriod()`; migracao 0.42 e normalizacao de titulos gravam settings de volta somente quando mudam.
- Testes em TituloEPeriodoTests: colagem real (edicao, carregamento, gravacao da limpeza, fechados), periodo que sobrevive a reabertura (today e custom) e undo do periodo gravando a escolha. Suite: 317 testes.
- Relatorio: [VALIDACAO_0.50.md](VALIDACAO_0.50.md).

## Temas novos e heatmap a prova de compilacao 0.49

- AppTheme ganha paper, mint e win98 (todas as 8 superficies + rampa do heatmap): paper claro de papel (fundo 0xF7F5F0, acento azul-tinta 0x3B6EA5), mint claro (fundo 0xF0FAF5, acento esmeralda 0x10B981), win98 retrô (fundo teal 0x008080, cartao cinza 0xC0C0C0, acento navy 0x000080). Extras anteriores mantidos por decisao do usuario; seletor em 24 opcoes.
- Ponto fragil eliminado: heatmapColors era dicionario com force unwrap (tema sem entrada crasharia no primeiro heatmap e o compilador nao pega); heatmapSteps agora e switch exaustivo de expressao — tema novo sem rampa NAO compila. Caso .system dentro do switch (o if anterior nao dispensava exaustividade).
- Testes novos em PaletteModelTests: rampa de 4 passos distintos para TODOS os temas, politica de colorScheme (nil so no system) e nome de exportacao (ExportNaming.fileName: prefixo TokenGraph-, sem espacos, ASCII, carimbo ISO basico ate segundos). O teste pegou de imediato um bug do primeiro rascunho (interpolacao de [Character]).
- Exportacao de PNG via ExportNaming.fileName (Core, testavel): `TokenGraph-<titulo saneado>-<yyyy-MM-ddTHHmmss>.png` — o arquivo salvo NUNCA tem espaco (doc usa placeholder entre sinais de menor/maior).
- Seletor de tema na sidebar (Section Aparencia, acima de Ferramentas neste Mac): dropdown com Sistema no topo, grupo Escuros alfabetico, grupo Claros alfabetico (SidebarView: darkThemes/lightThemes ordenados por title).
- Lista de modelos do heatmap DENTRO da grade (overlay top-trailing, material 240pt, estilo slopmeter, pedido do usuario; revertivel): insightModelsBlock reutilizado, dados completos (Mais usados + Uso recente nao-redundante); streakInsights permanece abaixo do grafico. modelInsights removido (sem codigo morto).
- Guardas de titulo de painel (slop de IA colado no campo virou titulo real, pego pelo usuario): ChartPanel.sanitizedTitle (trim, \\n/\\t como espaco, em/en dash como hifen, espacos colapsados, limite 80 + ellipsis), aplicado em UsageStore.editPanel (keyPath == \\.title) e no carregamento do PanelLayout (painéis abertos e fechados). Teste colagemAcidentalNaoViraTituloDePainel usa o slop real reportado. (Politica substituida na 0.50: colagem que enche o limite volta ao titulo padrao do tipo, veja secao 0.50.)
- Campos de texto auditados: titulo do painel (guardado), caminho em ToolsWindow (contexto de caminho, baixo risco), nome de colecao e HEX em Settings (nome renomeavel e visivel so no seletor; HEX ja validado) — sem guarda adicional por decisao de escopo.
- Relatorio: [VALIDACAO_0.49.md](VALIDACAO_0.49.md).

## Auditoria externa aplicada 0.48

- Auditoria de bugs por agente externo foi VERIFICADA item a item antes de aplicar (2 confirmados, 2 refutados com prova, 2 com severidade derrubada): nunca aplicar findings de terceiros sem validar no codigo e no dado real.
- #1: warning "Dados anteriores preservados" so quando `events.count > offset` (ha dado preservado); falha sem historico mostra so o erro. Teste `falhaSemDadoAnteriorNaoAlegaPreservacao`.
- #6: aviso "Uso nao medido na fonte local" generalizado para todo o catch-all presente no disco (era hardcoded [.kimi, .cursorAgent]); cobre Claude Code Desktop (nao grava usage local, ver memoria claude-desktop-sem-usage-local) e Amp.
- #8: withSnapshot reporta as duas falhas quando divergem (`SnapshotFallbackError`); falha identica preserva o erro original com o tipo (teste `withSnapshotReportaFalhaOriginalEFallback`).
- REFUTADOS e arquivados: #2b (knownAvailableTools nasce com allCases em UsageStore.swift:135-136), #7 Hermes (sessao EXCLUI task usage: s.input == soma das task-vazias; nao subtrair task-filled e correto), Amp "dado em ~/.config/amp" (so plugins/ vazio), Kilo loader (kilo.db schema estilo OpenCode obtido, mas 0 linhas de mensagem — guardado para quando houver dado).
- Relatorio: [VALIDACAO_0.48.md](VALIDACAO_0.48.md).

## Borda de cabelo nos paineis e export Cursor direta 0.44

- PanelCard ganha overlay `strokeBorder(theme.cardBorder, lineWidth: 1)` sobre o card inteiro (cabecalho, seletores e grafico), por pedido do usuario: linha branca/cinza fina separando cada unidade.
- `AppTheme.cardBorder` (Theme.swift) dirige a cor por tema: `separatorColor` do sistema no tema automatico; branco 14% nos temas escuros e preto 10% nos claros. Borda nao entra no PNG exportado (exportBody nao e o card).
- CursorLoader: exportacao tenta primeiro `directSession` (URLSessionConfiguration.ephemeral com `connectionProxyDictionary = [:]`, conexao direta), depois `URLSession.shared` (proxy do sistema) como fallback; 3 variantes de cabecalho por sessao, 10 s por tentativa e 45 s de prazo total, para a passada direta nunca consumir sozinha o fallback. Motivo: WPAD/PAC ativo com host `wpad` insolvente travava todas as tentativas ate o prazo; direto confirma 200 em ~2 s.
- Insights do heatmap: `HeatmapInsights.recentIsRedundant` (recentModels == topModels) esconde a secao "Uso recente" quando a janela recente cobre o periodo inteiro (sempre em periodos de ate 30 dias); antes as duas secoes exibiam listas identicas.
- Relatorio: [VALIDACAO_0.44.md](VALIDACAO_0.44.md).

## Modelo efetivo por resposta do Devin 0.43

- DevinLoader le `metadata.generation_model` de cada mensagem; `sessions.model` e apenas fallback. O seletor do Devin troca o modelo no meio da conversa SEM atualizar sessions.model, e o consumo inteiro ficava rotulado como o modelo de criacao da sessao (swe-2-high na pratica): 2.389 respostas e 456M de tokens re-rotulados no historico do usuario, incluindo claude-opus-5-5-medium e gemini-3-8-flash-medium.
- Passos auxiliares do Devin (compactor, summarizer; lista fechada em `DevinLoader.auxiliaryGenerators`) contam no modelo padrao da sessao, por decisao do usuario. O detail do loader informa quantas respostas usaram auxiliar.
- Regra geral para qualquer fonte, valida para futuras ferramentas: modelo efetivo POR REGISTRO vence modelo de sessao/conversa; o da sessao e so fallback quando o registro nao traz o proprio. Codex, Zcode, OpenCode (por mensagem), Hermes (session_model_usage), Cursor (CSV por linha), Grok (modelUsage) e Qwen (registro de API) ja seguem; so o agregado por sessao do OpenCode mantem session.model como fallback residual.
- Re-rotulagem e automatica e sem migracao: devin e recarregado inteiro a cada varredura.
- Relatorio: [VALIDACAO_0.43.md](VALIDACAO_0.43.md).

## Guardas de texto, cores vizinhas distintas e ordem de paineis 0.42

- Barras por modelo (horizontal): o texto `valor | percentual` fica em linha unica (`fixedSize` + `lineLimit(1)`), com guarda (`Spacer(minLength: 12)`) entre nome e valor; o espacamento entre as linhas do bloco NAO muda (spacing 4 preservado por pedido do usuario).
- Vertical por modelo: dominio proprio `verticalValueDomain` (ChartSupport.swift); a maior barra ocupa ~87% da altura em linear E em log. Em log a folga tem que ser resolvida no espaco dos logaritmos (`exp(log(pico)/0.87)`); multiplicar o teto nao resolve porque log comprime o ganho relativo.
- Log default no vertical: `addPanel` e `defaultLayout` criam paineis `.modelsVertical` com `logScale: true`; migracao unica via `settings.migratedVerticalLog` ticka paineis verticais existentes no primeiro carregamento e persiste flag + layout; releituras respeitam o toggle do usuario.
- Cores por modelo: `modelHexes` refeita com 12 matizes separados (minimo ~53 de distancia RGB entre pares) e `Palette.distinctHexes(for:)` desempata na ordem de exibicao (janela de 3 vizinhos, distancia RGB < 72 gera troca por candidato derivado do nome com sal). Horizontal, vertical, legenda e chip usam o mesmo mapa: mesma ordem de exibicao => mesmas cores nos dois graficos.
- Cores por ferramenta: `Palette.distinctToolHexes`/`distinctSeriesColors` aplicam variantes de luminosidade (fatores 0.3/-0.3/0.5/-0.5/0.65/-0.65, escolhendo a mais distante dos vizinhos recentes) do tom configurado pelo usuario quando vizinhos ficam a menos de 72; usadas por SeriesChart, StackedToolChart e ToolHoverCard (mesma ordem alfabetica de ferramentas nos tres).
- Seta para cima ao lado do X no cabecalho: `movePanelUp` com undo e persistencia do layout; no primeiro painel o botao fica desativado e com opacidade 0.3.
- Relatorio: [VALIDACAO_0.42.md](VALIDACAO_0.42.md).

## Escala cheia e degradê do zero 0.41

- Plot do painel Barras verticais por modelo usa maxHeight infinita: a maior barra preenche a area disponivel, com o respiro do dominio (max*1.1) apenas para o chip do valor.
- Capsula do painel Barras por modelo e relativa ao maior modelo do periodo (nao ao TOTAL; o percentual do texto segue do TOTAL).
- Degrade: cor pura na ponta do valor e tom escuro no zero, nos dois sentidos (vertical: topo puro, base escura; horizontal: inicio escuro, ponta pura).
- Relatorio: [VALIDACAO_0.41.md](VALIDACAO_0.41.md).

## Valor do modelo acima da barra 0.40

- O valor do painel Barras verticais por modelo fica ACIMA do topo da barra (annotation position .top), em chip na cor do modelo com texto branco; nunca overlay dentro da barra, que em barras baixas colidia com os rotulos do eixo X.
- Relatorio: [VALIDACAO_0.40.md](VALIDACAO_0.40.md).

## Degrade, valor e legenda nos graficos de modelo 0.39

- Paleta deterministica por nome de modelo em Palette.modelColor/modelGradient (hash estavel, 12 cores): mesmo modelo, mesma cor em qualquer painel; vertical e horizontal compartilham as cores.
- Barra vertical: degrade do tom base no topo para a versao escurecida na base, valor compactado em branco no topo da coluna e legenda manual abaixo com linha extra de respiro entre o eixo e a legenda (legenda automatica desligada).
- Barra horizontal: capsula com o mesmo degrade no sentido da barra e track na cor do modelo a 12%.
- Relatorio: [VALIDACAO_0.39.md](VALIDACAO_0.39.md).

## Barras verticais com cor por modelo 0.38

- O painel Barras verticais por modelo usa foregroundStyle(by: Modelo), a mesma mecanica de cor por modelo de Linhas por modelo e Tokens por modelo; rotulo do eixo X na fonte padrao dos demais graficos (nunca reduzir a fonte do rotulo para caber).

## Agrupamento de variantes de esforco 0.37

- normalizedModel remove sufixos terminais de esforco em lista fechada (low, medium, high, xhigh, fast, slow, max, thinking, rapido), iterativamente e sem esvaziar o nome: variantes do mesmo modelo base somam numa linha (cursor-grok-4.5, swe-2, kimi-k3, claude-opus-5).
- Nomes de produto ou modelo distinto da familia NUNCA entram na lista de sufixos: flash, pro, mini, luna, sol, terra, astra, sonnet, opus e versoes (swe-1-6 vs swe-2) seguem separados. Ferramentas diferentes tambem seguem separadas (cursor-grok-4.5 vs grok-4.5).
- A lista de sufixos e fechada de proposito: nova variante de esforco so entra com evidencia de uso real e teste.
- Relatorio: [VALIDACAO_0.37.md](VALIDACAO_0.37.md).

## Periodos correntes e deteccao ampliada 0.36

- Periodos tem duas semanticas: correntes (Hoje, Semana atual, Mes atual, Ano atual ancorados a 0h local; a semana comeca na SEGUNDA) e janelas moveis (Ultimas 24 h fixas em 86400 s; 7 dias; 2 semanas = 14 dias; 30 dias; 3 e 6 meses; 365 dias, contados de agora). Ordem do menu = `allCases`: o valor QUEBRADO do calendario vem antes da janela movel equivalente (Hoje, 24 h, Semana atual, 7 dias, 2 semanas, Mes atual, 30 dias, 3 meses, 6 meses, Ano atual, 365 dias, Personalizado) e Personalizado fecha. `PeriodPreset.migrated` traduz valores antigos (day/week/month/year, e `fifteenDays` para `weeks2`) e loga valor desconhecido; nunca lancar erro em raw desconhecido. Correntes reancoram sozinhos na virada do dia via `slideCurrentPeriodIfNeeded`.
- Bug do Devin corrigido em duas camadas: UsageSources.extensions(for: .devin) inclui db/vscdb com accepts de sessions.db e state.vscdb na raiz; e UsageCache.currentStamps trata raiz-arquivo como stampavel pela extensao (json, jsonl, db, sqlite, vscdb), sem depender do catalogo da ferramenta. Regra: raiz-arquivo declarada e fonte canonica, sempre stampavel. Sem stamp o canReuseTool compara vazio com vazio e reusa para sempre (foi o congelamento do Devin).
- Ferramentas novas: antigravity (raiz ~/.gemini/antigravity, leitura alvo em conversations), dsh (comando dsh, apps DSH Desktop e Open DeepSeek Harness Desktop, dados ~/.dsh, ledger de uso em ~/.dsh/dsh-usage), codeamp e freeamp (raizes convencionais, sem instalacao na maquina). Qoder ganhou apps Qoder/Qoder IDE, comando qoder e leitura real em ~/.qoder/projects (nesta maquina o transcript registra usage zerado: 0 eventos e o valor correto da fonte); mimo ganhou o app Xiaomi MiMo AI. MiMo desktop e Electron sem banco de tokens legivel: deteccao de instalacao apenas.
- scanForTools no menu Grafico (Procurar ferramentas instaladas): marca pendingDetectionRefresh e recarrega por stamps, sem consulta remota; bootstrap e refreshFromDisk semeiam paineis apos a deteccao completar (seed pos-deteccao), para ferramenta descoberta entrar nos paineis na propria passada.
- Novo painel Barras verticais por modelo (ChartKind.modelsVertical): mesma agregacao de modelos (variantes do mesmo nome somadas por normalizedModel; familias distintas como flash nunca agrupadas), toggle Log.
- pinnedModels por painel (ChartPanel, persistido): modelos fixados entram em modelBars/modelBuckets mesmo abaixo do corte de 1% ou do limite; menu Adicionar modelo lista o levantamento completo (allModelStats) com acao Fixar e solta qualquer fixado, inclusive sem evento no periodo. Cache de agregacao inclui os fixados na chave (separador fora do alfabeto de nomes). Painel de modelo nao mostra seletor de Cores (nao tinha efeito).
- Revisao externa read-only do diff (Devin CLI) em 2026-09-24: 3 achados P2 (reancoragem, leitura do Qoder, corrida deteccao/seed) corrigidos no mesmo round, alem dos P3 aceitos (ordem do menu, 24 h fixas, log de raw desconhecido, plural do heatmap, comandos qoder, guard de usesModels). Relatorio: [VALIDACAO_0.36.md](VALIDACAO_0.36.md).

## Sidebar enxuta e Tokens por modelo 0.35

- Menu da esquerda usa sidebarTools: instaladas e com consumo no periodo. Instaladas sem uso e nao instaladas ficam somente na janela Ferramentas. O seletor de chips (selectableTools) exige consumo; historico com consumo segue selecionavel mesmo sem programa.
- Novo painel "Tokens por modelo" (ChartKind.stackedModels): barras empilhadas por dia por modelo de topo, com serie "Outros" que fecha a barra no TOTAL do dia. Mesmos controles e forma do Tokens por ferramenta; cores e limite seguem as regras de modelos.
- Relatorio: [VALIDACAO_0.35.md](VALIDACAO_0.35.md).

## Abertura verificada e cache a prova de corrupcao 0.34

- Nenhum dado do usuario em teste: store com preferencias injetadas neutraliza leitura e escrita do cache; `persistsUserData` expoe o modo. Teste compara a data do cache real antes e depois de uma recarga.
- Listas com chave repetida nao podem derrubar a interface: `uniqueByTool()` sanitiza status na carga e na recarga; sidebar e heatmap usam construcao segura. Cache com status repetido dispara releitura completa e e regravado.
- Empacotamento passa a verificar a abertura: app copiado para pasta temporaria, aberto, vivo por 12 s e sem relatorio de falha novo; caso contrario o empacotamento falha. SMOKE_TEST=0 desliga.
- Falha de fontes, falha ao gravar cache e status repetido registram em log do sistema.
- Relatorio: [VALIDACAO_0.34.md](VALIDACAO_0.34.md).

## Origens adicionais e disparos 0.33

- Disparos: titulo de painel grava settings com debounce de 400 ms e flush ao sair de cena; ligar ferramenta persiste o layout; denseCumulative e memoizado (hover nao recalcula a serie densa); a varredura de programas roda na abertura, em recarga forcada, ao mudar origens e no botao de Settings, nunca em recarga leve.
- Origens: CustomSource (ferramenta + caminho) em AppSettings, validado como a varredura (existe, legivel, arquivos reconhecidos) e com a pasta inicial como padrao. UsageSources.stampRoots leva as raizes customizadas a leitura, aos stamps e a reutilizacao de cache. Adicionar ou remover origem relê na hora.
- Sidebar: somente instaladas. A lista completa vive na janela "Ferramentas" (menu Grafico e Settings), com nao instaladas esmaecidas e o gerenciador de origens. O seletor do painel usa instaladas mais as com historico/uso.
- Relatorio: [VALIDACAO_0.33.md](VALIDACAO_0.33.md).

## Layout de paineis entre sessoes 0.32

- PanelLayout (panels, closedPanels, knownAvailableTools) persiste em AppSettings; chave opcional, retrocompativel. Nil significa nunca personalizado e o layout padrao volta a ser semeado.
- O init do UsageStore restaura o layout antes de qualquer semeadura; bootstrap nao ressuscita painel retirado. userChangedPanels e didSeedPanels nascem travados no restore.
- Toda mutacao de layout chama persistPanelLayout: editPanel, addPanel, closePanel, reopenPanel, removePanel, replacePanels, setToolsOnAllPanels, setPanelsCollapsed e undo.
- knownAvailableTools viaja no layout; newcomers continuam somando aos paineis restaurados, sem depender da sessao em que apareceram.
- Relatorio: [VALIDACAO_0.32.md](VALIDACAO_0.32.md).

## Deteccao e coleta confiaveis 0.31

- Registro unico no ToolID: commandNames, applicationNames e directoryAliases moram junto de sessionRoots. Novas ferramentas se declaram em um lugar; o scan consome o registro e o teste barra colisao de nomes.
- Deteccao roda junto de bootstrap e refreshFromDisk, alem do botao de Settings. Sem timer; a recarga e o gatilho.
- discoveryRoots (deteccao e disponibilidade) = sessionRoots mais variantes ~/.<alias>, ~/.local/share/<alias> e ~/.config/<alias>. Leitura e stamps seguem em sessionRoots.
- Agentes conhecidos sem integracao (lista curada em ToolDetection.unsupportedAgents) aparecem em Settings quando instalados; sem ferramenta ficticia nem totais inventados.
- withSnapshot aceita timeout; o banco do Devin usa 30 segundos para copia consistente apos tentar leitura direta. Banco aberto em WAL e legivel durante escrita, coberto por teste.
- Relatorio: [VALIDACAO_0.31.md](VALIDACAO_0.31.md).

## Devin com uso real 0.30

- Roots do devin apontam para os dados que existem de fato: `~/.local/share/devin/cli/sessions.db` e os state.vscdb de Devin e Devin - Next em Application Support. O antigo `~/.devin` so guarda configuracao de extensoes, sem uso.
- DevinLoader le, por resposta do agente em message_nodes, o JSON de metrics com input_tokens, output_tokens, cache_read_tokens e cache_creation_tokens. Cache entra no IN, conforme a convencao de OMP/Pi e Claude. Data e o created_at da mensagem; modelo vem da sessao correspondente via LEFT JOIN, que preserva contadores de sessao removida.
- As GUIs Devin.app e Devin - Next.app compartilham o mesmo banco do CLI; os vscdb delas nao guardam tokens.
- Bancos em escrita sao lidos por snapshot readonly; json_valid isola linhas malformadas sem derrubar a importacao. Schema incompativel falha alto com erro claro.
- Relatorio: [VALIDACAO_0.30.md](VALIDACAO_0.30.md).

## Recarga e revisao final 0.28

- Tolerancia a fonte removida cobre tanto a enumeracao quanto a coleta posterior de stamps. Omitir somente inexistencia comprovada; erros reais continuam propagados.
- Snapshots sem status devem ser normalizados na tarefa de fundo, antes de chegar ao MainActor. Nao voltar a percorrer eventos ou consultar presenca em disco no fallback da interface.
- Testes de remocao usam operacoes reais em diretorios temporarios, com ponto de leitura injetado para evitar corridas aleatorias.
- Relatorio: [VALIDACAO_0.28.md](VALIDACAO_0.28.md).
