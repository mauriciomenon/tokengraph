# TokenGraph

Aplicativo macOS para acompanhar consumo de tokens: mapa de calor, linhas, barras, acumulado e graficos por ferramenta ou modelo.

Le historicos locais e consulta autenticada ao Cursor. Interface em portugues do Brasil, periodo inicial de uma semana e totais IN, OUT e TOTAL.

Versao **0.26.0**, build **17**. Recarga preserva indicadores de caches antigos, tolera fontes removidas e evita diretorios excluidos. Heatmap diario conserva os tokens do primeiro dia parcial. [Validacao e revisao do PR](docs/VALIDACAO_0.26.md).

## Requisitos

- macOS 14 ou superior.
- Xcode com Swift 6.2 ou superior e componentes SwiftUI/Charts.
- Swift Package Manager. SwiftLint e ShellCheck para verificacao local.

A validacao desta rodada usa Apple Silicon. Execucao Intel permanece fora do escopo por decisao do usuario. A interface atual nao suporta Windows ou Linux.

## Compilar e executar

Selecione o Xcode instalado por `DEVELOPER_DIR` quando necessario. Neste ambiente, o caminho usado foi `/Applications/Xcode-beta.app/Contents/Developer`.

```bash
swift test --build-system native
swiftlint lint --strict
shellcheck Scripts/*.sh
ARCHES=arm64 SIGNING_MODE=adhoc Scripts/package_app.sh release
open TokenGraph.app
```

O bundle fica na raiz do repositorio e nao e versionado. `Scripts/compile_and_run.sh` tambem compila e abre o aplicativo. O motor `native` do SwiftPM esta depreciado no toolchain atual; a limitacao permanece documentada no backlog.

## Comportamento

- Heatmap com celulas de tamanho limitado a 24 pt e eixos independentes. Semana possui seis faixas horarias e sete dias de conteudo.
- Seletores distinguem programas instalados de historicos disponiveis. Desligar uma ferramenta preserva seus dados.
- Avisos ficam recolhidos, com contagem. Fontes e detalhes completos aparecem sob demanda.
- Atualizar dados consulta Cursor e rele fontes alteradas. Reler todas as fontes ignora o cache; Redesenhar usa dados em memoria.
- Totais e graficos respeitam periodo e selecao. Cache do heatmap usa as horas efetivas por coluna, evitando recalculos para larguras equivalentes.

Regras completas: [HANDOFF](docs/HANDOFF.md). Limites conhecidos: [RECOVERY_BACKLOG](RECOVERY_BACKLOG.md). Historico: [CHANGELOG](CHANGELOG.md).

## Organizacao

- `Sources/TokenGraph`: interface, paineis, graficos e exportacao.
- `Sources/TokenGraphCore`: leitores, persistencia, agregacoes e estado da aplicacao.
- `Tests/TokenGraphTests`: testes isolados de fontes, cache, concorrencia e agregacoes.
- `Scripts`: compilacao, empacotamento e icone.
- `docs`: contratos do produto e relatorios tecnicos de validacao.

## Dados e higiene do repositorio

Settings e cache ficam em `~/Library/Application Support/TokenGraph`; copia portatil em `~/.tokengraph`. Diretorios antigos TokenGrafos/.tokengrafos sao migrados pelo aplicativo.

Testes usam `UsageStore(settings: AppSettings())`, sem ler preferencias reais. Capturas, perfis, conversas e configuracoes locais de assistentes ficam fora do Git. `AGENTS.md` permanece local e ignorado. `.gitignore` preserva os arquivos no disco; nao apaga historico ja publicado.

GitHub e GitLab usam remotos SSH. A branch de desenvolvimento atual e `dev`; a principal permanece `master`. Nenhum merge faz parte desta rodada.

## Versao e licenca

Versionamento permanece `0.x`, sem migracao para 1.0. [GPL-2.0](LICENSE).
