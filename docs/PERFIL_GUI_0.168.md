# Perfil GUI Release 0.168 e evidencia historica

Data: 06/10/2026. Continuacao de diagnostico, sem patch de producao. App instalado 0.168.0/build 211 arm64, fonte 44a49c4, mesma instancia durante a coleta. HEAD inicial 57d5307, branch dev. Evidencias duraveis em EVIDENCIAS_PERFIL_GUI_0.168.json, incluindo as 692 amostras, scripts executados, hashes e pareceres literais.

## Pedido e resultado

Continuar a verificacao de desempenho e das limitacoes historicas apos a correcao 0.168. Antes havia somente amostras isoladas de RSS; agora foram medidos repouso, duas recargas pelo botao nativo e recuperacao em uma janela de 693,417 s (11,56 minutos). Perfil curto entregue; causa de memoria retida e estabilidade por horas continuam parciais. Nenhum novo defeito funcional confirmado justifica patch nesta etapa.

## Medicao executada

proc_pid_rusage/RUSAGE_INFO_V2 a cada aproximadamente um segundo; ABI 160 bytes conferida no SDK local. CPU convertida pelo mach_timebase_info 125/3 e calibrada contra ps: 43,0945 s nativos versus 0:43.10. CPU abaixo e percentual de um nucleo, calculado pelo delta, nao ps %cpu acumulado. Custo medio da consulta 23,95 us, maximo 284,63 us. Sampler terminou exit 0; PID e contadores monotonicamente consistentes. Host com 48 GiB RAM, macOS 27.0.1.

| Fase | Amostras | Janela observada (s) | Footprint pico (GiB) | Footprint final (GiB) | RSS final (GiB) | CPU media (%) |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Repouso inicial | 121 | 120,396 | 0,936 | 0,936 | 1,649 | 0,105 |
| Recarga 1 | 88 | 87,307 | 4,042 | 1,726 | 3,768 | 36,729 |
| Recuperacao 1 | 222 | 221,766 | 1,767 | 1,767 | 3,077 | 0,096 |
| Recarga 2 | 67 | 66,245 | 4,390 | 3,419 | 4,225 | 46,504 |
| Recuperacao 2 | 194 | 193,684 | 3,419 | 1,620 | 3,444 | 0,098 |

As janelas de recarga terminam quando o botao habilitado foi observado em consulta AX posterior. Nao representam duracao exata da importacao. CPU acumulada nas fases de recarga: 32,067 e 30,806 s. Leitura/escrita atribuidas ao processo: 3.611.688.960/514.056.192 bytes e 1.390.501.888/505.061.376 bytes. Esses contadores nao isolam SQLite, arquivos produtores ou registros novos.

Footprint final/mediana dos ultimos 30 s caiu de 1,767 para 1,620 GiB entre os ciclos; nao houve crescimento progressivo observado nesses dois finais. Ambos continuam acima do repouso inicial. A recuperacao 1 variou 43.712.512 bytes; a recuperacao 2 caiu 1.931.264.048 bytes. Nao chamar toda fase de recuperacao de constante. Fontes vivas, dois ciclos e amostragem de um segundo nao provam ausencia de vazamentos, pico absoluto ou equivalencia de workload.

## Mapas apos a janela

footprint -p 76158 --swapped -f bytes e vmmap -summary 76158 terminaram exit 0, fora da janela de CPU. Footprint 1.739.379.128 bytes; Malloc Small reclaimable 2.077.327.360 bytes. vmmap mostrou 691.6M bytes alocados e 943.1M de fragmentacao DIRTY+SWAP (58%) na tabela de zonas malloc. Sao evidencia de memoria reclamavel e fragmentacao, sem stacks para atribuir a causa a um leitor ou caminho de codigo.

Dirty do footprint inclui Swapped; DIRTY do vmmap exclui SWAPPED. Reclaimable nao e parcela a subtrair do footprint. Mapas foram capturados em instantes diferentes. Pico vitalicio 4.719.088.152 bytes nao equivale ao pico amostrado da janela. Espaco virtual reservado nao e RAM consumida. Retencao pelo allocator, aquecimento de caches e vazamento permanecem hipoteses sem discriminacao nesta medicao.

## Os 175 registros historicos

Consulta readonly no snapshot congelado da etapa anterior, com criterio tool=devin, source_event_id NULL e superseded_by NULL: 175 linhas, TOTAL 21.840.364. metadata_json NULL nas 175; zero JSON invalido. Sem request, sessao, path, thread/turn, raw ou horario proprio recuperavel nesses campos. Consulta usou usage_devin_scope e levou 0,010 s.

Depois foram lidos sequencialmente os cinco BLOBs originais usage_legacy_snapshots.content: 155.053.995 bytes, hashes conferidos, exit 0 em 2,681 s. Encontradas 346 representacoes candidatas cobrindo diagnosticamente as 175 linhas/147 assinaturas. Todas possuem somente date, tool, model, input, output, cache e total. Nenhum campo extra, metadata ou identidade omitida pelo decoder foi confirmado nessas representacoes.

Assinaturas repetidas impedem correspondencia individual unica. Isso nao reatesta respostas, nao autoriza deduplicar, corrigir datas ou fabricar identidades. Os 175 permanecem preservados e nao reatestados. Fonte produtora nao foi consultada nesta etapa; o snapshot nao certifica o banco vivo depois das duas recargas. Esta verificacao nao certifica todas as outras fontes nem explica a perda ocorrida antes desses caches.

## Revisoes externas e verificacao local

Mesmo pacote tecnico agregado sanitizado, SHA-256 2b48332a5eb60fbe64c10e2fc6b94427d1d184afa5eefe48eba0d029b036e5fe, sem DB, eventos, conversas, arvore GUI, paths pessoais, auth ou PID real. Pi/opencode-go/glm-5.3 high: 39,11 s. OMP/opencode-go/kimi-k3 high: 87,87 s. Ambos exit 0/stop, zero ferramentas e fallback. Modelos efetivos registrados nos eventos CLI; nao atestacao criptografica do servidor. Flags no-session nao garantem retencao remota zero.

Ambos: contratos 1 (medicao), 2 (conclusao limitada aos dois ciclos) e 4 (limites) PASS; contrato 3 (causa da memoria) INCONCLUSIVO. GLM calculou incorretamente amplitudes das fases: rejeitadas e recalculadas nas amostras locais. Kimi presumiu Reclaimable como subconjunto do footprint: rejeitado como prova de bug apos conferir as colunas originais. Nenhum dos pareceres vale como aprovacao global. Ambos descumpriram ASCII; Kimi tambem passou de 350 palavras. Pareceres literais conservados como dados JSON escapados.

Conferencia local offline: contagem 692, mesmo PID, tempo/CPU monotonicamente consistentes, extremos/CPU por fase recalculados, hashes dos artefatos originais iguais. GUI final capturada via MCP Kimi CU, mesmo processo, sete dias, paineis preenchidos e botao Atualizar dados habilitado. Esta observacao nao substitui confronto integral de fonte/SQLite/GUI.

A diferenca entre limites Visivel 6/8 e barras 8/12 foi investigada: paineis possuem 3 ferramentas/9 modelos explicitamente fixados. VerticalCharts.swift:188-195 e ModelAggregation.swift:260-282 adicionam fixados fora do prefixo, sem duplicar. A diferenca e compativel com esse contrato, sem novo ranking integral; isoladamente nao prova falha de filtro. P3 confirmado de texto: ajuda de PanelControls.swift:66-67/97-98 descreve quantidade desenhada sem mencionar fixados adicionais. Texto permanece inalterado nesta etapa documental; registrar ajuste futuro sem alterar semantica ou preferencias.

Skills diagnosing-bugs, post-completion-verification e coordenacao externa usadas, alem de analise delegada e MCP. Plugin CodeRabbit da etapa anterior permanece documentado; nenhum novo delta de codigo exige nova chamada nesta continuacao.

## Entrega e pendencias

Entregue: perfil curto real, analise dos BLOBs originais, duas revisoes externas, conferencia offline e visual, relatorio/evidencias. Parcial: causa do degrau de memoria, estabilidade prolongada e identidades dos 175. Nao executado: novo build, novos testes, suite completa, scanners pesados, novo SIGKILL, energia/hardware ou outras plataformas. Nenhuma escrita manual no DB, preferencias ou codigo de producao. App permanece 0.168/build 211; etapa documental com commit somente local sem assinatura, sem push ou reescrita.

P2 permanece: pico transitorio de 4,390 GiB, memoria final acima do basal e custo de CPU/IO por recarga. Proxima atividade: perfil separado de alocacoes com workload congelado e marcacao precisa de conclusao, antes de otimizar um caminho especifico. P1 historico exige nova prova propria do produtor; os caches examinados nao fornecem os campos ausentes. Resultado do perfil: PASS COM RESSALVAS no escopo observado; causa e identidade historica INCONCLUSIVAS.
