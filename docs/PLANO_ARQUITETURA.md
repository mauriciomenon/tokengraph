# Plano de arquitetura: o banco é a fonte de verdade

As fontes originais serão apagadas. O banco SQLite precisa guardar tudo, receber só o que é novo e responder às telas sem depender das fontes nem reler o histórico inteiro.

Medições de 09/10/2026, build de release, 304 mil eventos e 2.462 arquivos de fonte (`TG_CYCLE_PROBE=1 swift test -c release --filter realCycleProbe`).

## Situação medida

| Etapa | Custo | Quando |
|---|---|---|
| Releitura do histórico inteiro para as telas | 10,5 s | toda recarga com dados novos |
| Carga do snapshot do banco | 10,3 s | abertura do app |
| Histórico de 8 ferramentas para reconciliar | 2,1 s | toda recarga |
| Carregadores sem reaproveitamento por arquivo | Devin 23 s, Zcode 5,8 s, Cursor 4,3 s, Claude 2 s | quando um arquivo da ferramenta muda |
| Releitura completa do Codex | 50 s | só em "Reler todas as fontes" |
| Gravação | 26 s, agora 5,5 s | toda recarga (passo concluído) |

## Passos, em ordem

Cada passo é validado contra o banco real: suíte completa, comparação linha a linha ou dos totais com o resultado anterior e medição no app.

1. [x] Gravação incremental: eventos copiados intactos do banco não são reprocessados (0.190.0).
2. [x] Telas sem releitura completa (0.191.0, leitura completa 10,5 s -> 0,9 s, depois so o delta): depois da recarga, juntar à exibição só os eventos novos ou alterados. A leitura das telas não decodifica o JSON de metadados; extrai no SQL só os campos exibidos.
2b. [x] Gravação sem reposicionar linhas (0.195.0): `active_order` = ferramenta nos bits altos + posição dentro da ferramenta (`UsageArchive.orderKeys`). Medido no app: gravação 28 s -> 7 s, recarga 33 s -> 12 s. Medição por fase no registro (`fases:` e `Gravacao fases`). Sobra na gravação: 4,3 s dos ~50 mil eventos com relação de substituição (Codex 26 mil, Devin 20 mil) que ainda passam pelo caminho completo.
2c. [x] Abertura e recarga enxutas (0.196.0), medido no app: telas com dados em ~2 s (antes esperavam a carga do snapshot, 10 s); carga do snapshot 10 s -> 4,6 s (SQLite remove a evidência bruta; conferência dela em SQL); histórico de reconciliação só sob demanda; MiniMax só lê `v2/sessions`; eventos de substituição já aplicados no banco são reaproveitados (verificação por SQL); consultas de cobertura legada só onde há linhas sem identidade; índice parcial para modelos DeepSeek. Recarga 12,2 s -> 5,4 s; caminho incremental no banco real 2,1 s contra 11,7 s do completo, com tabelas idênticas.
    Restam por recarga: Claude 1,7 s (era 2,2 s; os arquivos agora são lidos em paralelo e unidos na ordem original, mesmo resultado no histórico real; o maior arquivo, 54 MB, limita o ganho. Reaproveitar por arquivo continua exigindo reler os que compartilham `message.id`, 310 ids em mais de um arquivo), gravação 2,8 s (reaproveitar 0,6, eventos 0,9, identidades 0,5, descritor 0,3, totais 0,2). Memória ~0,9 GB: dois conjuntos de eventos (cache da recarga e telas), cada um com uma caixa de metadata de ~430 B por evento.
2d. [x] Banco enxuto e confiável (0.200.0 a 0.203.0): trilha de auditoria (`usage_audit`, `usage_audit_alerts`) alerta qualquer queda de eventos ou tokens e salto acima de 25%; ids de cópia do Codex persistidos (`usage_replayed_ids`); Devin refaz só a linha sem identidade; cópias de backup comprimidas (8 semanais e 4 antes-perda); `sourceUsageJSON` igual ao bruto não é gravado duas vezes (migração única, 0 diferenças linha a linha em 307 mil linhas; 1,39 GB -> 892 MB após `VACUUM`). Limite conhecido: o descarte da cópia do pai do Codex é por janela de 1 s, porque usar o arquivo do pai como prova inflou o Codex em 21 B tokens.
3. [x] Leituras incrementais (0.206.0 a 0.211.0), medidas no banco e nos arquivos reais com resultado identico ao da leitura completa:
    - Devin: marca por sessao (`last_activity_at`) e maior `row_id`, mais uma impressao digital do conteudo bruto de cada linha (`tg_fp`, funcao registrada no SQLite): so voltam da fonte as linhas novas, as das sessoes alteradas e as cujo conteudo mudou, inclusive edicao em linha antiga sem mexer na atividade. Completo 22,3 s, incremental 1,2 s; leitura completa de seguranca a cada 24 h.
    - Codex: so o arquivo moderno alterado e relido; os demais voltam do cache se nenhum id que o alterado entregava sumiu (completo 46 a 49 s, incremental 0,25 a 0,4 s). A copia do historico do pai segue a janela de 1 s: provar a copia pela identidade do uso foi testado e rejeitado (16% das copias nao existem no pai por compactacao e 16 chamadas reais de subagentes repetem o uso do pai). `Scripts/codex_replay_window.py` repete a medicao.
    - Zcode: transcripts lidos em paralelo (6,7 s -> 3,7 s). Claude em paralelo (cerca de 2 s). Cursor (3,7 s, vem da API) e OpenCode (2,5 a 3 s) seguem com leitura completa.
    - Ciclo normal medido no app real: 2,7 s (antes 20 a 30 s).
4. [ ] Reconciliação lendo só as colunas e as janelas de tempo que usa.
5. [ ] Gráficos por consultas SQL agregadas (período, ferramenta, modelo) em vez de manter o histórico inteiro na memória, com testes de equivalência dos totais.

O botão "Atualizar dados" já lê só o que mudou; a releitura completa fica na opção explícita "Reler todas as fontes".
