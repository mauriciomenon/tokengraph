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
3. [~] Devin pronto (0.193.0, 21,8 s -> 1,9 s). Falta Zcode, Cursor e Claude, como no Codex. Devin (banco SQLite de 2,5 GB, sem marcador de alteracao): ler so linhas novas ou alteradas por `row_id` e assinatura barata por linha (tamanho de `chat_message`), juntando ao que ja esta no banco do TokenGraph; o contrato da recarga precisa aceitar delta por ferramenta sem rebaixar as linhas antigas.
4. [ ] Reconciliação lendo só as colunas e as janelas de tempo que usa.
5. [ ] Gráficos por consultas SQL agregadas (período, ferramenta, modelo) em vez de manter o histórico inteiro na memória, com testes de equivalência dos totais.

O botão "Atualizar dados" já lê só o que mudou; a releitura completa fica na opção explícita "Reler todas as fontes".
