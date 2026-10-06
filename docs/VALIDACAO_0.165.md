# Validacao da importacao e dos graficos 0.165

Solicitacao: corrigir as perdas de migracao, preservar evidencias e metadados no SQLite, validar consistencia/retomada e eliminar o aviso Custom UnitPoint dos graficos. Branch dev; somente commits locais.

## Correcoes e evidencia

| Caso | Antes | Depois | Evidencia |
| --- | --- | --- | --- |
| Sessoes diferentes em caches legados | Duas ocorrencias podiam virar uma | Contextos contraditorios nao compartilham identidade | RED 20 esperado / 10 observado; fixtures SQL e referencia |
| BLOB historico ja importado | Contexto nao era reexaminado | Todos os stamps preservados passam pelo reparo retomavel | Cinco BLOBs pessoais e fixtures sem arquivos originais |
| Copia antiga invalida | Sobrescrevia diagnostico atual e repetia trabalho | Erro determinista por path/stamp, marcador -1; falha transitoria continua pendente | LegacyCacheFailureTests e LegacyReadConsistencyTests |
| Ordem de registros anonimos | Ordem mudava correspondencia e soma | Realocacao iterativa preserva capacidade e contradicoes | Escopos parciais, inversoes e caminho com tres slots |
| Chave livre realocada | Ocorrencia seguinte podia reutilizar a chave | Reserva imediata de todas as chaves do caminho | RED oito falhas: 2/20 em vez de 3/30; GREEN |
| Flag residual no meio do caminho | Inconsistente apos planejamento; append ja corrigia | Correta desde o planejamento | RED somente antes de append; nao demonstra perda persistida |
| Carimbo e bytes de arquivo alterado | Bytes novos podiam ficar sob stamp antigo | Conferencia antes de decodificar/registrar evidencia | Fixture de leitura divergente |
| Arquivo/BLOB vazio | Caminho de armazenamento nao tinha tipo explicito | zeroblob(0), retorno de bind validado, erro determinista isolado | Publicload vazio + valido passou antes e depois no Mac; portabilidade, nao RED real |
| Hermes com excesso em outra dimensao | Saldo positivo OUT podia ficar oculto por excesso IN | Residuo positivo reativado por sessao/dimensao | Sequencia 20,20,31; antes arquivo terminava em 21 |
| AxisValueLabel | Ancora automatica reproduzia Custom UnitPoint | Nove eixos usam ancoras nomeadas | Controles positivos e 32 renders das views reais |

O reparo historico nao substitui o descritor, ledger ou falha do arquivo atual. Marcador e eventos sao gravados na mesma transacao. Cancelamento, timeout ou erro SQLite propagam e permitem retomada. BLOBs invalidos conservam seus bytes e diagnostico; nao sao descartados. O caminho normal segue SQLite; os caches binarios antigos sao evidencia preservada, nao persistencia ativa.

## Falhas da verificacao anterior

Os testes anteriores nao cobriam uniao de copias divergentes, ordem com contexto parcial nem todas as recuperacoes. Aprovar um snapshot coerente nao comprovava completude historica. Essas conclusoes de migracao foram insuficientes e ficam substituidas pelos confrontos desta rodada.

Dois primeiros harnesses temporarios foram ligados a objetos Swift antigos. Suas somas encontraram 21 representacoes Devin adicionais, mas nao validavam o patch atual. Foram descartados e nunca aplicados ao banco pessoal. O caminho real dos objetos foi conferido, com hashes de binario/modulo/objetos. As 21 linhas sem identidade tinham vetores e horario de gravacao de nodes aposentados ligados a nove respostas canonicas; nao justificavam consumo adicional. O codigo nao retira registros anonimos ativos anteriores por fingerprint sozinho.

Um novo clone Debug do codigo atual atingiu o limite de gravacao e nao passou. Conferencia apos rollback: integrity_check=ok, 670.244 linhas, cinco marcadores pendentes. Um clone anterior do modulo atual concluiu e preservou os totais das 19 ferramentas, mas nao substitui a verificacao final em Release.

## Verificacoes locais

- Suite final: 821 testes em 71 suites PASS; inclui recuperacao SQLite, concorrencia, cancelamento e migracao. Log /tmp/tg-165-suite8.log.
- SwiftLint global strict PASS. Semgrep: 58 regras, 141 arquivos Sources, zero findings e parsing aproximadamente 100%. Gitleaks Sources/Tests zero findings. git diff --check PASS.
- Tres SIGKILL reais antes de COMMIT, binario Release do codigo 895050c: integrity_check=ok, uma linha anterior e marcador 0 apos kill; retomada termina com duas linhas e marcador 1, primario/backup sem diferenca. Nenhum kill no banco pessoal. Nao certifica falta de energia/hardware ou toda intercalacao possivel.
- Nove ancoras ajustadas em cinco arquivos de graficos; 32 renders combinando oito views, duas larguras e escala linear/log sem Custom UnitPoint. Outro aviso de dimensao automatica no empilhado log e separado; sem erro de dados demonstrado.
- Python de apoio executado via uv. A venv do repo SSA deixou de estar disponivel durante a rodada; scripts stdlib passaram a usar uv run --no-project --python 3.13. Nao houve recriacao de venv ou instalacao de dependencias.

## Revisoes independentes

Skills de SwiftUI, debugging/migracao e coordenacao externa, subagentes e CodeRabbit foram usados. CodeRabbit CLI 0.8.2/plugin 1.1.4 produziu alertas reais e tambem sugestoes rejeitadas: capturar toda falha de leitura esconderia erros SQLite transitorios, e uma condicao do replay apontada nao e alcancavel nos callers existentes. Resultados completed_with_warnings/unverified findings nao contam como aprovacao limpa. O CLI nao revela um modelo verificavel do backend.

Opus 5.5 low, Gemini 3.1 Pro low e Grok 4.6 off receberam pacotes iguais por rodada, com ferramentas/sessoes/memoria/regras/extensoes desativadas e diretorio isolado. Codigo/fixtures foram sanitizados e validados; nenhum banco, preferencias, credencial ou log pessoal enviado. Revisores nao executaram testes nem certificam runtime ou o repositorio inteiro.

Opus encontrou os defeitos reproduzidos de diagnostico, stamp/bytes, ordem e chave livre. Um alerta sobre ausencia de exclusao SQL foi refutado com o SQL completo. A tentativa v2 do Opus excedeu o limite e nao conta como PASS. Na rodada final, Opus esgotou quotas nos provedores anterior e Cursor; Sonnet tambem sem quota. Essas falhas ficam registradas. No pacote final de 181.933 bytes/SHA-256 fcd97a3e0acc84b56ef83112e5555fe3ded7254343c6178226163104dca2bf39, Gemini PASS; Grok UNVERIFIABLE sem findings. MiniMax M3 low/OpenCode Go excedeu 245 s sem parecer. Nenhuma tentativa falha conta como aprovacao. As tres familias Claude/Gemini/Grok participaram de varias passagens anteriores; o fechamento externo final permanece parcial. Evidencias com modelo efetivo, exit, duracao, hashes, respostas e limites em EVIDENCIAS_MODELOS_0.165.json.

CodeRabbit final do delta 7ec2b8a..895050c concluiu apos duas tentativas limitadas: duas fontes com zero issues publicadas/completed_with_warnings e um teste com zero issues/completed; exit 0 e hashes antes/depois iguais. Aviso unverified findings preservado. Nenhuma cobranca adicional ativada.

## Entrega final

Clone final Release aceito: 670.244 -> 708.435 linhas fisicas, zero chaves antigas ausentes, zero BLOBs alterados, cinco marcadores 1 e zero reparos pendentes. Os totais e contagens ativas das 19 ferramentas ficaram exatamente iguais. Primario e backup: integrity_check=ok, zero diferencas de eventos e tabelas de controle. Nenhum campo antigo de data/modelo/vetor/identidade foi alterado; nenhuma chave de metadata/raw antigo perdida ou alterada.

Verificador independente conferiu fingerprints, duas representacoes da data, JSON/raw, identidades, aposentadorias e auxiliares: zero divergencias. 55.684 campos temporais bateram com a evidencia capturada; 613.123 linhas fisicas antigas nao possuem essa prova. Isso nao inventa prova do produtor.

Reparo inicial Release: 176,19 s; segunda carga 1,76 s; backup e validacao total 195,86 s. RSS maximo 1.832.452.096 bytes e peak footprint 3.873.263.456 bytes no harness; nao equivale ao uso da GUI em repouso. A migracao inicial continua custosa, mas os marcadores evitam repeti-la.

Pacote 0.165.0/build 208, origem 895050c, arm64, assinatura deep/strict PASS; instalado em /Applications/TokenGraph.app com SHA-256 8d1d53b0cf27bc4132c05f29d1abff767fe0b31be79a5b66bddf9a3dcaaaeabc, igual ao pacote.

Entregue: banco pessoal migrado e comparado integralmente com o clone aceito, com os mesmos resultados. Reparo pessoal 202,56 s, recarga 1,92 s, backup/validacao total 217,36 s. Preferencias byte a byte iguais antes e depois da GUI. Backups anteriores preservados em /tmp/tg-personal-{primary,backup}-before208.sqlite3, /tmp/tg-personal-settings-before208.json e /tmp/TokenGraph-207-before208.zip.

GUI aberta e populada no tema GitHub Dark, periodo padrao Ultimos 7 dias; About exibiu 0.165.0, X/Fechar foi acionado e ausencia do About confirmada na observacao seguinte. Cliques com verificacao automatica inconclusiva foram confirmados pela nova captura, sem repeticao cega. A abertura realizou importacao normal das fontes vivas, separada do corte da migracao. O app foi deixado aberto. Backup sincronizado e validado depois da leitura viva em 36,98 s; confronto integral subsequente confirmou principal/backup integros e zero diferencas nas seis tabelas, com 709628 linhas fisicas. Os totais pos-abertura estao nas evidencias como corte separado. stdout/stderr ficaram vazios e o log unificado filtrado nao registrou UnitPoint/AxisValueLabel durante a observacao. CPU observada em repouso 0,0%; RSS caiu de 2.245.376 para 1.210.784 KiB apos cerca de cinco minutos, sem prova de ausencia de vazamentos.

Capturas nativas MCP foram observadas na conversa; About snapshot B7302554-8ACD-4865-9119-8CD295CE384A e janela principal E26537D6-FE9B-4D99-BDEA-466AFF7861C9. Nao foram gravados PNGs locais: a tentativa de salvar a imagem em um argumento JavaScript excedeu o limite de revisao da ferramenta; nenhuma aprovacao foi solicitada, e a verificacao visual foi concluida com as capturas nativas.

Status: correcoes, migracao, pacote instalado e conferencia visual entregues. Fechamento externo final parcial pelos limites acima; nao ha aprovacao universal do historico. Nada ignorado no escopo de defeitos reproduzidos. Somente commits locais; nenhum push, branch nova, PR, merge ou reescrita.

Campos sem evidencia recuperavel continuam opcionais, sem valores inventados. Permanecem 175 registros Devin antigos sem identidade/horario proprio recuperavel. Historico sem fonte restante, agregados sem horario individual, outras plataformas e memoria prolongada nao sao certificados por esta rodada.
