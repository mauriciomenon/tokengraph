# TokenGraph

App macOS para ver o uso de tokens das ferramentas de código neste Mac: heatmap, linhas, barras, acumulado e gráficos por modelo.

Leitura local. Sem nuvem. Interface em português do Brasil.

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

## Onde ficam os dados

- Ajustes e cache: `~/Library/Application Support/TokenGraph`
- Cópia portátil do cache: `~/.tokengraph`
- Pastas antigas `TokenGrafos` / `.tokengrafos` são migradas na primeira abertura

Os testes nunca leem o `settings.json` real. Sempre `UsageStore(settings: AppSettings())`.

## Versão

Versionamento permanece `0.x`. Esta rodada é **0.15**. Não vai a 1.0.

## Licença

[GPL-2.0](LICENSE)
