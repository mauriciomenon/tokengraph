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

# Pendencias de recuperacao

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

## Continuacao 0.172 - qualidade temporal

- F14 entregue: precisao temporal exibida em painel/PNG/Indicadores, inclusive historico/cache; warning do importador conservado como falha de leitura. Fonte 941c426, build 219 / 0.172.0 instalado, arm64, assinatura/copia/About/X/export conferidos.
- 71 testes focados/quatro suites, strict lint/diff check PASS. CodeRabbit oito fontes limpas; dois testes zero findings com completed_with_warnings, revisao parcial. GLM/Kimi suplemento PASS, dois intentos reais sem ferramentas/retry visivel; escopo e limites em VALIDACAO_0.172.md/EVIDENCIAS_0.172.json.
- GUI/SQL: semana 384 versus dia 97 registros sem horario individual declarado; Undo restaura semana/384. Manifesto 64.835 igual ao SQL, failedTools vazio, quick_check OK; 175 Devin/TOTAL 21.840.364/vinte campos iguais ao baseline. Preferencias semanticamente conservadas.
- P3: Indicadores usa o titulo Falha na leitura para ressalvas de conciliacao legada preservadas fora dos totais. Refinar rotulo sem esconder falhas reais. Render sintetico 500 pontos cortou controles/texto; nao valida janela estreita.
- Continuam parciais: proveniencia dos 175 Devin, cliente/gateway explicitamente juntos, outras fontes e perfil prolongado. Sem nova varredura de 150 DB, suite completa, scanners, SIGKILL ou outras plataformas. Proxima atividade: evidencia primaria de identidade/horario e politica de camadas. Commits locais somente.

## Continuacao 0.171 - limites atuais

- Build 218 / 0.171.0, fonte 7fc4333 instalado em /Applications, arm64, assinatura/hash/abertura conferidos. Correcoes opt-in OpenCodex/activeEvents/caches, SQLite e inventario preservados. Selecao explicita existente continua valendo; disabled prevalece.
- Retificacao: a afirmacao anterior de OpenCodex desligado era incorreta. O padrao o ligava por dados no periodo. Novo default exige selecao explicita, sem deduplicar por vetor ou aposentar registros. Politica para cliente/gateway explicitos juntos continua parcial.
- GUI 217: About X/Esc, Devin off atraves dos periodos, semana propria versus mes global, Log em dois empilhamentos e seis passos de Desfazer. GUI 218: About 0.171/X; gateway off/on/Undo e diferenca de 1.724.070 igual ao SQL. Sete valores exatos por build iguais ao SQL; manifesto 64.422 igual ao SQL / quick_check OK. Escolhas restauradas; inventario descoberto e ordem de Set diferem do backup.
- 53 testes em 7 suites, lint e diff check PASS. CodeRabbit: 4 arquivos, 0 issues, outcome completed. Suplemento externo GLM/Kimi PASS; total de 12 pareceres, 8 PASS / 4 inconclusivos conservados. Teste antigo SelectionObservation alinhado ao F12, validado localmente e fora desses pareceres.
- 175 Devin / TOTAL 21.840.364 / hash dos 20 campos preservados; inventario de 150 SQLite sem nova ponte identidade/horario. Sem fontes novas comprovadas nao redistribuir tempo, nem certificar historico. Fontes Kimi/MiniMax/Claude Desktop/gooeypi e perfil prolongado continuam na fila.
- Relatorios VALIDACAO_0.171.md/EVIDENCIAS_0.171.json; screenshot About versionado, graficos pessoais locais. Sem suite completa, scanners, novo SIGKILL, perfil de horas, energia/hardware ou outras plataformas. Commit de codigo 7fc4333 e fechamento documental local, sem push. Proxima atividade: proveniencia individual e politica de camadas com evidencia.


## Fila recuperada 0.170 - historico

- Correcoes reproduzidas entregues no codigo e em commits locais: doze falhas, texto Visivel e teste de overflow sem mascara pelo manifesto. Validacoes focadas, sem suite completa ou scanners pesados. docs/VALIDACAO_0.170.md e fila MD/JSON sao o mapa atual; secoes anteriores preservam o historico.
- P1 proveniencia: 175 Devin/TOTAL 21.840.364 continuam intactos e sem reatesto individual. Cinco BLOBs identicos; nenhum ID/horario inventado. Pedidos Zcode/Codex historicos exigem novas fontes comprovadas, nao inferencia de vetores.
- P1 Pi: perda responseId/header corrigida no 235ec52, replay sintetico aprovado. Build 216 instalado e importacao normal concluida: 1.722 Pi enriquecidos, chaves/17 campos basicos preservados e 15 IDs de resposta/sessao exatos. BLOBs/preferencias intactos, sem escrita manual no banco/prefs/produtor. Proveniencia responseModel Pi versus selecao foi comprovada e corrigida no 74999dd/leitor Pi 2. Build 217 instalado, importacao normal e confronto pessoal concluidos: 1.722 Pi iguais por campo, 236 rotulos declarados pela resposta / 1.486 sem prova do modelo do servidor; identidade/horario/contadores/modelo de exibicao conservados, prova de modelo efetivo exige retorno da fonte.
- P2 contabilizacao cliente/gateway: 15 pares Pi/OpenCodex com vetores/ordem/duracao correlacionados e rota local comprovada, sem ID compartilhado. OpenCodex desabilitado atualmente; nenhuma dupla soma GUI desses pares. Politica de camada/proveniencia deve ser definida antes de aposentar dados ou tratar duas camadas como consumo independente.
- P2 revisao: seis pareceres em tres passagens, dois PASS/quatro INCONCLUSIVO; oito casos de triagem local passaram. TOCTOU do preflight de reparo permanece condicional, sem reproducao concorrente. CodeRabbit delta graficos concluiu apos retry com sete observacoes, cinco trivial/duas minor; triadas por contrato/performance/ticks. Suplemento IDs Pi leitor 1 dois PASS e final leitor 2/global outros dois PASS; dez pareceres, seis PASS/quatro inconclusivos. CodeRabbit Core findings 0, outcome completed_with_warnings e testes excluidos. Comentario de documentacao nao altera dados e permanece nao bloqueante.
- P2 GUI: Mac bloqueado impede About/periodos/screenshot pessoal. Renders das views reais usam dados sinteticos e nao substituem interacao pessoal. Desbloqueio manual pendente. Cinco avisos preexistentes de escala de cores vazia persistem na fixture zero; contador 1 em log conserva altura zero.
- P2 desempenho/cobertura: build 217 aos 5 min 20 s em CPU 0,0%, RSS 970.672 KiB, footprint 891,7 M/pico 1,6 G. Cortes vivos distintos de 215/216 nao demonstram causalidade ou melhoria. Amostra posterior aos 11 min 32 s: RSS 501.248 KiB/CPU 0,0%, sem benchmark ou garantia prolongada. Perfil de horas, energia/hardware/intercalacoes multiprocesso, produtores novos, Claude Desktop LevelDB, Kimi/MiniMax Agent e atribuicao exclusiva gooeypi permanecem limitados. Agregados sem horario individual nao permitem distribuicao temporal inventada.
- Fechamento documental em commit local. Proxima atividade: conferencia GUI/About/periodos apos desbloqueio manual; novas fontes comprovadas para historico incerto. Nenhum push autorizado.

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

- P3 rotulagem: tooltip Visivel de PanelControls.swift:66-67/97-98 omite os fixados extras; contrato atual e prefixo N mais fixados. Diferenca observada 6/8 versus 8/12 e compativel com pinos persistidos, sem defeito funcional de filtro demonstrado. Ajustar texto em slice GUI, conservando semantica.

## Identidades historicas e caches integrais 0.168 - historico

- Correcao entregue build 211/fonte 44a49c4; 202 testes/21 suites e seis casos apos revisao PASS. Duas sessoes historicas diretas agora TOTAL 20, sem chave ordinal sem contexto; migracao/replay ja preservavam esse caso e permanecem validados. Relatorio docs/VALIDACAO_0.168.md e evidencias docs/EVIDENCIAS_0.168.json. Nenhum defeito funcional confirmado desta rodada aberto.
- Prova anterior de BLOBs retificada: descrevia usage_legacy_imports.snapshot. Cinco conteudos integrais usage_legacy_snapshots.content/155.053.995 bytes agora conferidos SHA antes/depois e baseline/primario/backup. Todas as 711.158 chaves antigas/40 colunas comparadas, sem exclusao; 449 adicoes provadas. Os 1.353 created_at auxiliares acompanharam a propria fonte; datas de resposta/modelos/consumo intactos. Nao tratar metadata JSON inteiro como imutavel nem esse auxiliar como horario da resposta.
- P1 historico: 175 Devin/21.840.364 tokens sem prova propria permanecem inteiros e nao reatestados. Outras fontes nao recebem certificacao universal por esta conferencia.
- P2 desempenho: amostras isoladas anteriores complementadas pelo perfil curto acima; pico/fragmentacao e perfil de horas continuam pendentes. Backup diario inalterado, sem daemon nem novo SIGKILL/energia/ambientes nesta rodada.
- Revisao externa concluida Pi/GLM 117,28 s e OMP/Kimi 96,14 s, sem ferramentas/fallback; PASS limitado aos contratos fornecidos. CodeRabbit publicou duas sugestoes triviais: helper sem defeito concreto nao adicionado; fixture antigo primeiro corrigida/testada. Sources permanece completed_with_warnings, nao aprovacao limpa. Perfil curto executado na continuacao acima; proxima atividade: alocacoes com workload congelado e fontes novas para historico incerto.

## Confronto de fontes e controles 0.167 - historico

- Correcoes confirmadas entregues no build 210/origem 922967b; relatorio docs/VALIDACAO_0.167.md e evidencias docs/EVIDENCIAS_0.167.json. 294 testes focados/17 suites, lint e GUI conferidos. Pi/GLM e OMP/Kimi deram PASS nos tres contratos finais; CodeRabbit delta final concluiu sem issues. Pareceres estaticos nao certificam integralmente produtores ou dados pessoais.
- P1 evidencia historica: 175 registros Devin/21.840.364 tokens sem identidade/horario proprio recuperavel conservados. Outros produtores/agregados nao receberam nova certificacao integral por minuto; fonte ausente nao pode ser reconstruida por inferencia. Obter novos contratos e evidencias para representacoes diferentes.
- P2 desempenho: recarga pessoal inicial 39,8 s; pico RSS preliminar 4,4 GB, depois aproximadamente 1 GB. Amostra final top 0,0% CPU/MEM 2282M e ps RSS 324.880 KiB; metricas distintas, sem perfil prolongado ou garantia de ausencia de vazamento. Medir Release controlado antes de refatorar carregamento/metadata.
- P2 recuperacao/ambientes: backup diario de 86.400 s pode representar corte anterior. Processo importa enquanto existe, sem daemon. Nenhum novo ensaio de energia/hardware/SIGKILL ou outras plataformas nesta rodada; ensaios anteriores continuam historicos.
- P2 ferramentas externas: Claude 401/ECONNREFUSED, Hermes com modulo ausente, Gemini quota/timeout e inventario isolado OpenCode/Devin insuficiente nao contam como parecer. Corrigir instalacao/acesso/isolamento antes de nova tentativa; nao mudar auth nem usar fallback automaticamente. Familias Grok, GLM e Kimi reais foram utilizadas com codigo sanitizado.
- P3 CodeRabbit anterior 8f1350e..01818eb: sugestao de checar tipo BLOB na UDF e asserts extras sem defeito de chamador demonstrado; caminhos atuais usam TEXT e JSON invalido e rejeitado. Reexaminar se entrar novo chamador, sem adicionar guardas especulativas ou testes que copiem implementacao. Delta final 01818eb..922967b: completed/zero issues.

## Sincronismo de selecao e periodo 0.166 - historico

- Defeitos reproduzidos corrigidos e build 209 instalado. 225 testes focados, lint e GUI passaram. Ver docs/VALIDACAO_0.166.md e docs/EVIDENCIAS_0.166.json. Commits locais, sem push; SQLite e leitores nao foram alterados nesta rodada.
- P2 revisao: CodeRabbit recusou os tres escopos antes da analise por quota, indicando espera de 16 minutos. Repetir o mesmo diff quando liberar; nenhum parecer foi obtido nesta rodada.
- Perfil prolongado Release e limites historicos de evidencia abaixo continuam pendentes. A validacao desta rodada cobre sincronismo dos filtros e periodos, sem nova certificacao integral das fontes.

## Migracao e graficos 0.165 - historico e limites preservados

- Correcoes confirmadas entregues no build 208, SQLite pessoal migrado e GUI/About/X conferidos. Ver docs/VALIDACAO_0.165.md e evidencias JSON. 821 testes, lint/scanners pertinentes e tres SIGKILL Release passaram. Commits locais, sem push. Nenhuma correcao confirmada de contagem/horario desta rodada pendente.
- P1 evidencia: 175 registros Devin antigos sem identidade/horario proprio recuperavel, requests Zcode ausentes do produtor atual e reconciliacoes Codex historicas nao podem ser reatestados por inferencia. Preservar BLOBs e representacoes incertas; obter nova prova antes de alterar seu consumo.
- P2 desempenho: primeira reparacao de cinco BLOBs levou 176,19 s no clone e 202,56 s no pessoal; recargas 1,76/1,92 s. RSS/peak do reparo foram altos, e um ensaio Debug sob carga expirou com rollback integro. Medir perfil prolongado Release e ganho controlado antes de mudar caminhos. Grafo denso de um fingerprint pode atingir deadline e abortar atomicamente; sem garantia global de tempo.
- P2 graficos: Custom UnitPoint corrigido. Outro aviso de dimensao automatica foi observado no empilhado log em renderer isolado; sem erro de dados demonstrado. Testar largura e dimensao da marca antes de alterar geometria; conferencia da GUI 207 antes indisponivel ja foi feita no 208.
- P2 revisao externa: varias passagens Claude/Gemini/Grok executadas; fechamento final parcial por quota/timeout. Gemini PASS; Grok UNVERIFIABLE sem findings; Opus/Sonnet indisponiveis; MiniMax sem parecer. CodeRabbit final zero issues publicadas, Sources unverified findings. Nao contar essas limitacoes como aprovacao.
- P2 ambientes: energia/hardware, outras plataformas, DSH comprimido e toda intercalacao multiprocesso nao receberam certificacao nova. Importacao pertence ao processo do app: fechar janela conserva processo, Sair encerra; sem daemon. Agregados sem horario individual nao permitem inventar distribuicao por minuto.

## Base e fontes 0.164 - historico

- Correcoes confirmadas entregues, app 0.164/build 207 instalado e banco pessoal migrado. Primario/backup 670.055 linhas iguais, integrity_check=ok; zero chaves antigas ausentes ou BLOBs alterados. 801 testes/68 suites, lint e scanners finais PASS. Ver `docs/VALIDACAO_0.164.md` e duas evidencias JSON. Commits locais, sem push.
- P1 evidencia historica: 175 registros Devin sem identidade/horario proprio recuperavel, 103 requests Zcode/TOTAL 30.243.472 ausentes do produtor atual e reconciliacoes Codex antigas nao podem ser reatestados por inferencia. Representacoes incertas seguem preservadas; uma linha Cursor recebeu marcador explicito `unverified-cursor-export`, sem ser declarada duplicata comprovada. Nova evidencia e necessaria para decidir seu consumo.
- P2 desempenho Zcode: aproximadamente 585 MB lidos, 40,16 s no harness debug. Investigar filtro de eventos antes do parse apenas apos demonstrar contrato do produtor e equivalencia em fixtures; nao descartar possiveis atualizacoes de modelo em streams. Medir Release/GUI e memoria prolongada. O gargalo SQLite confirmado foi corrigido com indice parcial existente: mais de 56 s para 0,844 s na etapa reproduzida.
- P2 visual: GUI 207 nao certificada porque servidor CUA encerrou com erro -10005, inclusive apos reset. Pacote/assinatura/banco foram conferidos via CLI; nao converter falha de automacao em PASS. Proxima atividade e repetir abertura, About e periodo quando o servidor responder.
- P2 cobertura: DSH comprimido nao teve novo confronto independente; Gemini atual sem dados reais foi coberto por fixtures. Hermes/Grok agregados nao permitem inventar distribuicao por minuto. Claude usa ultimo bloco conhecido com precisao segmento, sem atestacao da conclusao API no servidor. Campos desconhecidos de novos schemas exigem contrato e fixture.
- P3 CodeRabbit final: duas sugestoes triviais de mensagem exata de erro nos testes de contexto/cap Claude. Fixtures atuais controlam o contexto e UUID compartilhado e a suite passou; sem finding de codigo. Reforcar assertions ao alterar esses casos, sem refatoracao transversal.
- Importacao pertence ao processo do app: janela fechada conserva processo, Quit termina; sem daemon. Suite cobre rollback/concorrencia/cancelamento; ensaios fisicos SIGKILL registrados pertencem ao build 206. Energia/hardware, GUI Release prolongada e outras plataformas permanecem sem certificacao.
- Tres familias externas PASS apenas no pacote final delimitado; CodeRabbit/skills e confrontos reais complementam a revisao, nao certificam universalmente o historico. Captura original sanitizada, raw enriquecido e metadados opcionais conservam evidencia sem inventar campos ausentes.

## Horarios e persistencia 0.163 - historico

- Defeitos confirmados de horario/duplicidade Devin e MiniMax corrigidos, primario/backup SQLite atualizados e build 206 instalado. Ver `docs/VALIDACAO_0.163.md` e duas evidencias JSON. 748 testes/60 suites PASS; CodeRabbit/skills e tres familias externas usados, com Grok em escopo menor. Commits locais, sem push.
- 175 registros Devin/TOTAL 21.840.364 nao possuem prova suficiente para recuperar identidade/horario proprio; preservar com aviso e reconciliar somente com nova evidencia. As 1.522 representacoes incertas anteriores continuam arquivadas fora da soma. Nao inventar identidade/delta nem apagar originais.
- A auditoria anterior conferia nodes/vetores, mas nao o horario e a unicidade da resposta. Suas conclusoes temporais foram superadas pela 0.163. Cinco BLOBs antigos e todas as chaves fisicas permanecem preservados; nao ha cache binario ativo de uso.
- Perfil controlado/prolongado de memoria e hardware/energia/Intel/Windows/Linux nao certificados. Clone Devin debug teve RSS maximo 1.492.123.648 bytes; GUI final em repouso amostrada CPU 0,0%/RSS 518.928 KiB. Nao alegar ausencia universal de vazamentos.
- Semgrep scoped teve parsing aproximadamente 100%/zero findings; os limites de parsing global anteriores permanecem historicos. Ultima suite/SwiftLint/Gitleaks PASS. Quinze ensaios isolados:11 SIGKILL reais, quatro concluidos antes do sinal,cinco kills no marcador anterior ao commit. Nenhum kill pessoal.
- Metadados raw diferentes mantem merge json_patch anterior; a correcao atual garante idempotencia/raw identico com nulls. Mudancas de schema/paths/IDs e fontes genericas sem identidade exigem fixtures e prova de equivalencia antes de novas aposentadorias. Rotulos pt_BR/en_US foram testados; todos os locales nao certificados.
- Proxima atividade: recuperar dados incertos quando houver nova fonte comprovada e repetir conferencia por identidade/horario diante de mudanca do produtor. Nenhuma correcao confirmada de contagem/horario pendente neste escopo.

## Importacao e persistencia 0.162 - historico

- Correcoes confirmadas, app instalado e evidencias entregues em `docs/VALIDACAO_0.162.md`. SQLite schema 2/snapshot 15, cinco BLOBs integrais, 38.129 promocoes contabilizadas e zero registros anteriores sem correspondente. Nao ha patch confirmado pendente desta rodada.
- SwiftLint global 574 alertas/41 erros resolvido: zero alertas no codigo final, regras intactas. About/X capturado e clique validado. API preservada; 713 testes/55 suites PASS.
- 1.522 representacoes incertas preservadas fora dos totais exigem fonte/identidade nova comprovada. Campos ausentes e dados ja descartados sem fonte restante nao podem ser inventados. BLOBs completos permitem investigacao posterior dos caches preservados.
- Quorum externo final parcial: Gemini PASS do pacote final; Claude quota 429 e Grok stream/rede. Tres passagens anteriores com nove respostas reais permanecem documentadas. Nao contar tentativas falhas/abortadas como aprovacao.
- Semgrep global conserva 20 limites de parsing; nove arquivos centrais finais tiveram zero findings com parsing aproximadamente 100%. Perfil prolongado de memoria, Intel/outros sistemas e falta de energia/hardware nao certificados.
- Backup periodico 24 h mantido, sincronizado pela rotina nativa na conferencia. 15 ensaios isolados passaram, sendo 11 SIGKILL efetivos e quatro concluidos antes do sinal. Nenhum kill no banco pessoal. Ausencia visual de janela fechada nao certificada porque observacao CUA pode reabri-la; processo persistiu e Quit normal encerrou.
- Migracao final em clone: 113,55 s/RSS 1.691.795.456 bytes no harness debug, repeticao 0,390 s. GUI em repouso por 30 s: CPU 0,0 a 0,1%, RSS maximo 508.880 KiB. Nao afirmar ausencia de vazamentos ou ganho global de memoria a partir dessas amostras.
- Proxima atividade: usar nova evidencia de produtor para conciliacao das representacoes incertas; ampliar durabilidade/plataformas quando houver ambiente. Aviso de depreciacao native SwiftPM permanece, sem impedir o pacote final.

## Importacao e persistencia 0.161 - historico

- Revisao em tres passagens externas e correcoes confirmadas entregues; primario/backup pessoais schema 2, cinco caches integrais incorporados, seis registros adicionais comprovados. Ver `docs/VALIDACAO_0.161.md` e `docs/EVIDENCIAS_MODELOS_0.161.json`.
- 1.522 representacoes antigas sem prova de consumo adicional permanecem arquivadas com aviso e fora dos totais. Nove sessoes Codex nao equivalentes e aliases Zcode com datas distintas exigem fonte/identidade nova; nao fabricar delta nem apagar evidencias.
- SwiftLint historico desta rodada: 574 alertas, 41 erros, exit 2; resolvido na 0.162, preservando testes e regras. Semgrep global tem 20 erros/limites de parsing, apesar de zero findings nos trechos analisados.
- Custo inicial da migracao real: 85,41 s/RSS 1.426.604.032 bytes no harness debug; recarga sem reimportacao 0,40 s. GUI amostrada em 410.592 KiB/CPU 0,0%; perfil comparativo controlado e prova de ausencia de vazamentos continuam pendentes.
- Captura de tela e clique final no About ficaram bloqueados nesta rodada. Limitacao resolvida na 0.162: tela nativa capturada, X/Fechar acionado e fechamento confirmado.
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
