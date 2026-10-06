# Validacao da base e fontes 0.164.0/build 207

Solicitacao: corrigir os defeitos de horario e duplicidade Devin, rever as demais fontes e validar o espelho SQLite com campos adicionais e revisoes independentes. Codigo instalado: `40d667e`, branch `dev`, macOS arm64. Commits somente locais; sem push, branch nova, PR ou reescrita.

## Falha da verificacao anterior

A verificacao anterior comparou estrutura, fingerprints e contadores com nodes do produtor. Isso nao comprovava identidade da resposta nem horario semantico. No Devin, 39.747 de 40.924 chamadas identificadas tinham minuto diferente do horario proprio da resposta, com deslocamento de ate 15,9 dias. Os 40.988 nodes tambem nao equivaliam a chamadas: existiam somente 16.120 identidades de resposta naquele recorte.

A 0.163 corrigiu horario e identidade Devin. A nova rodada encontrou omissoes adicionais de metadados, copias de blocos Claude e uma linha Cursor incerta. Integridade SQLite e aprovacao estatica nao substituem confronto com o produtor. As conclusoes anteriores sobre cobertura completa dos campos ficam superadas por este relatorio.

## Entrega por pedido

| Pedido | Antes | Agora | Estado |
| --- | --- | --- | --- |
| Horario e identidade Devin | Nodes materializados usados como chamadas e data | Identidade sessao/resposta, horario proprio, ambos os horarios preservados como evidencia | Entregue; historicos sem fonte continuam explicitamente incertos |
| Campos adicionais SQLite | Parte dos campos descartada ou apenas em JSON sem acesso SQL direto | 20 colunas virtuais consultaveis, captura original separada do enriquecimento historico | Entregue |
| Outras fontes | Campos de raciocinio/cache/contexto ausentes em formatos atuais | Codex, Qwen, Zcode, OpenCodex, Hermes e demais leitores ajustados com fixtures | Entregue nos formatos examinados |
| Copias Claude | Envelopes de blocos podiam representar varias chamadas | Agrupamento por resposta com contexto, indices, uso e horarios comprovados | Entregue |
| Cursor | Linha antiga com mesmo horario/modelo, vetor diferente e sem identidade API | Evidencia preservada, excluida da soma com marcador explicito de exportacao incerta | Entregue; nao declarada duplicata comprovada |
| Persistencia | Merge podia apagar nulls; validacao nao cobria resultado final gravado | Merge deterministico e validacao da linha retornada pelo SQLite antes do COMMIT | Entregue |
| Desempenho | Reativacao de identidades escolhia indice inadequado | Uso do indice parcial existente; etapa passou de mais de 56 s a 0,844 s no clone medido | Entregue no caso reproduzido |
| App e banco pessoal | 0.163/build 206 e snapshot 17 | 0.164/build 207 instalado; primario e backup snapshot 18 validados | Entregue |
| Revisao visual final | Tela anterior pertence ao build 206 | Servidor CUA encerra com erro -10005, inclusive apos reset | Parcial; captura e abertura GUI 207 nao certificadas |

## Banco e contrato de evidencias

Fluxo ativo grava `usage.sqlite3`, com historico relacional em `usage_events`, descritor e estados de importacao em SQL. Schema 2 foi ampliado de maneira aditiva; snapshot 18 exige releitura dos formatos antigos. Os cinco caches binarios antigos permanecem BLOBs integrais de evidencia, sem atuar como cache ativo de uso.

As 20 colunas virtuais sao `reasoning_tokens`, `reasoning_effort`, `cache_read_tokens`, `cache_write_tokens`, `requested_model`, `session_model`, `effective_model`, `model_origin`, `session_id`, `thread_id`, `turn_id`, `request_id`, `source_path`, `time_precision`, `event_date_field`, `source_timestamps_json`, `source_usage_json`, `duration_milliseconds`, `cost` e `currency`. `metadata_json` conserva os campos opcionais e permite evolucao sem inventar valores ausentes.

`source_usage_json` guarda a captura original sanitizada da fonte. `rawUsageJSON` permite enriquecimento historico, incluindo blocos Claude, sem apagar nulls desconhecidos. `source_timestamps_json` conserva os horarios tecnicos disponiveis; `event_date_field` identifica qual deles gerou a data contabilizada. Modelo da sessao, solicitado e efetivo ficam separados. Efetivo significa reportado pelo produtor, sem atestacao independente do servidor quando ela nao existe.

Novas capturas e anotacoes raw tem limite de 64 KiB; dados historicos mesclados nao sao truncados. Credenciais, texto de mensagens e campos pessoais conhecidos sao excluidos da captura tecnica. Isso nao equivale a garantia universal contra campos desconhecidos de futuros schemas.

A transacao valida counters, auxiliares, JSON, datas, identidade e fingerprint. O campo de data escolhido precisa corresponder a evidencia, respeitando a precisao numerica. `INSERT/UPDATE RETURNING` valida tambem a linha apos o merge antes de confirmar. Falha real interrompe a importacao da fonte com aviso e preserva o estado anterior. Nao se exige genericamente `TOTAL = IN + OUT` ou `reasoning <= OUT`, pois os contratos dos produtores diferem.

Consulta de registros contabilizados, incluindo seu nivel de prova:

```sql
SELECT tool, model, event_date, event_date_field, time_precision,
       requested_model, session_model, effective_model, reasoning_effort,
       reasoning_tokens, cost, duration_milliseconds
FROM usage_events
WHERE superseded_by IS NULL;
```

Ausencia de `event_date_field` no historico significa prova temporal indisponivel, nao que a data foi reconfirmada. Registros preservados nao podem receber evidencia inventada.

## Tres passagens de verificacao

1. Confronto independente de fontes reais: identidades, horarios, vetores, modelo e campos auxiliares. Leitores e verificadores independentes examinaram bancos e arquivos em modo de leitura.
2. Persistencia: fixtures, validacao nativa, transacoes com rollback, clone completo, comparacao SQL integral e verificacao independente de fingerprints/JSON/datas.
3. Revisao: skills de modelagem/migracao, CodeRabbit CLI e modelos externos Claude Opus 5.5 low, Gemini 3.1 Pro low e Grok 4.6 off. Cada familia recebeu o mesmo pacote final sanitizado. Nao foram enviados logs pessoais, credenciais ou bancos.

Os tres externos deram PASS no ultimo pacote de agrupamento Claude, chamador, guardas de copia e limite de raw. Isso e revisao estatica delimitada, nao aprovacao do repositorio inteiro. O primeiro Opus encontrou uma falta real de contexto em copias com mesmo indice; ela foi corrigida e testada. Tentativas anteriores com timeout/escopo insuficiente permanecem registradas e nao contam como aprovacao.

## Confrontos reais e limites

| Fonte | Evidencia independente | Limite |
| --- | --- | --- |
| Devin pessoal final | 16.427 respostas identificadas, todas compartilhadas; zero divergencias de horario/vetor/modelo/identidade/duracao/metadata | 175 registros anonimos/TOTAL 21.840.364 sem prova recuperavel preservados |
| Codex moderno | 4.944 identidades compartilhadas, zero divergencias; reasoning, effort, turno, thread e uso original presentes | 51 respostas posteriores ao snapshot ficaram separadas como novidade; Codex legado nao foi reatestado por esse verificador |
| Qwen API | 338/338 identidades; 332 cache e 295 raciocinio positivos preservados; zero divergencias | Outros 448 registros de formatos distintos cobertos por fixtures, sem o mesmo confronto independente |
| Claude | 222 envelopes positivos, 114 respostas; indices, UUIDs, horarios, duracoes e uso conferidos; zero divergencias | Data e o ultimo bloco conhecido, precisao segmento; nao e atestacao do horario final do servidor |
| Zcode ledger | 10.196 registros compartilhados e 37 chaves tecnicas mais request ID; zero omissoes/divergencias | 103 requests historicos/TOTAL 30.243.472 sem correspondente atual preservados |
| Hermes | 89 agregados, 1.260 chamadas declaradas; vetores, custo e horarios conferidos | Agregados nao permitem distribuir tokens por minuto; precificacao de sessao nao nula so existe nas fixtures examinadas |

Hermes conserva modelo de sessao: em 15 agregados ele difere do modelo efetivo. Precificacao da sessao fica separada da precificacao por modelo. Grok tambem e agregado por prompt. Nao repartir esses totais em horarios de chamadas que o produtor nao guarda.

No confronto pessoal final Devin, a fonte tem 41.634 nodes positivos, 25.207 copias e 16.427 identidades. Em 40.724 nodes o minuto de gravacao difere do minuto da resposta; a data espelhada corresponde a resposta, com diferenca maxima de 0,238 microssegundo. Modelo efetivo difere do default da sessao em 789 respostas; 128 geracoes auxiliares tem fallback explicito. Zero identidades atuais ausentes, conflitos ou linhas identificadas sem fonte. Esses numeros pertencem ao recorte final; os numeros do diagnostico inicial pertencem a um recorte anterior.

MiMo, OpenCode, OpenCodex, Copilot e MiniMax tiveram confrontos reais descritos nas evidencias da rodada; nao houve reatestacao universal de todos os registros historicos. Gemini nao tinha dados reais disponiveis e foi verificado com fixtures. DSH teve testes e leitura nativa, sem novo confronto independente do arquivo comprimido nesta rodada. Fontes sem contador reconhecido informam uso nao medido; isso nao significa consumo zero.

## Migracao e comparacao pessoal

Aplicativo antigo encerrado antes da migracao; primario, backup, preferencias e app anterior copiados para recuperacao local. O writer nativo concluiu a importacao com `persisted=true`, `cancelled=false`, nenhum erro de cache e avisos de erro vazios em todas as fontes. O snapshot tem 55.624 eventos; o historico fisico contem registros antigos e aposentados, portanto sua contagem e maior.

Comparacao readonly integral imediatamente depois da migracao, antes de nova abertura do app:

- Baseline pessoal: 668.408 linhas fisicas. Primario e backup atuais: 670.055 cada.
- `integrity_check=ok` nos tres bancos; zero diferencas de linhas entre primario e backup.
- Zero diferencas entre estados de importacao, migracoes, conflitos, falhas e snapshots legados.
- Zero chaves antigas ausentes; zero BLOBs antigos alterados ou ausentes.
- Verificador independente: zero fingerprints divergentes, JSON invalido, auxiliares negativos, cache acima de IN, datas duplas divergentes ou cadeias de aposentadoria invalidas.
- 55.495 provas de campo temporal conferem com a data gravada. Outros 613.123 registros com metadata nao tem esse campo; registros sem metadata sao contados separadamente. Nao declarar esse historico reconfirmado na fonte.
- SHA-256 das preferencias antes e depois: `4048b51516392260083d9114915a6b152f7048aa5d43f9fe783b3de3b0520569`.

Primario pessoal: `~/Library/Application Support/TokenGraph/usage.sqlite3`. Backup: `~/.tokengraph/usage-backup.sqlite3`. Copias anteriores: `/tmp/tg-personal-primary-before207.sqlite3`, `/tmp/tg-personal-backup-before207.sqlite3`, `/tmp/tg-personal-settings-before207.json`, `/tmp/TokenGraph-206-before207.zip`. Esses arquivos locais temporarios nao foram comitados.

## Testes, build e desempenho

- Suite completa: 801 testes/68 suites PASS, 3,182 s de execucao de testes, log `/tmp/tg-audit-suite-green10.log`. Novos testes incluem proveniencia, campos auxiliares, conflitos Claude, nulls, reativacao Cursor e rollback do resultado final do merge.
- SwiftLint global estrito: zero alertas. Semgrep final: 58 regras Swift, 114 arquivos Core, parsing aproximadamente 100%, zero findings. Gitleaks Sources e Tests: zero findings. Validacao pesada Python/SSA nao se aplica ao produto Swift e nao foi declarada executada.
- CodeRabbit CLI autenticado revisou 35 fontes/17 testes inicialmente e o diff final `58c23fd..40d667e`: tres fontes sem findings; dois testes com duas sugestoes triviais de mensagens exatas nas assertions. Nenhuma falha de codigo demonstrada; sugestoes registradas no backlog.
- Build Release arm64 23,14 s; assinatura deep/strict valida. Binario instalado e pacote tem SHA-256 `ad819e6c410f0ab1fd17a5ea5f7eeb9cacf9edb6547fa31b4633a45c3ccf6313`. Info.plist: 0.164.0/207, origem `40d667e`, macOS minimo 14.
- Reativacao de 44.378 relacoes: indice antigo excedeu 56 s; indice parcial explicito executou em 0,844 s no mesmo perfil. Nenhum indice extra ou timeout maior foi usado para esconder o problema.
- Migracao pessoal no harness debug: save 21,46 s; save e backup 41,35 s; importacao e validacao completa 139,32 s. Pico RSS 1.880.522.752 bytes. Isso nao e medida de latencia da GUI Release nem prova de ausencia de vazamentos.
- Zcode leu aproximadamente 585 MB de transcripts; 40,16 s no harness debug. Otimizacao adicional requer prova de quais eventos o produtor pode atualizar. Nao descartar eventos silenciosamente para reduzir a medida.

Fechar somente a janela conserva o processo de importacao. Quit termina o app; nao existe daemon independente. Testes de concorrencia, cancelamento e rollback continuam na suite. Os 15 ensaios de interrupcao fisica (11 SIGKILL e quatro gravacoes terminadas antes do sinal) pertencem ao build 206 e nao foram repetidos fisicamente no 207. Nenhum kill foi feito no banco pessoal. Falta de energia, hardware e outras plataformas nao certificados.

A conferencia visual 207 ficou bloqueada por `Computer Use server error -10005: codex app-server exited before returning a response`, repetido apos reset. Assinatura, pacote e banco foram verificados via CLI; screenshot, abertura GUI 207 e perfil de memoria Release nao foram declarados aprovados.

## Pendencias e proxima atividade

Corrigir os defeitos confirmados e migrar a base foi entregue. Prova integral do historico sem fonte, fontes sem contrato numerico, outras plataformas e validacao visual 207 permanecem parciais. Nenhuma revisao estatica ou amostra comprova ausencia universal de erros.

Proxima atividade: concluir a conferencia visual quando o servidor CUA voltar a responder, e medir a leitura Zcode no Release antes de qualquer otimizacao adicional. Nova fonte comprovada permite reconciliar registros incertos sem apagar evidencia. Ver `RECOVERY_BACKLOG.md` e os dois arquivos JSON desta versao.
