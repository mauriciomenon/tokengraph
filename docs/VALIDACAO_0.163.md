# Horarios e identidades de consumo 0.163

Solicitacao: corrigir os reports de tempo Devin, procurar o mesmo problema em outras ferramentas, verificar a migracao para SQLite, validar perda/corrupcao e concluir com commits locais. Entrega: TokenGraph 0.163.0/build 206 macOS arm64 instalado em `/Applications/TokenGraph.app`, codigo `e8969b4`. Somente commits locais, sem push, branch nova, PR, merge ou worktree.

## Comparativo por pedido

| Pedido | Antes | Depois | Estado |
| --- | --- | --- | --- |
| Horario Devin | `message_nodes.created_at` agrupa copias pela gravacao | `chat_message.metadata.created_at` preserva o horario da resposta; fallback de gravacao fica identificado | Entregue |
| Contagem Devin | Identidade session/node; copias da mesma mensagem somadas | Identidade session/message, escopo request e prova de vetor; historico conciliado | Entregue |
| MiniMax | Mensagens e snapshots da mesma chamada somados | Mensagem identificada conta uma vez; snapshot exclusivo continua contando | Entregue |
| Metadados MiniMax | IDs/turnos do wrapper sem reconciliacao propria | Sessao, mensagem, request, turno, modelo, provider e origem preservados | Entregue |
| Prova historica | Anonimo podia parecer unico depois de uma mensagem desaparecer | IDs historicas bloqueiam ambiguidade; historico nao fabrica prova de arquivo ausente | Entregue |
| Grafico/hover | Intervalos diferentes no desenho e no cartao | Um intervalo resolvido compartilhado; navegacao por minuto testada | Entregue |
| Rotulo do periodo | Segundos e fracao salvos ficavam escondidos | Sidebar, painel e exportacao mostram limites reais quando ha precisao subminuto | Entregue |
| Uso bruto SQLite | Regravar JSON igual removia campos null | Raw identico preservado, inclusive via helper de reconciliacao | Entregue |
| Persistencia | Comentarios ainda descreviam duas copias binarias | Fluxo real confirmado SQLite, backup SQLite e originais legados em BLOB | Entregue |
| Recuperacao historica sem fonte | Dados antigos incompletos | 175 registros Devin preservados com aviso, sem inventar identidade ou horario | Parcial por ausencia de prova |

## Causa comprovada

O produtor Devin guarda copias de uma mensagem em varios nodes de sessao. O carimbo do node e de materializacao; o horario da resposta e outro campo. No diagnostico somente leitura, 39.747 das 40.924 linhas identificadas do espelho tinham desvio superior a um minuto. O maior desvio era 1.372.085 segundos. O produtor tinha 40.988 nodes com consumo, 593 carimbos de gravacao e 16.120 horarios de resposta.

O leitor agora usa o horario proprio e a identidade da mensagem. Divergencia de consumo/modelo para a mesma identidade interrompe a importacao. Datas invalidas presentes nao viram defaults silenciosos. Datas herdadas de container ou de armazenamento recebem precisao distinta; agregado sem horario proprio nao permite inventar distribuicao por minuto.

MiniMax revelou outra forma do problema: `messages.jsonl` e `snapshots/g*.jsonl` repetiam 26 mensagens. O novo leitor reconhece os IDs dentro da sessao, mantem mensagens exclusivas de snapshots, conserva origens customizadas/formato generico e exige path/fingerprint comprovados para aposentar representacoes anonimas. Duas mensagens diferentes com vetor igual continuam distintas. A identidade historica de uma mensagem desaparecida continua bloqueando uma associacao ambigua.

As conclusoes temporais da 0.162 ficam superadas por este diagnostico. A conferencia anterior de IDs de node e vetores nao comprovava unicidade da mensagem nem o horario proprio da resposta.

## SQLite pessoal e caches antigos

- Primario: `~/Library/Application Support/TokenGraph/usage.sqlite3`; backup: `~/.tokengraph/usage-backup.sqlite3`.
- SQLite schema 2, snapshot 17. `integrity_check=ok` nos dois bancos, indice e todas as linhas iguais apos backup pela API nativa.
- Cinco caches antigos completos preservados em `usage_legacy_snapshots`; hashes iguais ao baseline. Nenhuma chave fisica anterior ausente.
- Preferencias iguais ao baseline, incluindo periodo personalizado. Bancos dos produtores usados somente em leitura.
- Caminho ativo: app -> UsageStore -> UsageRefreshIO -> UsageCache.save sem destinos explicitos -> UsageArchive.save. O ramo retorna antes do encoder plist. Destinos binarios explicitos permanecem para compatibilidade/testes; nenhuma chamada assim foi encontrada em Sources.
- `import_state` guarda o descriptor dentro do SQLite, sem a lista de eventos. Chamadas ficam nas linhas relacionais de `usage_events`; campos opcionais adicionais ficam em `metadata_json`.
- Reasoning/cache, requested/effective model, origem do modelo, sessao/request/turno, custo, duracao e uso bruto continuam preservados quando fornecidos. Modelo efetivo e o declarado pelo produtor, sem atestar internamente o servidor.

## Migracoes e preservacao

Em clone protegido do baseline, Devin passou de 47.746 representacoes/TOTAL 5.650.477.260 para 16.448 registros visiveis/TOTAL 1.959.222.485: 16.273 respostas comprovadas mais 175 registros sem identidade recuperavel. A fonte continuou recebendo dados durante o trabalho; estes numeros sao da conferencia registrada, nao um limite fixo.

As 16.273 respostas foram comparadas diretamente com a fonte, por identidade, horario e vetor IN/OUT/cache. Maior erro numerico de representacao Date: 0,0000002384185791 s. Zero chaves antigas removidas; 603.638 linhas fisicas de outras ferramentas com datas, vetores e metadados semanticamente preservados na migracao isolada.

MiniMax passou de 145/TOTAL 10.830.359 para 119/TOTAL 8.331.781. Todas as 119 chamadas conferiram com a fonte. As 26 copias de snapshot continuam fisicamente arquivadas; nenhum registro anterior sumiu. No clone MiniMax, 667.969 linhas de outras ferramentas conservaram seus campos e metadados semanticamente; a ordem de chaves JSON nao e um valor de consumo.

Uma gravacao completa tambem reaplicou 1.086 aliases Zcode ja declarados antes do patch. Os 67 grupos possuem multiconjuntos de vetores equivalentes e destinos preexistentes; as linhas fisicas permanecem. Isto altera aposentadoria/ordem ativa dos aliases previamente declarados, e nao significa que todas as contagens globais de outras ferramentas ficaram iguais. Vetores e horarios equivalentes nesta amostra nao substituem uma identidade comum ausente. As evidencias agregadas incluem essa conferencia separada.

## Conferencia de periodo

Limites pessoais completos: UTC `2026-10-05T15:21:10.828828` ate `15:31:10.828828`, local 12:21:10.828828 ate 12:31:10.828828. Truncar para segundos zero em uma consulta de verificacao cria outro intervalo. Os rotulos finais agora deixam essa precisao visivel.

| Ferramenta | Eventos | TOTAL no intervalo salvo |
| --- | ---: | ---: |
| Devin | 127 | 16.575.800 |
| Codex | 86 | 12.750.212 |
| Zcode | 15 | 2.008.527 |
| MiniMax | 11 | 714.088 |
| Cursor | 1 | 77.475 |
| Claude Code | 1 | 54.951 |

Os paineis de ferramentas/modelos e as listas da sidebar mostraram os mesmos valores na captura CUA do build 206. O painel com Cortar inicio vazio usa o primeiro evento `12:21:11.725000`, conserva a soma e agora mostra esse limite ajustado explicitamente. About abriu e Fechar retornou aos graficos. Nenhum screenshot pessoal foi adicionado ao Git.

Comparacao independente do Devin por minutos completos, contra o produtor:

| Minuto local | Respostas | TOTAL |
| --- | ---: | ---: |
| 12:21 | 15 | 1.710.151 |
| 12:22 | 10 | 1.224.485 |
| 12:23 | 16 | 1.980.227 |
| 12:30 | 15 | 2.138.965 |

Os dez minutos de 12:21 a 12:30 passaram na comparacao por identidade/vetor. Nao ha redistribuicao artificial uniforme do consumo.

## Validacao executada

- `swift test --build-system native`: 748 testes/60 suites PASS. Casos novos incluem horarios e copias Devin, historico ambiguo, repeticoes MiniMax, contexto, seis reimportacoes, periodos 100 -> 900 -> 100 em Devin/Codex/Cursor/MiniMax, uso bruto null e rotulos com seis casas.
- `swiftlint lint --strict --quiet`: PASS, zero alertas globalmente.
- Semgrep `p/swift`: 58 regras, zero findings/erros nas passagens de 10 arquivos centrais, quatro arquivos finais de persistencia/leitor e quatro arquivos de rotulos/UI; parsing aproximadamente 100% nessas passagens. Nao e certificacao de parsing do repositorio inteiro.
- Gitleaks Sources e Tests: zero findings. `git diff --check`: PASS.
- Writer nativo isolado: 15 ensaios passaram, 11 SIGKILL efetivos e quatro gravacoes concluidas antes do sinal. Cinco SIGKILL ocorreram no marcador anterior ao commit. Cada retomada teve snapshot completo e integrity_check=ok. Nenhum kill em banco pessoal; energia/hardware e todos os races multiprocesso nao certificados.
- Migracao Devin debug: leitura/reconciliacao 10,15 s, save 3,75 s, total do utilitario 17,89 s, RSS maximo 1.492.123.648 bytes. MiniMax: leitura 0,33 s, save 2,67 s, total 6,69 s, RSS maximo 196.722.688 bytes. Estas sao amostras em clone, sem alegar ganho global ou ausencia de vazamentos.
- GUI final amostrada em repouso: CPU 0,0%, RSS 518.928 KiB. Perfil prolongado/controlado permanece pendente.
- Pacote release arm64 build 206: build PASS, assinatura deep/strict PASS, SHA-256 instalado igual ao pacote: `d6701b864f003a08f6c3fdc577a5cf50c814292dd06c6b8d163619c674492917`.
- Encerramentos normais para instalar os builds foram conferidos sem processo restante, seguidos de reabertura e validacao. Importacao continua pertencendo ao processo do app; Quit encerra, sem daemon novo.

Os primeiros utilitarios de clone desta rodada estavam ligados a uma saida antiga do SwiftPM e nao certificavam o codigo final. Foram descartados como prova final e refeitos contra o modulo nativo da suite atual, com clones novos. Uma repeticao do harness em fixture antiga tambem foi descartada e refeita em banco novo. Compilacoes/testes RED ou falhas intermediarias nao contam como PASS.

## Revisoes independentes

Skills de diagnostico, SwiftUI, economia de saida, auditoria externa e verificacao final foram utilizadas. A revisao interna encontrou duas falhas de contexto e ambiguidade historica, reproduzidas e corrigidas. CodeRabbit tambem revisou o delta; seu minor sobre preferencia por messages.jsonl nao se confirmou na leitura das duas ordens.

Tres familias externas deram respostas reais PASS, sem findings concretos: Claude Opus 5.5 low e Gemini 3.1 Pro low revisaram o pacote backend completo selecionado; Grok 4.6 off revisou um pacote reduzido. Opus 4.6 removido e Grok com deadline foram tentativas falhas, preservadas sem contar como aprovacao. Nao houve Flash em High.

Os pacotes sanitizados nao continham bancos pessoais, mensagens, credenciais ou logs brutos. Revisores nao executaram os testes nem verificaram dados pessoais. O backend foi congelado no build 205; a mudanca posterior de rotulos do build 206 teve testes locais e revisao interna. Nao afirmar tres aprovacoes do repositorio inteiro ou de todas as dependencias.

Detalhes/modelos efetivos, hashes, falhas e escopos: `EVIDENCIAS_MODELOS_0.163.json`. Contagens, clones, ensaios e conferencia pessoal: `EVIDENCIAS_TEMPO_0.163.json`.

## Limites e proxima atividade

175 registros Devin/TOTAL 21.840.364 permanecem visiveis com aviso porque falta prova para recuperar identidade/horario proprio. As 1.522 representacoes incertas anteriores continuam arquivadas fora da soma. Dados ausentes nao foram inventados nem apagados.

Mudancas futuras de schema/identidade do produtor, fontes genericas sem ID, metadados raw diferentes e todos os locales nao foram certificados universalmente. O patch raw corrige regravacao identica; merge de objetos diferentes conserva a politica json_patch anterior. Windows/Linux/Intel, falta de energia e perfil prolongado de memoria nao foram executados nesta rodada.

Veredito: entregue com reservas delimitadas de fonte e ambiente. Proxima atividade: obter identidade/horario comprovados para os registros incertos e repetir a conferencia caso o produtor mude seu schema. Nao ha correcao confirmada de contagem/horario pendente neste escopo.
