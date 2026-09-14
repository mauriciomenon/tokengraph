# Validacao 0.19.0

Rodada de 2026-09-06, build 10, branch dev.

## Solicitacao original e resultado

Auditar e corrigir contagem do Cursor, barras desproporcionais, saturacao visual, controles dos paineis, indicadores e desempenho. Pedido complementar: X preserva configuracao, lixeira exclui configuracao sem apagar uso, ajuda contextual e recolhimento dos graficos.

| Pedido | Status | Resultado |
| --- | --- | --- |
| Cursor subcontado | Entregue | Cookie correto, rejeicao de HTML, CSV estrito, cobertura explicita e cache preservado ao falhar |
| Modelos e acumulado | Entregue | Barras horizontais compactas, percentuais sobre TOTAL, preenchimento discreto e escala logaritmica corrigida |
| Fechar/reabrir/recolher | Entregue | X na extremidade, menu de paineis, lixeira de configuracao, desfazer e ajuda contextual |
| Sidebar | Entregue | TOTAL do periodo em destaque, IN/OUT e seletor de ordenacao; eventos em disco na ajuda |
| Integridade e desempenho | Entregue com limites | JSONL limitado por registro, arrays completos, cache por ferramenta, series memoizadas e erros visiveis |
| Ultima conferencia visual | Parcial | Controles e detalhes verificados; Mac bloqueado impediu validar ultimo ajuste do heatmap estreito e barras logaritmicas |
| Portabilidade | Parcial | Build macOS arm64/x86_64; execucao arm64. Interface SwiftUI nao portada para Windows/Linux |

Nenhum pedido foi ignorado. Persistencia do layout entre execucoes nao foi implementada; fechar/reabrir conserva configuracao na sessao.

## Evidencia de dados reais

- Cursor antigo recebia HTTP 200 com HTML de autenticacao e aceitava como CSV vazio: zero eventos no cache sem aviso.
- Exportacao autenticada conferida: 2363 linhas, 2224 com tokens positivos, uma com zero e 138 sem contagem. TOTAL dos registros contabilizados: 1,288,659,161.
- Em 06/09/2026, inicio local 03:00 UTC, 19 registros totalizaram 26,709,587 tokens. Campos ausentes nao foram estimados.
- OMP: 1286 eventos, IN 109,415,434, OUT 1,044,042 e TOTAL 110,459,476. Cache exclusivo incorporado ao IN; igualdade IN + OUT validada nesta fonte.
- Divergencias historicas entre componentes e TOTAL de outras fontes sao informadas, preservando o TOTAL original.
- Exportacoes privadas, credenciais e historicos nao fazem parte do commit.

## Validacao local

- 119 testes passaram em cinco suites, incluindo CSV, overflow, preservacao de cache, filtros personalizados, fechar/reabrir/desfazer, limites temporais, arrays extensos e JSONL acima de 2 MiB/limite de 16 MiB.
- Builds release arm64 e x86_64 passaram. Bundle arm64 empacotado com assinatura ad hoc e alvo minimo macOS 14 verificado.
- ShellCheck passou. Semgrep: 109 regras, 24 arquivos, zero achados; parsing parcial em macros de AggregationTests limita cobertura.
- Gitleaks, TruffleHog e detect-secrets: zero achados nas execucoes locais.
- SwiftLint executado, com erros/avisos de estilo remanescentes: verificacao nao limpa. Duas condicoes duplicadas funcionais removidas; nao houve refatoracao transversal para eliminar toda a divida de estilo.
- Revisoes independentes de dados, store e interface; CodeRabbit revisou tambem arquivos novos adicionados ao indice. Achados aplicaveis corrigidos; sugestoes contrarias a preservacao de cache, ASCII ou limites do grafico nao aplicadas.
- Ferramentas Python, QML, Java e PowerShell nao aplicaveis aos arquivos Swift desta rodada; nao foram contabilizadas como validacao executada.
- git diff --check passou.

## Validacao visual e desempenho

Interface nativa inspecionada por captura de tela: barras de modelos compactas, sidebar com TOTAL, fechar pelo X e reabrir pelo menu, recolher paineis e cartao de detalhe dentro do grafico. Clique no detalhe conferido; movimento continuo do ponteiro nao foi exercitado por automacao.

Ultima captura antes do bloqueio mostrou a necessidade de limitar o heatmap a largura disponivel. Ajuste implementado e revisado no codigo, com build/testes passando; sua conferencia visual final ficou pendente. Nao foi salvo arquivo de captura para este relatorio.

Leitura completa real na interface: 28.2 s para cerca de 410 mil eventos Codex e demais ferramentas. Amostra anterior de 33.9 s nao e benchmark controlado. OMP isolado: mediana de 105 ms; scanner de 16.8 MB em 10.35 ms. Processo em repouso apresentou CPU 0%; amostra de footprint 255.3 MiB, pico 1.1 GiB. Esses numeros nao comprovam ausencia de vazamentos.

## Pendencias e proxima atividade

Conferir heatmap estreito e barras logaritmicas com o Mac desbloqueado. Depois, perfil instrumentado de memoria e leitura incremental por arquivo, falhas de leitura/migracao de ajustes e formatos OpenCode, conforme RECOVERY_BACKLOG.md. Nao ha alegacao de ausencia absoluta de bugs.
