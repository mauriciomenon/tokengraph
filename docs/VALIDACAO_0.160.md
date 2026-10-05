# Validacao da importacao e persistencia 0.160

Data: 2026-10-05. Repositorio `/Users/menon/git/tokengrafos`, branch `dev`.
Solicitacao: corrigir todos os problemas da auditoria de importacao e persistencia,
incluindo historico SQLite, campos futuros, fechamento, consistencia e desempenho.
A auditoria anterior esta em `AUDITORIA_IMPORTACAO_2026-10-05.md`; suas descricoes
de comportamento antigo nao representam o codigo entregue nesta rodada.

## Resultado por pedido

| Pedido | Antes | Depois | Estado |
| --- | --- | --- | --- |
| Espelho SQLite proprio | Duas copias plist substituiveis | Banco proprio versionado, WAL/FULL, transacao por lote, indices e backup SQLite | Entregue |
| Fonte removida | Seu consumo desaparecia do cache | Historico separado do indice atual; eventos antigos permanecem e substituicoes comprovadas nao somam duas vezes | Entregue |
| Campos uteis | Reasoning, contexto e custos descartados | Metadados opcionais, uso bruto limitado e mescla que conserva campos anteriores | Entregue, conforme dados fornecidos pelas fontes |
| Preferencias | Leitura falha podia produzir e salvar defaults; debounce perdia mudanca recente | Leitura estrita, backup efetivo, recuperacao registrada, gravacao imediata e conflito entre instancias detectado | Entregue |
| Overflow e contadores invalidos | Trap ou truncamento | Validacao e somas verificadas; lote invalido recusado sem substituir historico | Entregue |
| Pedidos durante abertura | Fila podia ficar pendente ou transformar remoto em force global | Fila drenada e intencoes separadas | Entregue |
| Cancelamento e janela fechada | Trabalho destacado sobrevivia ao cancelamento da view sem politica explicita | Importacao pertence ao Store; fechar janela preserva trabalho; cancelamento explicito interrompe leituras e persistencia | Entregue |
| Quit | Termina o processo | Continua terminando; nao existe daemon externo de importacao | Verificado |
| Consistencia SQLite das fontes | Consultas do callback abriam conexoes diferentes | Mesma conexao e transacao de leitura; fallback apenas para erro recuperavel de acesso | Entregue |
| Banco WAL sem auxiliares | Fallback de escrita podia modificar fonte | Copia temporaria apenas de arquivo estavel sem WAL/journal, normalizada e validada; fonte permanece readonly | Entregue |
| Custom roots e skills | Erros podiam virar sucesso parcial ou mapa vazio carimbado | Erros explicitos, dados anteriores preservados, retry sem falso sucesso | Entregue |
| Stamps e timer | Tamanho/mtime limitados e intervalo congelado | Inode/ctime/WAL e stamps individuais; intervalo recalculado | Entregue |
| Cobertura parcial | Agregados podiam desaparecer com poucos detalhes | Reconciliacao com historico e residual apenas quando componentes/escopo permitem prova | Entregue |
| Desempenho | Dupla decodificacao do cache; remoto podia reler todas as ferramentas | Leitura historica unica, reutilizacao, hash binario e metadados compactos; indice parcial de legado | Entregue com limites abaixo |

## Contrato do banco

Primario: `~/Library/Application Support/TokenGraph/usage.sqlite3`.
Backup: `~/.tokengraph/usage-backup.sqlite3`, criado com API de backup consistente
e substituicao atomica; atualizado quando ausente ou com idade de pelo menos 24 h.
O backup pode estar atrasado ate um dia; o banco primario e a fonte atual.
Schema SQLite v1 e snapshot v13. Os plists anteriores permanecem preservados.

`usage_events` guarda data exata, ferramenta, modelo bruto, IN/OUT/CACHE/TOTAL,
provider, qualifiedModel, fallback, identidade e JSON de metadados. `import_state`
guarda descritor do passe, stamps, statuses e ranges, sem duplicar o vetor de eventos.
Indices cobrem ferramenta/data, modelo/data, geracao, ID de fonte e legado anonimo.
Um lote falho ou cancelado nao altera eventos nem descritor. Snapshot atrasado
pode acrescentar historico desconhecido, mas nao substitui o indice mais recente.
Falha no backup posterior ao COMMIT e informada sem tratar o primario como perdido.

IDs sao usados somente no escopo demonstrado pelo produtor. Sem ID suficiente,
a chave combina ferramenta, modelo normalizado, timestamp exato, contadores e
ordinal das ocorrencias identicas. Duas chamadas legitimamente iguais continuam
duas. Reimportacao equivalente nao cria copias. Agregados substituidos permanecem
arquivados, excluidos da soma por prova de cobertura.

Metadados incluem reasoningTokens, cacheReadTokens/cacheWriteTokens,
requestedModel/effectiveModel/modelOrigin, session/thread/turn/request,
sourcePath/timePrecision, durationMilliseconds, custo/unidade e rawUsageJSON.
Uso bruto e limitado a 64 KiB e filtrado para excluir textos e credenciais conhecidas.
Novas leituras mesclam campos parciais sem apagar informacao anterior.
Modelo selecionado nao prova modelo servido. Agy e MiMo mantem essa distincao.
Custos ou horarios ausentes nao sao inventados. Nem todos os SQL readers copiam
colunas desconhecidas: novos aliases exigem evidencia e cobertura no leitor.

OpenCodex foi confrontado com seu writer local: IN/OUT ja incluem cache/reasoning.
A migracao corrige o breakdown legado conhecido sem alterar o TOTAL autoritativo.
Reasoning permanece separado e nao aumenta novamente OUT inclusivo.

## Dados pessoais e migracao

Durante a validacao, a instancia antiga 0.159 substituiu seu cache de 305.327
eventos por 70.821, reduzindo Codex de 237.507 para 2.347. O snapshot anterior ja
estava preservado no banco isolado do benchmark. A instancia antiga foi encerrada
e os dados e bundles receberam backup antes da instalacao/migracao.

Foi recuperado o snapshot preservado e migrado junto com o cache mais recente,
em ordem cronologica. O resultado inicial foi 306.530 eventos historicos visiveis,
TOTAL 117.145.910.306 e `integrity_check=ok`. O indice ativo permaneceu separado
com 70.821 eventos. Isso usa dados reais preservados, sem inserir fixtures pessoais.
Os plists originais nao foram substituidos por esse procedimento.

Backups locais de recuperacao:

- `/tmp/tokengraph-dados-antes-migracao-20261005.tar`.
- `/tmp/tokengraph-cache-preservado-305327-20261005.plist`.
- `/tmp/TokenGraph-Applications-0.159-b199-antes-0.160-20261005.zip`.
- `/tmp/TokenGraph-0.159-before-install-20261005.app`.

Dados ja descartados antes do snapshot preservado, sem fonte restante, nao podem
ser reconstruidos. O banco conserva os registros importados; nao e copia integral
dos transcripts nem prova de recuperacao de qualquer passado ausente.

## Validacao local

- `swift test`: 626 testes em 49 suites, exit 0, 2,595 s de execucao dos testes.
  Log `/tmp/tokengraph-repair-suite-delivery-20261005.log`.
  Baseline anterior: 556; foram acrescentados casos de perda de preferencias,
  cancelamento, fila, snapshots, overflow, metadata, reconciliacao e persistencia.
- Writer isolado com 20.000 eventos: 15 ensaios SIGKILL, todos com geracao inteira
  e integridade `ok`, incluindo cinco interrupcoes controladas antes do COMMIT.
  Log `/tmp/tokengraph-archive-crash-final-20261005.log`.
  Nao houve SIGKILL do aplicativo pessoal nem teste de falta de energia/hardware.
- CodeRabbit CLI: passagens reais nos arquivos alterados. Os apontamentos de
  perda/reconciliacao, indice legado e validacao de copia foram conferidos e
  corrigidos. Resultado da ferramenta foi `completed_with_warnings`, com findings
  nao verificados automaticamente; nao representa certificacao de ausencia de bugs.
- Semgrep Swift: passagem final registrada na conferencia abaixo; a passagem
  anterior teve 58 regras, 126 arquivos, zero findings, parsing aproximado de 96,5%.
- Gitleaks no diff preparado da etapa principal: exit 0, nenhum segredo detectado.
  Nao foi auditoria de todo o historico Git.
- SwiftLint global continua falhando; 476 alertas na passagem final, incluindo
  alertas novos de estilo/estrutura. Nao declarar tudo como preexistente nem lint limpo.
- ShellCheck em scripts de pacote: dois SC2010 preexistentes (ls/grep), sem edicao
  dos scripts nesta rodada. Nao declarado como aprovado.
- Ferramentas Python/C++/QML e validacoes Windows nao se aplicam ao codigo Swift
  alterado; nao foram executadas como substituto das verificacoes pertinentes.

As falhas de identidade Hermes, Devin e Bito apareceram no ensaio real, depois
dos testes sinteticos. Hermes usa tambem a rota de cobranca na identidade;
Devin usa mensagem/sessao em vez de request compartilhado; Bito sem chave unica
usa o evento anonimo e conserva request nos metadados. Novas fixtures reproduzem
esses casos e verificam reimportacao. Os lotes recusados preservaram o primario.

OpenCodex possui seis registros xAI com reasoning maior que OUT. O writer local
conserva os detalhes do provedor separadamente e TOTAL=IN+OUT. O leitor preserva
os contadores e registra essa divergencia, sem somar detalhes novamente nem
recusar toda a ferramenta. Numeros invalidos e IDs divergentes continuam erros.
Fixture dedicada reproduz os contadores observados.

## Desempenho e limites

Harness ligado ao Core Debug, mesma amostra de 305.327 eventos:

| Medida | Resultado |
| --- | --- |
| Primeira gravacao SQLite | 4,176 s |
| Leitura historica | 0,346 s |
| Gravacao forcada do mesmo lote | 4,400 s |
| Preferencias, media de 100 gravacoes | 0,502 ms |
| RSS maximo do harness com metadata compacta | 282.394.624 bytes, 269,3 MiB |

Antes da compactacao, o mesmo harness/amostra chegou a 513.327.104 bytes.
A representacao compacta reduziu esse RSS em cerca de 45%; nao atribuir essa
reducao automaticamente ao aplicativo completo. Tempos de save ocorreram com
outras tarefas concorrentes e nao demonstram aceleracao de escrita.
Transacoes, indices, historico e metadados aumentam custo/disco frente ao plist;
o caminho leve evita gravar novamente quando as fontes nao mudaram.
Consulta de legado agora usa indice parcial, incluindo bancos v1 ja existentes;
teste `EXPLAIN QUERY PLAN` confirma o uso do indice.

Uma instancia intermediaria da GUI com historico completo chegou a 916.896 KiB
de RSS em amostra de repouso, CPU 0%. Nao ha perfil controlado equivalente que
permita declarar ausencia de regressao da GUI completa. Perfil de memoria e
alertas globais de estilo permanecem registrados no backlog.

## Entrega e Git

Pacote 0.160.0/b200, macOS arm64, assinatura ad hoc verificada, instalado em
`/Applications/TokenGraph.app`; copias anteriores preservadas em `/tmp`.
Build com `MAKE_ARCHIVES=0 SMOKE_TEST=0 SIGNING_MODE=adhoc bash scripts/package_app.sh`.
Nao houve notarizacao ou publicacao. Validacao visual e dados finais registrados
na secao de conferencia abaixo.

Commits locais atomicos, identidade humana configurada preservada:

- `7eaa0a8`: entrega anterior de fontes e modelos.
- `cd11e30`: historico SQLite e endurecimento da importacao.
- `ed9ce66`: indice da reconciliacao legada.
- `0229533`: rotas Hermes e leitura segura sem WAL.
- `15d2774`: identidade Devin e quick_check da copia.
- `78cbd53`: chamadas Bito com request compartilhado.
- `23a7b98`: detalhes divergentes reportados pelo OpenCodex.
- `7f9b3b7`: teste de permissao explicitamente desabilitado sob root.

Sem assinatura por comando, autorizado pelo usuario nesta rodada.
`commit.gpgsign=true` permanece configurado. Sem push, PR, nova branch, worktree,
merge ou reescrita. Arquivos `.mimosa` permanecem fora dos commits.

## Conferencia final do aplicativo instalado

- Fonte do executavel: commit `23a7b98`, versao 0.160.0/b200, Mach-O arm64.
  O commit posterior `7f9b3b7` altera apenas teste; documentacao nao altera binario.
- SHA-256 do executavel local e instalado, iguais:
  `5ede687473fee539d1bf40403fda437813da9cd348a1394d832a925c0cb54293`.
  `codesign --verify --deep --strict --verbose=2` passou.
- CUA exibiu Sobre com `Versao 0.160.0` e botao Fechar; clicar no X voltou aos
  graficos. Preset Ultimas 24 h, tema GitHub Dark e paineis pessoais permaneceram.
  `gemini 3.8 flash` apareceu sem esforco high, com TOTAL 3.001.799 e 56 eventos.
  Capturas nativas constam da conversa da entrega.
- Fechar janela durante bootstrap manteve PID 73900. A importacao concluiu com
  snapshot v13 e `failedTools=[]`; reabertura conservou os dados. Quit normal
  retornou zero processos (pgrep exit 1), sem daemon. Nao foi crash do app pessoal.
- Conferencia apos Quit, por CLI readonly: 307.209 eventos historicos visiveis,
  TOTAL 117.234.744.926, 304.568 com metadados, integridade `ok`. Fontes continuaram
  em uso durante o ensaio; as diferencas entre snapshots sao registradas por momento.
- Campos preenchidos nesse snapshot: ID de fonte 44.294, reasoning 17.963,
  requestedModel 42.498, effectiveModel 64.228, sessao 63.697, custo 11.249,
  duracao 10.660 e rawUsageJSON 68.926. Nenhum ID duplicado por ferramenta na
  conferencia anterior de 307.199 eventos. Ausencia de campo nao vira zero inventado.
- Primario com 246.349.824 bytes na amostra de 11:00. Backup de 10:55 com
  246.009.856 bytes e 307.165 eventos; `integrity_check=ok` em ambos.
  Diferenca esperada pelo intervalo de backup documentado.
- GUI final amostrada em 986.720 KiB logo apos recarga/fechar janela e
  438.224 KiB em repouso posterior, CPU 0%. Sao amostras, nao pico garantido ou
  prova de ausencia de vazamentos. Historico exige carregar o vetor na GUI atual.
- Semgrep final: exit 0, 58 regras, 126 arquivos, zero findings, parsing ~96,5%.
  Log `/tmp/tokengraph-semgrep-delivery-20261005.log`.
- Gitleaks final no intervalo `7eaa0a8..HEAD`: exit 0, nenhum segredo detectado;
  log `/tmp/tokengraph-gitleaks-delivery-20261005.log`. Fora desse intervalo,
  nenhum resultado novo de auditoria de segredos e alegado.
- Ultima revisao CodeRabbit: sete arquivos, um apontamento trivial no skip sob
  root, corrigido por trait de Swift Testing e suite completa. Envelope final
  `completed_with_warnings`; log `/tmp/tokengraph-coderabbit-delivery-20261005.ndjson`.

Nao ha evidencia para afirmar confianca absoluta, recuperacao de dados nunca
importados ou resistencia universal a falha de hardware. As pendencias de perfil
controlado e estilo estao em `RECOVERY_BACKLOG.md`; nenhuma foi ocultada como teste
aprovado. Proxima atividade tecnica fora deste slice: perfil comparativo de memoria
da GUI e limpeza focada do lint, preservando os contratos entregues.
