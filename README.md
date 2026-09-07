# TokenGraph

App macOS para ver o uso de tokens das ferramentas de código neste Mac: heatmap, linhas, barras, acumulado e gráficos por modelo.

Leitura local dos historicos e consulta autenticada ao Cursor para obter seu uso. Interface em portugues do Brasil.

Versao 0.22: preferencias aplicadas na abertura, deteccao de programas e historicos com caminhos completos, seletores em dois niveis e avisos centralizados. Cache binario e contagem preservados. Evidencias e limites em [docs/VALIDACAO_0.22.md](docs/VALIDACAO_0.22.md).

## Handoff (ordens do produto)

Regras canônicas para agentes e manutenção, **sem contradição** (heatmap, eixos, período, git, testes):

→ **[docs/HANDOFF.md](docs/HANDOFF.md)**

Preferências curtas também em [AGENTS.md](AGENTS.md).

## Requisitos

- macOS 14 ou superior
- Swift 6.2 (Xcode ou Command Line Tools)
- Swift Package Manager

## Como rodar

```bash
swift test
Scripts/compile_and_run.sh
```

Para só empacotar o `.app`:

```bash
Scripts/package_app.sh
```

O bundle sai em `TokenGraph.app` na raiz do repositório.

## Heatmap (resumo)

- Quadrado **fixo** (`maxCell=24`)
- Eixo **X**: colunas de 1/2/4/6/8/12 h conforme o período (1 dia = muitas colunas de 1 h; semana = blocos ~4 h)
- Eixo **Y**: faixas da hora do dia em multi-dia (semana: `00h`…`20h`, 6 linhas) — **nunca** uma linha só na semana
- Semana = **7** dias de conteúdo
- Detalhe completo no handoff

## Onde ficam os dados

- Ajustes e cache: `~/Library/Application Support/TokenGraph`
- Cópia portátil do cache: `~/.tokengraph`
- Pastas antigas `TokenGrafos` / `.tokengrafos` são migradas na primeira abertura

Os testes nunca leem o `settings.json` real. Sempre `UsageStore(settings: AppSettings())`.

## Versão

Versionamento permanece `0.x`. Esta rodada e **0.21**. Nao vai a 1.0.

## Licença

[GPL-2.0](LICENSE)
