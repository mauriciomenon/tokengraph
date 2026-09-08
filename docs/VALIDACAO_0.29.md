# Validacao 0.29

08/09/2026. TokenGraph 0.29.0, build 20, branch dev. macOS 27 beta arm64, UID 501.

## Solicitacao original

Implementar o plano aprovado apos auditoria dos reviews, fazer commits locais sem push e emendar nova verificacao de comentarios. Nenhum merge ou novo PR autorizado.

## Entregue

- Agregacoes: uma sequencia comum de datas civis atende linhas, modelos e acumulado. Evita repeticao do limite inferior na segunda hora de outono e preserva tokens nas transicoes de meia hora de Lord Howe. O eixo conserva o inicio parcial na primavera.
- Modelos: denominador do corte de 1% inclui eventos sem modelo das ferramentas e periodo selecionados, no mesmo passe. Modelos vazios continuam ocultos.
- Gemini: seleciona session-*.json somente com pai imediato chats. Metadados em subdiretorios nao interrompem importacao.
- Qwen: API valida com zero registra cobertura antes de ignorar evento. Sessao ausente/invalida e TOTAL zero com IN/OUT positivos geram erro claro; erros de JSON continuam sem expor conteudo privado. Cobertura parcial e precedencia de fontes preservadas.
- Paineis: edicoes de titulo, exibicao, periodo e comandos coletivos impedem substituicao durante bootstrap. Undo do titulo continua agrupado. Ativacao do periodo proprio, troca de preset, recarga e reabertura compartilham atualizacao das datas relativas; datas customizadas permanecem intactas.
- Sidebar: eventos do periodo sao calculados junto aos totais memoizados. Eventos no disco permanecem no tooltip. Ferramentas nao instaladas ou sem consumo ficam esmaecidas, mantendo acesso ao historico e a desativacao.
- Heatmap multidia usa dd/MM inclusive em periodos longos. Mensagem de HEX invalido deriva sua cor de AppTheme.
- Teste de persistencia usa destino temporario existente, com configuracao alterada e guard verificado, sem ler settings.json real. Testes Qwen foram separados em SurfaceQwenTests.swift para manter limite de arquivo, compartilhando as mesmas fixtures.
- Relatorio 0.26 foi limitado ao escopo TokenGraph; referencias a atividade externa SSA Qt foram retiradas sem mudar codigo ou autoria.

## Validacao local

- Suite completa: 251 testes em 14 suites passaram com cobertura, incluindo regressao, concorrencia, locks SQLite, cancelamento e erros reais de permissao sob UID 501.
- Reproducoes originais demonstraram 10 tokens virando 20 na hora repetida, tick inicial atrasado 45 minutos, modelo de 0,1% visivel, chat usado apesar de API zero e metadado Gemini causando falha global. Os casos foram incorporados aos testes, com contraprovas de filtros, limites e erros.
- Revisao independente identificou a transicao de meia hora ainda omitida e o zero Qwen contraditorio. Ambos foram corrigidos, cobertos por testes e reavaliados sem outra falha concreta nesses patches.
- SwiftLint estrito: zero ocorrencias. ShellCheck e git diff --check passaram. Semgrep: 58 regras Swift, 62 arquivos, zero achados e aproximadamente 98,2% das linhas analisadas; parsing parcial de macros continua sendo limite, nao cobertura integral.
- Detect-secrets: zero candidatos no codigo/documentacao, incluindo arquivos novos. TruffleHog: zero candidatos, sem verificacao externa de credenciais. Gitleaks: zero achados no patch completo, incluindo arquivos novos.
- Build release arm64 concluido; codesign --verify --deep --strict passou. Bundle conferido como 0.29.0/build 20. Backup de version.env feito antes da alteracao, em arquivo temporario com timestamp.
- Ferramentas Python (py_compile, ruff, ty, pip-audit, bandit, vulture, pytest), PSScriptAnalyzer e ferramentas C++/QML nao se aplicam aos arquivos versionados deste projeto Swift. Nao foram substituidas por afirmacoes de aprovacao.

As primeiras execucoes falharam: uma compilacao encontrou arquivo sendo editado; testes novos tinham expectativas de caminho /var versus /private/var, layout padrao e mensagem Qwen encapsulada. Essas falhas foram diagnosticadas e corrigidas antes da suite final. O primeiro SwiftLint usou toolchain incorreto; foi repetido com DEVELOPER_DIR explicito. Semgrep auto com metricas desligadas foi rejeitado; a execucao valida usou p/swift. Nenhuma falha foi contada como sucesso.

## Validacao visual e desempenho

Bundle final aberto e inspecionado por acessibilidade e capturas da tela nesta conversa. Semana com seis faixas, IN/OUT/TOTAL e avisos recolhidos preservados. Sidebar mostrou, por exemplo, Codex com 7.118 eventos do periodo versus 516.414 no disco; Zcode com 2.085 versus 7.491. Valores sao instantaneos e mudam com novas leituras.

Ativar Periodo proprio mostrou datas atualizadas para o minuto da acao, em vez das datas globais anteriores. Desfazer restaurou o estado. Periodo de seis meses exibiu cabecalhos dd/MM; o teste terminou novamente em uma semana. Recarga inicial observada: 4,5 s. Alinhamento foi conferido na janela disponivel; arraste para todas as larguras e contraste de todos os temas nao foram exercitados.

Ensaio isolado de geracao de 92 dias de datas, 31 repeticoes: mediana anterior 0,234 ms; enumeracao civil 1,548 ms. O custo adicional corrige conservacao dos tokens em fusos com transicoes fracionarias. A lista temporaria tem aproximadamente 2.209 datas no caso de 92 dias; nao ha nova varredura de eventos por linha da sidebar. Footprint instantaneo apos interacoes: cerca de 312 MB. Oito amostras de CPU ficaram em 0,0%; amostragem de pilha mostrou a thread principal no run loop. Esses dados nao demonstram ausencia absoluta de vazamentos ou deadlocks.

## Nova rodada de reviews

CodeRabbit CLI concluiu revisao de 26 arquivos alterados com zero apontamentos, evento review_completed e exit code 0. O codigo de producao final estava nessa revisao; a separacao posterior dos testes Qwen foi validada pela suite completa. Nao confundir esse resultado com revisao remota dos commits locais.

Duas consultas posteriores a auditoria ao PR #1 nao encontraram comentarios novos ou alterados; a ultima continha 41 comentarios. Nao foram publicados comandos/comentarios para bots. Como nao houve push, os bots do PR continuam vendo ddbf14d3, anterior a esta rodada.

Alertas refutados: crash Amazon Q em oldStatus! nao e alcancavel no fluxo atual; onGeometryChange usado tem disponibilidade compativel. Refresh Cursor no bootstrap segue TTL de 300s documentado. Essas sugestoes nao foram aplicadas. O PR automatico Qodo #2 permanece fora do patch; suas sugestoes mudam contratos e podem introduzir crash.

## Pendencias e proxima atividade

- Revisao efetiva Bito ainda nao comprovada apos habilitacao. Limites de plano Sourcery/CodeRabbit e controle do Qodo Fixer permanecem registrados em RECOVERY_BACKLOG.md. Nenhuma compra ou mudanca de permissao nesta rodada.
- Alertas de complexidade Qlty, API modelGrandTotal sem consumidor no app e organizacao de outros testes sao itens nao bloqueantes registrados no backlog.
- macOS Intel permanece fora do escopo por decisao anterior; Windows/Linux nao suportados pela interface SwiftUI atual. Ciclos NSXPC/AppKit observados em rodadas anteriores no macOS beta precisam confirmacao em sistema estavel.
- Commits locais por slice: 1194712 (calculos), 112fb6b (loaders), 15979cc (paineis/inventario), seguidos pelo commit desta documentacao e versao. Sem push. Proxima atividade: publicacao e nova revisao remota somente apos autorizacao.

Status: correcoes e revisao local entregues; integracoes com limites externos permanecem parciais. Nenhum pedido foi ignorado. Nao ha evidencia para afirmar certeza absoluta de 100%.
