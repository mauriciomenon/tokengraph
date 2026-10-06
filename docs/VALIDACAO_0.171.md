# Continuacao e selecao do gateway 0.171

Solicitacao original: continuar a recuperacao da fila e a correcao do TokenGraph, validando dados, selecao e periodos, com commits locais atomicos. Esta etapa concluiu a conferencia nativa que estava bloqueada e corrigiu um padrao de selecao adicional. Nenhum pedido anterior foi removido da fila.

## Correcao confirmada

O relatorio 0.170 afirmou incorretamente que OpenCodex estava desligado. A configuracao nao o excluia: ferramentas com dados eram ligadas automaticamente. OpenCodex registra a camada gateway, que pode representar chamadas ja registradas pelo cliente. A correlacao anterior nao prova identidade compartilhada de todas as linhas.

Antes, o gateway entrava automaticamente nos paineis, Indicadores e inventario de modelos. Agora, exige escolha explicita em enabledTools; disabledTools continua prevalecendo. Uma escolha explicita ja gravada permanece. O cache de eventos e invalidado quando enabledTools muda, incluindo Undo/Redo. Inventario bruto, eventos e SQLite continuam completos. O caminho sem gateway e sem ferramentas desligadas conserva retorno direto, sem copiar eventos.

Arquivos do patch: UsageStoreTools.swift, UsageStorePersistence.swift e UsageStore.swift. Regressao em SelectionOwnPeriodTests.swift. SelectionObservationTests.swift tinha uma expectativa antiga que restaurava ferramentas conhecidas removidas da selecao; foi alinhado ao contrato F12, verificando tambem que o inventario conserva Claude / TOTAL 20. Nao foi alterada a selecao explicita para satisfazer esse teste antigo.

## Validacao focada e pareceres

- RED: dois metodos, seis issues, exit 1. GREEN final: 53 testes/sete suites, exit 0, execucao 0,030 s. Filtros cobrem selecao, observacao, agregacao, ferramentas visiveis, corte de modelos e leitor OpenCodex. Resultados nao representam suite completa.
- SwiftLint strict nos cinco arquivos Swift alterados e git diff --check: exit 0.
- CodeRabbit: exit 0, outcome completed, zero issues; tres Sources e SelectionOwnPeriodTests. SelectionObservationTests ficou fora desse parecer e recebeu validacao local.
- Suplemento externo Pi/opencode-go: GLM5.3 PASS em 45,287 s/high reportado; KimiK3 PASS em 127,811 s/max reportado, high solicitado. Zero ferramentas, retries ou trocas de modelo observaveis. Sete hashes de Sources/contextos iguais. Packet sanitizado de 24.331 bytes, validacao de egress sem findings; nenhuma conversa ou identidade privada enviada. Pareceres completos no JSON ao lado.
- As tres passagens originais e suplementos anteriores continuam com seus limites. Total acumulado: 12 pareceres finais, oito PASS/quatro inconclusivos. Os quatro inconclusivos nao foram reinterpretados. Revisao estatica nao executa testes, nem atesta o backend fisico, retencao remota ou retries invisiveis.

## GUI nativa e SQLite

Build 217: X e Escape do About fecharam o dialogo. Desligar Devin continuou valendo ao trocar o periodo global. O primeiro painel manteve sua semana propria ao trocar o global para 30 dias; os demais adotaram a faixa global. As barras apareceram em Log nos empilhamentos por ferramenta e por modelo. Seis passos de Desfazer restauraram as escolhas de teste. A descoberta conservou tres ferramentas no inventario conhecido; a ordem de conjuntos serializados mudou. Nao houve restauracao por escrita direta de preferencias.

Build 218: OpenCodex aparece desligado com seus registros ainda no inventario. Ligar explicitamente mudou glm-5.3 de 299.270.319 para 300.994.389; Desfazer restaurou 299.270.319. Diferenca 1.724.070, exatamente o SQL do gateway na mesma faixa. Comparacao de modelos reconhece minusculas e prefixo zai/, conforme normalizador, mantendo Flash separado; SELECT inicial apenas pelo nome cru omitia aliases e foi corrigido na prova. Sao 27 observacoes de gateway retiradas do padrao, nao 27 duplicatas fisicas comprovadas. Outros modelos receberam dados novos durante a importacao normal; nao atribuir esses deltas ao opt-in.

Os sete valores exatos visiveis de ferramentas conferem com SQL no corte inclusivo observado, America/Asuncion, em cada build. No 218: schema 2 / snapshot 18 / leitor Pi 2; manifesto 64.422 igual ao SQL; failedTools vazio e quick_check OK. Os 175 Devin / TOTAL 21.840.364 conservam os 20 campos conferidos, hash igual ao baseline. Isso nao prova a origem individual ausente. Preferencias restauradas semanticamente; somente inventario conhecido ampliado e ordem de Set diferem do backup inicial.

Inventario readonly adicional de 150 SQLite nao trouxe novo vinculo comprovado de identidade/horario para os 175 Devin. Duas bases auxiliares possuem 4.542 IDs de exibicao, sem a ponte tecnica necessaria. Nenhum evento foi aposentado por vetor ou tempo aproximado. Os cinco BLOBs antigos nao foram relidos neste inventario. Detalhes individuais continuam privados em /tmp.

About do 218 exibiu 0.171.0 e fechou pelo X, retornando a janela principal. Imagem versionada EVIDENCIA_ABOUT_0.171.png. Screenshots pessoais dos graficos permanecem locais; seus hashes e comparacoes agregadas estao no JSON. Captura imediata apos trocar preset mostrou estado intermediario; o estado final foi conferido apos estabilizacao, sem repetir o comando. Undo foi validado pelos botoes, sem alegar funcionamento de Cmd+Z com menu de preset aberto.

## Entrega e limites

Entregue: build 218/0.171.0 em /Applications/TokenGraph.app, arm64, fonte 7fc4333; assinatura deep/strict e copia conferidas. SHA256 do binario: 47645f52f345fb38cf36cfe2e3a6a73267b03c5700b5e4dadd1c6592457f7185. Empacotamento exit 0; Swift Release 25,13 s. Smoke do empacotador desligado; app iniciado explicitamente, importacao normal concluida, stderr vazio na verificacao. App anterior e version.env preservados antes da atualizacao.

Parcial: historias sem prova individual, politica ao selecionar cliente e gateway juntos, cobertura de todos os produtores e fluxos GUI. Nao executado: suite completa, scanners pesados, novo SIGKILL pessoal, perfil de horas, energia/hardware ou outras plataformas. Uma abertura e amostras de processo nao certificam memoria prolongada nem ausencia universal de regressao.

Commit de codigo/config/testes 7fc4333, identidade humana preservada e assinatura desativada somente por comando autorizado. Fechamento documental em outro commit local. Sem push, branch, PR, worktree, merge ou reescrita. Proxima atividade: proveniencia individual e politica de camadas, somente com evidencias que permitam vinculo; demais fontes recuperadas continuam no backlog.
