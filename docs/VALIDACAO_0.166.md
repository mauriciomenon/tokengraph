# Sincronismo de selecao e periodo 0.166

Solicitacao: corrigir botoes de selecao e periodos que nao aplicavam os filtros de forma consistente.

## Defeitos reproduzidos e correcoes

| Caminho | Antes | Depois |
| --- | --- | --- |
| Modelo desligado com cache quente | A consulta seguinte devolvia dados corretos, mas a observacao do grafico nao recebia a mudanca | Dependencias de eventos e preferencias registradas antes de retornar o cache |
| Novos eventos com cache quente | Total memoizado sem notificacao de atualizacao | Dependencia de eventos preservada em agregacoes, inventario, cores e eventos ativos |
| Skills | Tres tipos filtravam apenas datas | Periodo, selecao de ferramentas e modelos desligados aplicados; alias mimocode corresponde a Mimo sem alterar registros |
| Volta a Personalizado | Datas salvas substituidas pelas do preset anterior | Datas escolhidas restauradas antes de persistir o periodo |
| Ampliar periodo | Ferramenta ligada na sidebar ausente da selecao compartilhada; fixture mostrava 10 em vez de 30 tokens | Ferramentas habilitadas no novo intervalo entram nos paineis, inclusive com layout restaurado; desligadas continuam excluidas |

O SQLite e os leitores de fontes nao foram alterados. Selecao de modelos continua ocultando modelos nos graficos de modelo e nos insights; totais de ferramentas mantem o contrato existente. Periodo proprio dos paineis continua independente do global.

## Validacao focada

- RED: cinco testes em SelectionObservationTests, 13 falhas em 0,005 s; comando swift test --build-system native --scratch-path .build/check-208 --filter SelectionObservationTests. Log /tmp/tg-166-selection-red3.log.
- GREEN: 225 testes em oito suites, 0,748 s de execucao, com o filtro SelectionObservationTests|PeriodPresetTests|TituloEPeriodoTests|AggregationStoreTests|StoreIntegrityTests|AggregationTests|ContadoresVisiveisTests|RefreshTests|AggregationPanelStoreTests. Log /tmp/tg-166-selection-green3.log.
- Oito testes novos incluem 17 entradas de cache, layout restaurado, ampliacao de periodo, Desfazer/Refazer, filtros de skills e alias Mimo. Preferencias injetadas; testes nao leem settings.json nem bancos pessoais.
- SwiftLint strict nos cinco arquivos alterados: zero violacoes. Log /tmp/tg-166-lint3.log. git diff --check aprovado.
- Suite completa, Gitleaks e scanners pesados nao executados nesta rodada, conforme escopo solicitado. Resultados de rodadas anteriores nao foram reapresentados como novos.
- CodeRabbit CLI 0.8.2 autenticado, plugin 1.1.4, tres escopos limitados aos cinco arquivos. Todos recusados antes da analise: Rate limit exceeded, espera informada de 16 minutes. Nenhum parecer ou aprovacao; hashes de arquivos preservados. Evidencias /tmp/tg-166-coderabbit-{core,ui,tests}.jsonl.
- Diagnostico com skills diagnosing-bugs, swiftui-expert-skill e swiftui-patterns, CLI e subagente de leitura. Documentacao primaria de Observation consultada: [SE-0395](https://github.com/swiftlang/swift-evolution/blob/main/proposals/0395-observability.md), especialmente dependencias de propriedades computadas e valores memoizados.

## Entrega e limites

- Entregue: /Applications/TokenGraph.app, 0.166.0/build 209, arm64, origem 29567bd. Build Release 32,79 s; assinatura deep/strict aprovada. SHA-256 do binario instalado igual ao pacote: 1015500be0cbf204ed3474e3eac858380a281c210016ac530c98e2355915fccb.
- GUI pelo MCP Kimi CU: graficos populados; sete dias/TOTAL 3,5B, trinta dias/TOTAL 10,7B, duas semanas/TOTAL 6,6B. Periodos e rodapes acompanharam os presets; best fit continuou recortando o inicio do painel configurado para isso.
- Modelo swe-2 desligado: checkbox 0, barras correspondentes removidas em ambas as variantes; religado e restaurado. Os totais de ferramentas preservam o contrato de nao excluir modelos apenas ocultados.
- Codex desligado: checkbox 0, TOTAL dos paineis 10,7B para 6,9B e suas 257 skills retiradas da lista por ferramenta. Desfazer restaurou 10,7B e as 257 chamadas.
- Personalizado restaurou exatamente os valores salvos antes da instalacao: 05/10/2026 12:21:10.828828 ate 12:31:10.828828; TOTAL 32,2M no recorte. Skills sem chamadas nesse intervalo mostraram estado vazio. Retorno aos sete dias e filtros originais confirmado.
- Preferencias completas semanticamente iguais ao baseline, inclusive paineis abertos/fechados, fixados e ferramentas conhecidas; diferencas de bytes limitadas a ordem de arrays codificados de Set. Nenhuma restauracao de arquivo aplicada por fora do app.
- About mostrou 0.166.0 e foi fechado com Escape; app permanece aberto. stderr contem somente aviso informativo ApplePersistenceIgnoreState do lancamento usado para abrir uma janela nova. Nao houve novo aviso Charts observado.
- Screenshots nativos foram exibidos na conversa. Menus transitorios produziram alvos expirados em algumas tentativas, rejeitadas e nao contadas como sucesso; selecao confirmada depois com teclado ou AXPick e nova leitura da tela. Evidencias compactas em docs/EVIDENCIAS_0.166.json.

Backups locais antes da instalacao: /tmp/TokenGraph-208-before209.zip e /tmp/tg-settings-before209.json. version.env salvo com timestamp em /tmp/tg-version-before209-*.env. Nenhum push, branch, PR, merge ou reescrita de historico.

Proxima atividade: repetir CodeRabbit quando a quota liberar, no mesmo diff. Perfil prolongado de memoria/importacao Release e limites historicos do banco continuam no RECOVERY_BACKLOG.md; nao receberam nova certificacao nesta rodada.
