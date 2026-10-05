# Validacao e entrega 0.159

Data: 2026-10-05. TokenGraph, branch dev, base Git 58b4a8decbf8a77875e3ba932eb6c637e6053477. O binario inclui alteracoes locais ainda nao comitadas.

## Pedidos e resultado

| Pedido | Antes | Depois | Estado |
| --- | --- | --- | --- |
| Entregar build em Applications | A rodada 0.158 validou primeiro apenas o bundle local; depois a copia instalada foi atualizada para 0.158 | 0.159.0/b199 instalado, aberto e conferido em /Applications/TokenGraph.app | Entregue |
| Cumprir regra de esforco em Flash | Gemini 3.8 Flash (High) criava modelo separado; apenas sufixos com hifen eram removidos | Mesmo nome base em graficos, sidebar, cores, heatmap e skills; Flash/Pro/versoes separados | Entregue |
| Preservar preferencias anteriores | Alias com (high) deixaria de coincidir apos normalizacao | Desligados e fixados com alias antigo acompanham o modelo base; undo/redo preservado | Entregue |
| Fontes e contadores corrigidos na 0.158 | Revisao antiga confundia shell Electron com todas as fontes de uso | Alteracoes Copilot/DSH/Codex preservadas no pacote entregue; limites da pesquisa continuam registrados | Entregue no escopo comprovado; pesquisa restante parcial |

Plano aprovado pelo usuario com sim antes destas edicoes. Impacto: ModelAggregation.swift, UsageStoreTools.swift, UsageStoreAggregation.swift, SkillUsageLoader.swift, tres arquivos de testes, version.env, CHANGELOG.md, HANDOFF.md e este relatorio. Sem mudanca de views, leitores, dependencia ou formato do cache nesta rodada. Fontes sem contadores comprovados permanecem sem novos coletores.

## Evidencia de regressao e validacao

- Antes do patch, dois testes de normalizacao falharam com nove issues; testes de preferencias falharam com 16 issues e skills com oito issues. Logs: /tmp/tokengraph-normalizacao-vermelho-20261005.log, /tmp/tokengraph-preferencias-vermelho-20261005.log e /tmp/tokengraph-skills-vermelho-20261005.log. Falhas eram de expectativas, sem erro de compilacao.
- Depois: `swift test`, exit0, 556 testes em 43 suites passaram em 3,107 s. Sete testes de regressao adicionados. Cobertura inclui parenteses, sufixos mistos/repetidos, nomes nao vazios, anotacoes desconhecidas, Flash/Pro/versoes, fixados abaixo do corte/limite, desligados persistidos, reabilitacao sem aliases duplicados, undo/redo e skills de cache antigo. Configuracoes injetadas; testes nao acessam settings pessoal. Log: /tmp/tokengraph-normalizacao-suite-20261005.log.
- Repro sintetico compilado contra Core: Flash (High)=100 + Flash=100 agora gera Flash=200; Pro=100 fica separado. Nenhum token descartado ou adicionado.
- `swiftlint lint --strict --quiet --no-cache --reporter json`: exit2 global, 179 alertas preexistentes, igual ao final da 0.158; nenhum novo par arquivo/regra. Duas linhas longas introduzidas em fixtures foram quebradas. Resultado /tmp/tokengraph-lint-0.159-final-20261005.json. Nao declarar lint global aprovado.
- CodeRabbit CLI revisou 31 arquivos, findings0, outcome completed, exit0, sem completed_with_warnings nesta passagem. Indice alternativo preservou o indice real; .mimosa e dados pessoais excluidos. Relatorio /tmp/tokengraph-coderabbit-review-0159-report-20261005.md e JSONL /tmp/tokengraph-coderabbit-review-0159-20261005.jsonl. Este relatorio e o HANDOFF posterior nao pertencem ao snapshot revisado; ajuste final de quebra de linhas em teste nao altera logica.
- `git diff --check` passou. Revisao final de diff/status; indice real sem arquivos staged. Nenhuma atribuicao de autoria ou operacao Git de publicacao.

## Pacote instalado e tela

`swift build --build-system native --scratch-path .build/package-arm64 -c release --arch arm64`: exit0, 21,27 s. Avisos existentes e depreciacao do motor native permanecem no log /tmp/tokengraph-release-0.159-20261005.log.

Bundle existente atualizado sem remover sua pasta; recursos SwiftPM e licenca BSD Zstandard preservados. Info.plist: versao 0.159.0, build199, timestamp 2026-10-05T11:32:06Z, GitCommit58b4a8d como base, sem implicar commit novo. Arquitetura arm64. `otool -L` confirma bibliotecas do sistema, sem Zstandard/Homebrew dinamico. Assinatura ad hoc; `codesign --verify --deep --strict --verbose=2` passou no pacote local e instalado. Nao houve notarizacao/publicacao.

SHA-256 do executavel local e instalado, iguais: `9186440583d9d913f2167cc5f8a965a9866ab40eeba7f84485eee20256ce1ff0`. Copia feita com ditto apos encerrar a instancia instalada por CUA; ausencia de processo conferida antes da copia. A observacao AX imediatamente apos encerrar retornou procNotFound, consistente com o encerramento confirmado, sem ser tratada como prova isolada de sucesso. Nova instancia PID23132 conferida por CLI em /Applications/TokenGraph.app/Contents/MacOS/TokenGraph.

CUA abriu o caminho instalado. About confirmou Versao0.159.0; botao Fechar devolveu a tela principal. Atualizar dados voltou a ficar disponivel apos carregamento. Para verificar o modelo com uso real, filtro temporario Ultimos7dias mostrou `gemini 3.8 flash`, TOTAL3.001.799 no grafico de modelos e legenda, inclusive abaixo do corte1%, demonstrando que o fixado antigo continuou valendo. Captura de tela inline obtida nesta conversa. Depois, filtro original Hoje restaurado via interface; tema e toggles nao alterados, sem edicao direta de settings.

Cache apos abertura: v12, 305.131 eventos, failedTools vazio. Agy continua com56eventos, IN2.984.177, OUT17.622, TOTAL3.001.799; nome bruto continua Gemini3.8Flash(High). O agrupamento muda somente o rotulo. Crescimento de Codex nesta sessao vem de registros novos; totais de snapshots com instantes diferentes nao sao comparacao de regressao.

Backups: /tmp/TokenGraph-Applications-0.158-b198-20261005T1135Z.tar, /tmp/TokenGraph-local-0.158-b198-20261005T1133Z.tar, /tmp/tokengraph-version.env-20261005T1125.bak e /tmp/tokengraph-Info-20261005T1125.plist.bak. A copia instalada anterior0.157 tambem permanece em /tmp/TokenGraph-Applications-0.157-b197-20261005T1115Z.tar. O relatorio0.158 descreve a entrega parcial no instante original; a instalacao0.158 posterior e a entrega0.159 corrigem esse estado.

## Limites e proxima atividade

Somente macOS arm64 validado. Nao houve commit, push, tag, branch, worktree, PR, merge ou reescrita. Scanners pesados e CI remota nao executados nesta rodada; ferramentas Python/C++/QML/PowerShell nao se aplicam aos arquivos Swift alterados. Nao afirmar confianca absoluta fora dos contratos e dados verificados.

Continuam no RECOVERY_BACKLOG.md o perfil de memoria da GUI, sobreposicao de rotulos do eixo X e fontes ainda sem contador comprovado. Esta rodada nao corrige esses itens nem atribui consumo inexistente. Proxima atividade proposta: diagnosticar os itens de GUI/performance ja registrados, com plano especifico antes de editar.
