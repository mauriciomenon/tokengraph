# Confronto de fontes e sincronismo 0.167

Solicitacao: usar modelos externos reais e ferramentas diferentes, confrontar dados e corrigir falhas de selecao, periodo, atribuicao e persistencia. Estado: correcoes confirmadas entregues no app instalado; confrontos locais, testes focados e pareceres finais concluidos no escopo descrito. Historico incerto e perfil prolongado permanecem parciais.

## Retificacao da prova dos caches

Na validacao 0.167, o campo legacy_blobs dos checks comparava usage_legacy_imports.snapshot: descritores sem eventos. Esse resultado prova a preservacao dos descritores, mas nao dos caches integrais. As mencoes a cinco BLOBs intactos abaixo devem ser lidas com essa limitacao. A conferencia integral foi executada posteriormente na rodada 0.168: usage_legacy_snapshots.content, cinco caches/155.053.995 bytes, SHA-256 por chave e tamanho iguais entre baseline anterior ao build 210, primario e backup. Evidencia e repeticao apos instalar 0.168 em docs/EVIDENCIAS_0.168.json; nao atribuir essa conferencia a rodada anterior.

## Estado por pedido

| Pedido | Estado |
| --- | --- |
| Corrigir selecao, periodos, horarios, identidades e campos comprovados | Entregue; testes e confrontos delimitados abaixo |
| Usar modelos externos reais, skills e plugin | Entregue com Grok, GLM e Kimi em varias passagens; CodeRabbit e skills de diagnostico/coordenacao |
| Obter parecer dos demais CLIs nomeados | Parcial; falhas reais de acesso, startup ou isolamento registradas, sem contar sucesso |
| Confrontar dados e preservar migracao/SQLite | Entregue nos cortes Devin/Pi e delta Codex; registros/BLOBs preservados |
| Certificar todo o historico e desempenho prolongado | Parcial; 175 registros Devin sem prova e outros produtores sem nova certificacao completa |
| Compilar, instalar e commitar localmente | Entregue em macOS arm64; commits atomicos sem assinatura nesta rodada; nenhum push |

## Antes e depois

| Caminho | Antes | Depois |
| --- | --- | --- |
| Devin auxiliar | Modelo da sessao atribuido a compactor/summarizer | Rotulo comprovado da resposta; papel auxiliar quando falta modelo concreto; contexto da sessao separado |
| Evidencia Devin | Dimensoes e campos tecnicos ausentes | response_dimensions, finish_reason, num_tokens, telemetry, summarized_from e num_tokens_preceding conservados em sourceUsageJSON/rawUsageJSON |
| Cache do leitor | Carimbos iguais reutilizavam representacao antiga | Marcador opcional devinReaderVersion=3 rele somente Devin; schema SQLite 2/snapshot 18 mantidos |
| Legado auxiliar | Modelo corrigido impedia alias/fingerprint; repro duplicava consumo | Reconciliacao somente com scope unico, contadores e gerador auxiliar comprovado; validacao reconhece essa prova |
| Modelo solicitado | sessionModel novo removia requestedModel anterior; pedido explicito B podia ficar so no JSON | Campo comprovado ou incerto conservado; B recuperado com prova de fallback A; sourceUsageJSON tem prioridade sobre raw enriquecido |
| Promocao temporal | Horario e contadores alterados driblavam a barreira por datas diferentes | Request com horario original comprovado valida o mesmo escopo; vetor divergente aborta antes de gravar, usando tolerancia temporal existente |
| Historico ambiguo | Anonimo com request mas sem correspondencia unica era conservado sem aviso | Mantem IDs e consumo sem aliases arbitrarios, com aviso de incerteza |
| Hora repetida | Pisos/slots civis colidiam ou mudavam instantes | Ancora absoluta distingue ocorrencias da hora e transicoes de meia hora |
| Meia-noite inexistente | Blocos 6/12h seguintes comecavam 07/13h e perdiam consumo denso | Proximos blocos civis 06/12h; grade e soma conservadas |
| Limite de modelos zero | Desenhava ao menos um modelo nao fixado | Zero nao fixados; fixados continuam fora do corte conforme contrato |
| Ferramentas zeradas | Lista excluia zerados mesmo com toggle desligado | Toggle controla a lista e os fixados conforme selecao |
| Troca para skills | Herdava periodo proprio oculto e cache antigo | Usa periodo global; chave inclui tipo; preferencias anteriores conservadas ao voltar |
| Periodo proprio corrente | Hoje proprio nao reancorava com global movel | Reancora na virada do periodo, sem deslocar janelas moveis entre refreshes |

TOTAL conserva o contrato de somar ferramentas selecionadas. Limite de series e modelos ocultados alteram a apresentacao; Outros informa os modelos fora das series. Skills medem chamadas e podem existir sem tokens naquele periodo; esconder zerados nao se aplica e o controle sem efeito foi retirado desses paineis.

## Prova local de dados reais

Snapshots consistentes via SQLite backup API, fontes pessoais mantidas locais. SQL do produtor foi confrontado com SQLite e codigo Swift compilado; nao foi usado resumo externo como prova dos dados.

- Fonte Devin congelada: 42.507 nodes positivos, 16.861 respostas unicas, 25.646 copias sem divergencia. Depois do patch, 16.861/16.861 identidades, datas, vetores, modelos e campos tecnicos iguais ao produtor.
- Rotulos corrigidos nesse corte: Compactor (Luna), 115 respostas/7.654.340 tokens; GPT-5.6 Luna Medium Thinking, quatro/1.250.481. Somam 8.904.821 tokens antes atribuidos ao modelo da sessao. Mais 11/2.414.831 usam somente Summarizer; esse papel nao comprova backend.
- A dimensao Input Tokens mais Cached Input Tokens bate com o IN; OUT coincide. num_tokens coincide com OUT em 16.861 respostas e nao e TOTAL. Cache de leitura/criacao segue a convencao comprovada do produtor.
- Pi: 1.707/1.707 identidades e 180.141.511 tokens, 55 arquivos/4.190 linhas, sem erro de JSON ou duplicata. Harness SQL/Swift confrontou 56 combinacoes de periodo/selecao, buckets, acumulados e modelos.
- Personalizado salvo, 05/10/2026 12:21:10.828828 ate 12:31:10.828828: Devin 127 chamadas/16.575.800 tokens. Dez somas por minuto: 1.608.353, 1.162.599, 1.914.039, 2.101.878, 1.416.949, 1.205.993, 1.558.024, 1.475.253, 2.075.636, 2.057.076. Fonte, arquivo e agregador coincidem.
- Clone corrigido preservou todas as identidades anteriores e os vetores/horarios. As outras 18 ferramentas mantiveram contagem/TOTAL no confronto do arquivo, sem nova certificacao individual dos produtores.
- Postcheck inicial build 210: 16.971/16.975 identidades atuais iguais; quatro/349.301 tokens materializados depois de savedAt sao atraso entre cortes, zero ausencia anterior ao corte. Preservados 369.088 registros legados, cinco BLOBs e todas as chaves anteriores. integrity_check=ok no primario, backup e fonte.
- Postcheck final reader 3/922967b: 16.861/16.861 congeladas e 17.014/17.015 atuais iguais em ID/data/vetor/model/request/session/origin/campos tecnicos. Uma resposta/113.771 tokens materializada depois do corte explica a diferenca; zero ausencia anterior comprovada nesse confronto. Janela pessoal 127/16.575.800 preservada; primario, backup e fonte integros. 175 incertos, 369.088 registros legados e cinco BLOBs intactos. Dezessete das outras ferramentas inalteradas; Codex cresceu 240 eventos/28.905.960 tokens, integralmente comprovados nos quatro JSONL reais: 142 IDs de resposta e 98 legados, todos ausentes de qualquer linha do baseline, incluindo aposentadas. Datas, vetores, modelos, sessoes e raw iguais; arquivos com carimbos estaveis antes/depois e hashes de prefixo registrados. O checker ajustou somente 20 representacoes de Double do timestamp, desvio maximo 0,238 microssegundo, com identidade original e ocorrencia conservadas. Nenhuma alteracao do produto para acomodar a validacao.
- savedAt conserva o instante de referencia now passado ao refresh; nao e o instante exato da leitura do produtor nem do COMMIT SQLite (UsageRefresh.swift:303). Carimbo da fonte e janela de captura tambem sao registrados; mudancas apos a coleta podem aparecer somente na recarga seguinte. Nao tratar cortes vivos diferentes como perda automaticamente.
- requested_model Devin vazio antes/depois; zero campos explicitos de solicitacao nos nove caminhos do produtor examinados. F1 e defeito sintetico reproduzido, sem Devin real afetado demonstrado; nao preencher solicitado usando apenas a sessao.

## Revisoes externas e plugin

1. Baseline congelado: Cursor Agent/Grok 4.7 256K Medium, Pi/opencode-go GLM5.3 high e OMP/opencode-go KimiK3 high concluiram pareceres FAIL independentes. Modelos reais confirmados; zero uso de ferramentas observado nos pareceres concluidos. Grok terminou 295,98 s, GLM 332,87 s, Kimi 292,08 s.
2. Controles/tempo corrigidos: Kimi concluiu FAIL, apontando uma borda de meia-noite. A data e o salto de dia alegados estavam errados; probe real confirmou outra borda de proximo bloco, corrigida com teste RED/GREEN. GLM e Grok atingiram 600 s sem parecer; nao sao aprovacao.
3. Devin/tempo: GLM 171,28 s e Kimi 154,47 s, ambos 0/stop, concordaram com atribuicao por resposta, evidencia e cache seletivo. Apontaram a borda de alias/modelo legado e perda de solicitado, reproduzidas e corrigidas. Persistencia ausente no pacote impedia aprovacao global.
4. Reconciliacao/persistencia: GLM 360,61 s e Kimi 434,93 s concluiram FAIL. Pedido explicito divergente e bloqueio por horario alterado foram reproduzidos e corrigidos com RED/GREEN. IDs canonicos distintos com mesmo request nao sao prova de duplicata: conservados. Anonimo sem correspondencia unica agora informa a incerteza. JSON invalido ja era rejeitado na entrada; modelo mutavel da sessao nao prova divergencia de resposta.
5. Codigo final 922967b, incluindo validador temporal e SQL real: Pi/GLM (149,29 s) e OMP/Kimi (217,28 s) concluiram PASS nos tres contratos (horario/vetor, historico ambiguo, pedido explicito). Ambos stopReason=stop; ferramentas e mudancas de modelo observadas zero. Pareceres estaticos, sem execucao ou dados pessoais. A justificativa externa de rejeicao de raw invalido simplifica o decode: a prova local e UsageEventValidation e os testes de arquivo, nao a leitura isolada da UDF.

CodeRabbit plugin/skill concluiu Sources (11 arquivos, uma issue menor nao verificada) e Tests (cinco, zero issues) em 68f328c..8f1350e. Issue de label vazio nao se aplica: JSONValue.string ja rejeita vazio/espacos. Outcome Sources completed_with_warnings, nao aprovacao limpa. Delta 8f1350e..01818eb: dois itens menores nao verificados, registrados nos limites abaixo. Delta 01818eb..922967b: quatro fontes e duas fixtures, ambas as revisoes completed/exit0, zero issues; limitado a esse delta.

Tentativas indisponiveis registradas: Claude via Pi retornou 401/bearer invalido; Claude Code direto ECONNREFUSED. Hermes falhou no startup por modulo hermes_cli.subcommands.sync ausente. Gemini Antigravity timeout; Gemini via Cursor quota com fallback automatico interrompido. OpenCode isolado nao produziu inventario util; Devin nao ofereceu isolamento suficiente de ferramentas/sessao para egress. Nenhum desses casos contou como parecer.

Pacotes de codigo/fixtures sanitizados validados com zero findings; bancos, logs pessoais, auth/config e credenciais nao enviados. Retencao dos provedores nao foi auditada. Cursor aceita --plan/sandbox mas reporta permissionMode default, limitacao registrada. Pi --help instalou extensoes antes do inventario; nas revisoes elas foram desativadas. OMP retry/fallback desligados por overlay temporario, sem mudar configuracao global.

## Testes e entrega

- Temporal: RED 28 issues; controles RED nove e cache quente RED tres; meia-noite RED oito; auxiliar legado RED sete; solicitado RED 45. Falhas de compilacao de fixtures e uma entrada SQLite invalida nao foram contadas como resultados aprovados; contrato de rejeitar JSON invalido mantido.
- Codigo final: 294 testes em 17 suites, 1,498 s, log /tmp/tg-167-all-slices-final-green.log. Novo solicitado B RED 27 issues/18 casos; barreiras RED seis issues/duas funcoes e GREEN. Ajuste de estilo recompilado e duas funcoes PASS em 0,037 s. Inclui identidade, metadados, arquivo real em fixtures, migracao repetida, conservacao temporal, controles, concorrencia de refresh e cache quente. SwiftLint strict nos arquivos alterados e diff check aprovados.
- Suite completa, Gitleaks e scanners pesados nao executados nesta rodada. Nenhum novo SIGKILL ou perfil prolongado anunciado como aprovado.
- Build macOS arm64/0.167.0/210, fonte 922967b, compilado em 31,00 s e instalado em /Applications/TokenGraph.app. Assinatura deep/strict aprovada; pacote e app SHA-256 7ca5a0ec06446567ca9d0e43e4a3b574ebe12db14824e9e71c6eb889f891c1d8 iguais. About/versao/X observados e Fechar acionado com reobservacao; preferencias semanticamente iguais ao baseline, ultimo periodo sete dias, limites oito/seis. Smoke foi abertura real da copia instalada, nao o smoke automatico do script. Sem novo aviso Charts no stderr observado.

## Limites e proxima atividade

175 registros Devin/21.840.364 tokens sem identidade/horario proprio recuperavel continuam preservados e nao reatestados. Campos descartados no passado sem fonte restante nao podem ser reconstruidos por inferencia. Outras ferramentas/agregados historicos nao receberam nova certificacao completa por minuto.

Backup e snapshot diario, nao espelho simultaneo: os primarios reader1/2/3 e o snapshot anterior no backup sao coerentes com a politica de 86.400 s. Recuperacao desse backup volta ao corte anterior ate reimportar fontes; bancos continuaram integros.

Memoria parcial: harness Debug completo teve pico 4,48 GB; manteve varias colecoes e 160,8 MB de metadata serializada. GUI Release preliminar foi amostrada com RSS 4,4 GB durante recarga, depois aproximadamente 1 GB. App final amostrado: top 0,0% CPU/MEM 2282M, ps RSS 324.880 KiB; metricas diferentes e uma amostra curta, sem prova de estabilidade prolongada nem ausencia de vazamento. Nao atribuir o pico apenas ao harness. Recarga inicial pessoal durou 39,8 s, com outras fontes que mudaram durante a sessao.

Nenhum defeito funcional confirmado nesta rodada ficou aberto. Proxima atividade: medir memoria/importacao Release em sessao controlada e obter provas novas para o historico incerto. P3 CodeRabbit anterior: UDF recebe TEXT nos caminhos atuais; coercao hipotetica de BLOB sem defeito de chamador reproduzido, sem guardas extras. Sugestoes adicionais de asserts nao provaram erro. Commits locais por slice: 3c6a1ba, f02087f, 27be871, 899bf21, 8f1350e, de78f9a, 01818eb, a18e1cd e 922967b; documentacao em commit separado. Sem push, branch, worktree ou PR.
