# Validacao da importacao e persistencia 0.162

## Pedido e entrega

Pedido: revisar em tres passagens, com modelos externos, plugins, skills e revisao independente; conferir toda a migracao dos caches antigos, corrigir os defeitos confirmados, validar consistencia/desempenho e produzir commits locais por etapa.

Entregue: correcoes no codigo, testes de regressao, SQLite pessoal conferido, app macOS arm64 instalado, interface/About observados e commits locais. Pasta `/Users/menon/git/tokengrafos`, branch `dev`. Codigo entregue `f6a0eef`, versao 0.162.0/build 202. Sem branch, worktree, PR, push, merge ou reescrita de historico. Arquivos locais `.mimosa` preservados fora dos commits.

Conferencia final: **PASS COM RESERVAS**. Nenhum defeito confirmado remanescente no escopo examinado. As reservas abaixo descrevem limites dos dados e da verificacao; nao significam aprovacao universal do produto.

Classes de evidencia: EXECUTADA = comando/teste efetivamente executado; CAPTURADA = resultado/estado ou tela registrado; INFERIDA = conclusao delimitada pelo codigo; RELATADA = relato historico. Os JSONs desta entrega guardam agregados e hashes, sem publicar bancos, preferencias, credenciais ou transcripts.

## Antes e depois

| Item | Antes | Depois e evidencia |
| --- | --- | --- |
| Persistencia | Caches binarios/JSON reduziam informacao historica; SQLite foi introduzido nas rodadas 0.160/0.161 | SQLite continua sendo o armazenamento canonico, schema 2, snapshot 15; cinco originais integrais preservados em BLOB. EXECUTADA |
| Revisao do leitor | Aumentar a versao podia aplicar novamente a correcao de vetores nativos v13 | Cutoff historico fixado em 13; releitura seletiva Devin/Zcode para snapshots 13/14. EXECUTADA |
| Identidade Devin | Leitor procurava `id`, enquanto a fonte atual fornece `node_id` | Identidade `session_id:node_id`, sem usar request compartilhado como identificador unico. EXECUTADA |
| Promocao anonima | Fingerprint/ordinal podiam consumir outra origem, perder metadata ou duplicar apos remocao de ID | Proveniencia compativel, reservas das chamadas anonimas atuais, reutilizacao de chaves historicas e preservacao de metadata. EXECUTADA |
| Ledger Zcode | Remocao/restauracao de fontes podia criar ciclo de substituicao e ocultar consumo | Reativacao limitada a IDs atuais com prova declarada; recuperacao de relacoes antigas com guardas contra ressurreicao indevida. EXECUTADA |
| Historico da tela | Falha de leitura podia comprometer a exibicao/retry | Historico anterior e aviso preservados ate leitura completa; indice parcial nao substitui o historico. EXECUTADA |
| Desempenho do writer | 5.000 promocoes demoraram 15.907,34 ms; repeticao anonima 3.318,94 ms | Promocao 233,76 ms; repeticao 170,32 ms, com mesmos contadores, linhas e metadata. EXECUTADA |
| SwiftLint | 574 alertas/41 erros na 0.161 | Zero alertas, exit 0, sem enfraquecer regras/exclusoes. EXECUTADA |
| API publica | 722 simbolos principais; 724 na uniao de tres grafos com extensoes | Contagens iguais, nenhuma adicao/remocao na comparacao. EXECUTADA |

As separacoes de funcoes preservam contratos e evitam uma classe monolitica. O planejamento anonimo reutiliza `current_keys` e indices SQLite; nao cria outra camada de persistencia ou dependencia. Revisao Ponytail confrontou simplicidade/reutilizacao; revisao independente confrontou os caminhos de identidade e os cursores finais.

## Banco pessoal e migracao

Conferencia readonly de 2026-10-05, 19:42:25 UTC, apos backup pela rotina nativa:

- Primario: `~/Library/Application Support/TokenGraph/usage.sqlite3`.
- Backup: `~/.tokengraph/usage-backup.sqlite3`.
- Ambos `integrity_check=ok`, schema 2, snapshot 15, estados sincronizados na conferencia.
- Visiveis: **320.493 registros / TOTAL 118.755.519.071**.
- Cobertos por representacoes mais precisas: 329.369 / TOTAL 74.841.574.965, arquivados fora da soma.
- Incertos: **1.522 / TOTAL 471.747.254**, preservados com aviso e fora da soma. Nao representam consumo adicional comprovado.
- Cinco origens antigas: **155.053.995 bytes** em BLOB, hashes identicos aos originais protegidos. Arquivos antigos tambem preservados; nao sao um segundo cache binario ativo.
- **38.129 promocoes** anonimo -> identidade Devin. Zero registros anteriores sem correspondente; nenhuma perda historica sem contabilizacao encontrada. Verificacao incluiu compatibilidade de proveniencia e campos opcionais anteriores.
- Devin: 40.924 chamadas atuais identificadas e 6.822 chamadas historicas anonimas sem correspondente, conservadas; 47.746 visiveis, tambem observadas na GUI.
- Crescimento visivel liquido desde snapshot 13: 7.945 registros. As 43.409 novas *chaves* Devin incluem 38.129 promocoes de registros existentes; nao sao 43.409 novas chamadas nem prova desse volume de consumo novo.

Metadados opcionais estao materialmente presentes no SQLite: reasoning em 20.736 eventos visiveis, cache read em 83.637, cache write em 34.421, modelo solicitado em 54.385, modelo efetivo em 77.268, origem do modelo em 84.643, sessao em 76.940, duracao em 10.815 e custo em 13.821. Thread, turn, request, caminho, precisao temporal, moeda e JSON de uso tambem foram conferidos. Campos ausentes do produtor nao sao inventados; modelo solicitado nao prova modelo servido. JSON de uso por evento tem limite; os cinco caches antigos estao completos em BLOB.

Migracao completa adicional em clone isolado do schema 1, compilada do codigo final:

| Medida | Resultado |
| --- | --- |
| Antes | 307.209 registros / TOTAL 117.234.744.926 |
| Depois | 307.215 / TOTAL 117.234.990.872 |
| Delta demonstrado | 6 registros / 245.946 tokens |
| Migracao | 113,55 s |
| Repeticao sem mudancas | 0,390 s |
| Leitura historica | 1,330 s |
| Integridade e originais | Primario/backup ok; cinco BLOBs preservados |
| RSS maximo do harness debug | 1.691.795.456 bytes |

Esta medida nao e memoria da GUI. A comparacao controlada anterior, preservada no JSON, pertence a uma revisao anterior aos ultimos ajustes; sua reducao de RSS de 3,67% nao e atribuida ao artefato final.

## Encerramento, preferencias e desempenho

A importacao pertence ao Store do aplicativo. Fechar a janela conserva o processo; Quit encerra o processo, sem daemon separado. Testes de ownership/cancelamento passaram. Na conferencia nativa, o PID permaneceu apos Cmd+W e a persistencia avancou. A automacao CUA pode reabrir a janela ao observar o app; a ausencia visual da janela fechada nao foi certificada. Quit normal foi seguido da confirmacao de ausencia do PID.

Ensaios do writer final em SQLite sintetico isolado: **15 passaram**, com **11 SIGKILL efetivos**, incluindo cinco imediatamente antes do COMMIT, e quatro processos concluidos antes do sinal programado. Cada reabertura validou integridade, snapshot, historico e geracao completa; nenhum lote parcial foi aceito. Isso nao certifica falta de energia/hardware nem toda combinacao multiprocesso. Nenhum desses ensaios alterou o banco pessoal.

Uma acao visual com indice AX antigo atingiu temporariamente periodo/layout. A ocorrencia foi informada e corrigida usando o SettingsStore nativo, com copia timestamp anterior. `AppSettings` do primario e de `settings.json.previous` foi comparado por Equatable com o baseline: identico. Hash de JSON pode variar pela ordem de Sets; nao se afirma igualdade byte a byte das preferencias.

Writer final, 5.000 chamadas com fingerprint comum: sem mudancas nos totais/linhas, promocao 233,76 ms, repeticao anonima 170,32 ms, repeticao de IDs conhecidos 109,25 ms. Com 30 grupos de sessao/thread/request intercalados e ordem invertida: 290,13 ms, 258,62 ms e 113,11 ms, respectivamente. Metadados de custo/duracao por grupo e integridade tambem passaram. Consultas usam indice de anonimos por ordem/chave e indice de legado vivo; nao varrem o bucket nativo inteiro para cada cobertura legada.

GUI final em repouso durante 30 s: CPU 0,0 a 0,1%; RSS inicial 508.720 KiB, final 508.432 KiB, maximo 508.880 KiB. Amostra curta nao prova ausencia de vazamentos ou custo em todos os workloads.

## Validacao executada e revisores

| Verificacao | Resultado e limite |
| --- | --- |
| Suite completa Swift | 713 testes em 55 suites, 2,837 s, PASS |
| SwiftLint strict global | Zero alertas, exit 0; regras intactas |
| API | 722 simbolos principais e 724 incluindo extensoes, iguais |
| Semgrep final | 9 arquivos centrais, 58 regras Swift, zero findings, parsing aproximadamente 100% |
| Semgrep global anterior | 216 arquivos, zero findings nos trechos analisados; 20 PartialParsing, cerca de 97,5% das linhas |
| Gitleaks Sources/Tests finais | Zero findings |
| Encerramento do writer | 15 ensaios PASS: 11 interrompidos, quatro concluidos antes do sinal |
| Dados pessoais | Integridade, cinco hashes, promocoes, campos, preferencias e backup conferidos |
| Git | Diff check, identidade humana e mensagens conferidos; configuracao GPG mantida |

Testes novos cobrem remocao/reordenacao/reaparecimento de IDs, repeticao de IDs conhecidos, chaves anonimas antigas, sessoes distintas, metadata opcional e ciclos de substituicao. Fixture de schema 1 remove o novo indice antes da coluna legada para reproduzir corretamente o schema antigo. Nao foi acrescentada dependencia.

Tres passagens externas da 0.161 produziram **nove respostas reais de Claude/Gemini/Grok**, preservadas em `EVIDENCIAS_MODELOS_0.161.json`. O fechamento 0.162 produziu mais **cinco respostas validas**. Gemini detectou um defeito de ordinal confirmado e corrigido; o pacote final `f6a0eef` recebeu PASS do Gemini 3.1 Pro. As ultimas tentativas Grok terminaram por stream/rede e Claude low/high por quota 429; nao contam como aprovacoes. Duas chamadas iniciadas com pacote anterior apos erro no gerador foram abortadas e registradas fora da contagem.

CodeRabbit revisou 121 arquivos Sources e 54 Tests, com 12 apontamentos confrontados localmente; Sources concluiu com warnings. Chamada global acima de 150 arquivos foi rejeitada. Nao se afirma aprovacao CodeRabbit do ultimo commit inteiro. Revisores independentes locais confrontaram as correcoes e os caminhos normais dos loaders. A conferencia final readonly nao encontrou defeito confirmado adicional.

Skills utilizadas: external-model-audit-coordinator, Ponytail e post-completion-verification, alem do plugin CodeRabbit. Modelos externos receberam apenas pacotes sanitizados de codigo/testes, com ferramentas/sessoes/skills/extensoes desativadas e sem publicar pensamento interno. Ultimo pacote: 15 arquivos, 109.619 bytes. Nao foi usado Flash com high. Ferramentas Python/Qt/C++ do outro repositorio nao se aplicam ao produto Swift e nao foram declaradas como executadas.

## App entregue e commits

`/Applications/TokenGraph.app`: 0.162.0/build 202, `GitCommit=f6a0eef`, Mach-O arm64. Pacote local e copia instalada possuem SHA-256 **26d6b8bdd7ce4e6e399b43b8d28030ab3c59b708e41f40da702b7873cbc490de**. Assinatura adhoc verificada com deep/strict nos dois destinos; backup do app anterior preservado.

Abertura nativa, painel principal e About foram capturados por CUA. About mostrou 0.162.0 e X/botao Fechar; clique fechou o About e devolveu a tela principal. Capturas aparecem nas respostas da ferramenta desta rodada; nao se inventa arquivo PNG inexistente. Periodo personalizado e tema anteriores foram restaurados e conferidos.

Commits locais por etapa: `f58300c`, `0538933`, `b0b4e1d`, `49bca01`, `82a456a`, `f6a0eef`; relatorios finalizados em commit documental posterior. Autoria/committer humanos configurados foram preservados, sem trailers ou credito de ferramentas. Assinatura desativada apenas por comando, conforme autorizacao; configuracao GPG nao alterada. Sem push ou publicacao. Commit apenas documental posterior nao altera o binario e nao exige recompilacao.

## Reservas e proxima atividade

- 1.522 representacoes incertas exigem nova prova de origem/identidade para eventual conciliacao; permanecem preservadas e sinalizadas. Dados que o cache antigo ja descartou e nao possuem fonte restante nao podem ser reconstruidos.
- Backup periodico permanece em 24 h. Foi sincronizado pela rotina nativa nesta conferencia; futuras alteracoes das fontes podem produzir diferencas esperadas ate o proximo backup.
- Verificacao completa foi executada em macOS arm64. Intel, outros sistemas, falha de energia/hardware, perfil prolongado de memoria e todas as combinacoes multiprocesso nao foram certificados. SwiftUI atual nao oferece entrega Windows/Linux.
- Semgrep global possui parsing parcial. O motor native do SwiftPM continua com aviso de depreciacao do toolchain; empacotamento final concluiu normalmente.
- Quorum externo final das tres familias ficou parcial por quota/conexao; erros registrados, sem tratar falha ou timeout como sucesso.

Proxima atividade registrada em `RECOVERY_BACKLOG.md`: reconciliar representacoes incertas quando houver fonte nova comprovada e ampliar evidencias de plataformas/durabilidade conforme ambiente disponivel. Nao ha patch confirmado pendente desta rodada.

Evidencias permanentes: `EVIDENCIAS_MIGRACAO_0.162.json` e `EVIDENCIAS_MODELOS_0.162.json`. Logs executados adicionais estao em `/tmp/tg-*-release-0162*` e `/tmp/tg-*-0162-20261005*`; arquivos temporarios podem ser removidos pelo sistema. Os JSONs permanentes preservam os resultados relevantes, sem os dados pessoais brutos.
