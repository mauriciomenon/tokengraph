# Validacao da migracao e persistencia 0.161

Data: 2026-10-05. Repositorio `/Users/menon/git/tokengrafos`, branch `dev`.
Solicitacao: revisar em tres passagens com modelos externos, skills e plugins,
corrigir os defeitos confirmados e verificar a migracao integral dos caches legados.
Autorizacao: implementar, migrar dados preservados e entregar o app; commits locais
por etapa, sem assinatura nesta rodada e sem push.

## Resultado por pedido

| Pedido | Antes | Depois | Estado |
| --- | --- | --- | --- |
| Tres passagens externas | Implementacao nova sem este ciclo de confrontacao | Nove revisoes reais, tres familias em cada passagem, mais duas consultas de fechamento | Entregue |
| Todas as copias legadas | Eleicao de uma copia podia ignorar outras revisoes/diretorios | Descoberta dos oito caminhos antigos/novos, importacao por origem/carimbo, formatos v4-v13 | Entregue |
| Preservacao integral | Campos ignorados pelo decoder nao ficavam no espelho | Cinco arquivos reais guardados como BLOB, byte a byte, incluindo todos os campos originais | Entregue |
| Historico e duplicacao | Legado sem ID podia duplicar uso moderno ou desaparecer na recarga | Multiplicidade preservada, IDs declarados distintos respeitados, correspondencia por produtor e cobertura comprovada | Entregue |
| Historico incerto | Data/modelo diferentes podiam sugerir consumo adicional sem prova | Representacao original conservada fora da soma, com aviso persistente | Entregue; identidade historica tem limite abaixo |
| Fonte invalida | Erro semantico podia interromper abertura de historico valido | Aviso e bytes preservados, sem falso carimbo de importacao; erro de disco/lock continua visivel | Entregue |
| Recuperacao interrompida | Remocao de WAL podia deixar primario antigo aparentemente valido | Intencao duravel, hashes de MAIN/WAL, estagio validado, retomada e locks de publicacao | Entregue |
| Preferencias | Copia direta podia publicar arquivo parcial; previous invalido bloqueava copia antiga valida | Copia temporaria sincronizada, publicacao atomica, protecao/recuperacao de parciais e evidencia por conteudo | Entregue |
| Abertura e avisos | Falha de leitura podia permitir scan/save sobre historico nao carregado | Abertura estrita, retry, persistencia dos avisos apos recarga | Entregue |
| Saldo Hermes | Conciliacao global podia misturar sessoes | Residual conciliado por sessao | Entregue em commit separado |
| Build instalado | 0.160.0/b200 | 0.161.0/b201 em `/Applications/TokenGraph.app`, arm64, assinatura verificada e hash identico | Entregue |
| Conferencia de interface | Necessidade de confirmar build e fechamento | AX mostrou graficos, preferencias preservadas e About 0.161 com botao Fechar | Parcial: captura e clique final bloqueados pelo Mac travado |

## Banco pessoal efetivamente migrado

Primario: `~/Library/Application Support/TokenGraph/usage.sqlite3`.
Backup: `~/.tokengraph/usage-backup.sqlite3`. Ambos agora em schema **2**;
snapshot permanece v13. O funcionamento normal grava SQLite, nao caches binarios.
Os plists/JSON antigos continuam intactos; sua manutencao nao e mais necessaria
para conservar os dados ja incorporados ao banco.

Antes: 309.517 registros visiveis, TOTAL 117.509.869.924.
Depois: 309.523 registros visiveis, TOTAL 117.510.115.870.
Diferenca comprovada: **seis registros, 245.946 tokens**.

Depois da abertura, os leitores nativos incorporaram outros 3.025 registros
novos: Bito 2, Codex 858, Devin 2.121, MiniMax 4 e Zcode 40. Todos possuem origem
de fonte, nenhum tem legacy_import, e nenhum total anterior mudou. O estado
apos essa recarga e 312.548 registros/TOTAL 117.857.582.344. A quinta origem
preservada foi importada em seguida, mantendo exatamente esse estado; primario
e backup foram atualizados e verificados novamente. Prova duravel agregada em
`EVIDENCIAS_MIGRACAO_0.161.json`.

Logo apos as quatro origens padrao, o banco continha 640.414 linhas fisicas: 309.523 visiveis, 329.369 representacoes
com cobertura comprovada e 1.522 representacoes cuja soma adicional nao foi
confirmada. As ultimas produzem um aviso persistente. A recarga nativa acrescentou 3.025
linhas visiveis, sem alterar os estados coberto/incerto. Nem cobertura nem incerteza
apagam os registros; a exclusao da soma impede inflar consumo com representacoes
antigas da mesma sessao/chamada.

As quatro fontes padrao (plist v12 e JSON v7 em suporte e diretorio portatil),
mais o snapshot completo de 305.327 eventos preservado na rodada anterior,
foram preservadas em `usage_legacy_snapshots.content`: 155.053.995 bytes originais.
A quinta origem foi incorporada explicitamente apos prova em clone; nenhum
diretorio temporario e varrido automaticamente. Seus eventos ja estavam
representados, portanto ela nao acrescentou consumo aos totais.
Comparacao SHA-256 verificou cada BLOB contra o arquivo atual e contra a copia
anterior ao procedimento. Primario e backup passaram `integrity_check=ok`, possuem
cinco origens importadas e os mesmos estados/totais. Preferencias mantiveram
exatamente o hash anterior, inclusive apos abertura do app.

`usage_events` continua guardando modelo bruto, data, IN/OUT/CACHE/TOTAL,
provider/qualifiedModel/fallback, IDs e metadata JSON. Reasoning, modelo solicitado
e efetivo, custos, duracao e identidades permanecem opcionais conforme a fonte.
Os BLOBs integrais permitem recuperar campos desconhecidos do formato legado
sem depender do decoder atual. O espelho nao e copia de todos os transcripts das
ferramentas, nem reconstrucao de dados descartados antes de qualquer fonte preservada.

## Revisoes e reproducao

Skills utilizadas: external-model-audit-coordinator, adversarial-review,
ponytail, coderabbit-review e macos-spm-app-packaging. Lead e adversario independentes
confrontaram as propostas com fixtures nativas e historia dos escritores.
Modelos externos foram chamados por CLI real, separados das skills/plugins:

| Passagem | Familia Claude | Familia Gemini | Familia Grok |
| --- | --- | --- | --- |
| 1 | google-antigravity/claude-opus-5-5-low | google-antigravity/gemini-3.1-pro | cursor/cursor-grok-4.6 |
| 2 | google-antigravity/claude-opus-5-5-low | google-antigravity/gemini-3.1-pro | cursor/cursor-grok-4.6 |
| 3 | google-antigravity/claude-opus-5-5-low | google-antigravity/gemini-3.1-pro | cursor/cursor-grok-4.6 |

As nove respostas terminaram com exit 0, modelo efetivo igual ao solicitado e
stopReason=stop. Chamadas sem ferramentas, skills, extensoes, sessao persistente
ou fallback automatico. Apenas codigo sanitizado e fixtures sinteticas foram
enviados; bancos, caches, preferencias e transcripts pessoais ficaram locais.
Flags, hashes e respostas finais sem raciocinio interno estao em
`EVIDENCIAS_MODELOS_0.161.json`.

Depois houve duas respostas suplementares reais (Gemini/Grok). A tentativa
suplementar Claude recebeu quota 429, nao conta como sucesso; nao houve troca
silenciosa de modelo. Tentativas anteriores com erro, interrupcao ou fallback
ficam discriminadas fora da serie estrita. Revisoes sao estaticas, em pins de
cada pacote: nao afirmar que os nove modelos executaram testes ou viram todos
os ajustes posteriores.

CodeRabbit CLI executou as passagens e retornou propostas verificadas por
reproducao. A ultima revisao terminou com warnings e a arvore mudou durante a
chamada: nao foi contada como aprovacao integral do codigo final. Seus IDs distintos
foram reproduzidos/corrigidos; reconstruir um historico corrompido sem backup foi
recusado porque esconderia perda de fontes removidas. O fechamento independente
posterior validou os patches, sem aceitar severidade de modelo como prova.

Defeitos reproduzidos e corrigidos: duplicacao de legado v12 anonimizado;
recarga que eliminava legado de outro produtor; abertura interrompida por dados
invalidos; diferenca entre lote e sequencia; quarentena injusta entre produtores
ou IDs distintos; parcial de preferencias com previous invalido; repeticao de
copias forenses iguais; recuperacao com WAL antigo/alterado ou interrompida entre
auxiliares e publicacao; saldo Hermes entre sessoes. OpenCodex de primario gravado
manualmente sem normalizacao recebeu tratamento conservador: preserva ambas as
representacoes, nao duplica TOTAL e informa a incerteza. O caminho de producao ja
normalizava corretamente.

## Validacao local e desempenho

- `swift test`: **687 testes em 52 suites, exit 0**, 2,859 s de execucao dos testes.
  Log `/tmp/tg-suite-delivery-final-0161-20261005.log`.
- Writer isolado: **15 ensaios SIGKILL**, incluindo cinco interrupcoes antes do
  COMMIT; geracoes inteiras e integridade SQLite valida em todos.
  Log `/tmp/tg-archive-crash-final-0161-20261005.log`.
- Reproducoes independentes encerraram os casos remanescentes, incluindo IDs,
  produtores, cache invalido, raw BLOB, preferencia parcial/bad previous, conflitos
  com mesmo ID, shapes futuras protegidas e locks concorrentes.
- Clone real final: migracao 81,98 s, releitura sem reimportacao 0,40 s, leitura
  historica 1,35 s, pico RSS 1.176 GiB. A amostra de debug anterior tinha 1,389 GiB;
  reducao observada de 15,36%, sem prometer perfil comparativo controlado.
- Gravacao nativa real no clone: 72.660 ativos, 4,00 s, RSS 139.067.392 bytes;
  historico/totais e 1.522 incertos invariantes. Stress separado com 309.523 IDs
  artificiais: 15,15 s, RSS 575.209.472 bytes; nao e replica do estado pessoal.
- Migracao pessoal real: 85,41 s, reimportacao evitada em 0,40 s; pico RSS
  1.426.604.032 bytes no harness de debug. Esse custo ocorre na primeira migracao.
  Quinta origem: 25,19 s, zero mudanca de consumo, backup atualizado.
- GUI instalada amostrada em repouso: 410.592 KiB RSS e 0,0% CPU.
  Amostra pontual, nao prova de ausencia de vazamentos/regressoes.
- Semgrep: 58 regras Swift, 131 arquivos, zero findings; 20 erros de parsing/outros
  limites. Trechos nao analisados nao foram considerados limpos.
- Gitleaks: diff de codigo sem segredos detectados, exit 0.
- SwiftLint global: **574 alertas, 41 erros, exit 2**. Inclui novos avisos;
  resultado global continua falhando, pendencia explicitamente registrada.
- Python, C++, QML, PowerShell e respectivos testes/scanners nao executados neste
  slice Swift. Windows/Linux/Intel nao validados; interface usa SwiftUI/macOS.
- `git diff --check` passou. Nao houve branch, worktree, PR, merge, push ou
  reescrita. Artefatos locais `.mimosa` permaneceram fora dos commits.

## Pacote e recuperacao

Fonte do pacote: commit `0361b96`, depois dos commits de codigo `5c75623` e
`c8fb494`; Hermes em `e2bc192`. Versao 0.161.0, build 201, macOS arm64.
`MAKE_ARCHIVES=0 SMOKE_TEST=0 SIGNING_MODE=adhoc bash scripts/package_app.sh`
terminou com exit 0. Smoke automatico do script foi desativado; harnesses e abertura
real foram executados separadamente. `codesign --verify --deep --strict` passou
no pacote e no aplicativo instalado.

SHA-256 dos dois executaveis:
`b1a0fd956eb0ef8737aa630387f46b20a55f3bad1661eb1b773712d773a21f68`.
O Info.plist instalado confirma versao, build e GitCommit de origem.

Backups locais antes da mudanca:

- `/tmp/tokengraph-dados-antes-revisao-3-passagens-20261005.tar` (625.571.840 bytes).
- `/tmp/TokenGraph-Applications-0.160-b200-antes-0.161-20261005.zip`.
- `/tmp/TokenGraph-Applications-0.160-b200-preservado-20261005.app`.
- `/tmp/tokengraph-version-antes-0.161-20261005-1225.env`.

Provas agregadas: `/tmp/tg-personal-proof-final-0161-20261005.json`,
`/tmp/tg-real-clone-delivery-0161-20261005/delivery-summary.json` e seus logs.
Relatorios independentes: `/tmp/tg-adversary-round3-finaldelta-verdict-20261005.md`
e `/tmp/tg-adversary-round3-supplemental-verdict-20261005.md`.
Nenhum fixture sintetico foi inserido no banco pessoal.

## Limites e proxima atividade

Nao restam defeitos confirmados abertos neste escopo. Isso nao certifica ausencia
de qualquer bug. As 1.522 representacoes incertas continuam preservadas: nao ha
identidade/fonte original suficiente para declarar consumo adicional. Nove sessoes
Codex antigas possuem vetores nao equivalentes; inventar delta de tokens seria
incorreto. Aliases Zcode antigos com data distinta tambem ficam sinalizados.

Quit termina o processo; nao existe daemon separado. Fechar somente a janela
mantem a importacao no Store enquanto o processo existir. SQL e retomada protegem
interrupcoes, mas SIGKILL isolado nao comprova durabilidade contra falta de energia
ou todo hardware. Backup rotineiro tem intervalo de 24 h; apos esta migracao foi
atualizado imediatamente.

Proxima atividade: concluir captura e clique Fechar quando o Mac for desbloqueado;
depois tratar o lint e o perfil controlado da GUI em slice proprio. Nao mudar
contadores incertos sem evidencia nova.
