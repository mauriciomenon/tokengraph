# TokenGraph

TokenGraph acompanha o consumo de tokens de assistentes de programacao no macOS. Compare ferramentas e modelos, consulte os totais de entrada e saida e visualize como o uso varia ao longo do tempo.

O aplicativo le os historicos das ferramentas instaladas e consulta os dados de uso do Cursor com a autenticacao existente no computador. A interface esta em portugues do Brasil.

## Recursos

- Graficos de linhas, barras e consumo acumulado.
- Mapa de calor para identificar dias e horarios de maior uso.
- Filtros por ferramenta e periodo, com totais IN, OUT e TOTAL.
- Paineis configuraveis e exportacao de graficos.
- Indicadores de fontes disponiveis e avisos de leitura.

## Compilar e executar

Requer macOS 14 ou superior e Xcode com Swift 6.2 ou superior. A compilacao foi validada em Macs com Apple Silicon.

Na raiz do repositorio:

```bash
ARCHES=arm64 SIGNING_MODE=adhoc Scripts/package_app.sh release
open TokenGraph.app
```

O script gera `TokenGraph.app` na raiz do repositorio. Se houver mais de uma instalacao do Xcode, defina `DEVELOPER_DIR` com o caminho da versao desejada.

## Locais dos arquivos

| Arquivo | Conteudo |
| --- | --- |
| `~/Library/Application Support/TokenGraph/settings.json` | Preferencias de interface, ferramentas e paineis. |
| `~/Library/Application Support/TokenGraph/usage-cache.plist` | Cache dos dados de uso, para acelerar a abertura e a atualizacao. |
| `~/.tokengraph/usage-cache.plist` | Copia adicional do cache. |

`~` representa a pasta pessoal do usuario. Os historicos originais permanecem nos diretorios de cada ferramenta.

## Testes

```bash
swift test --build-system native
swiftlint lint --strict
shellcheck Scripts/*.sh
```

Os testes verificam a leitura das fontes, os totais, os filtros, o cache e as recargas concorrentes. Usam configuracoes proprias, sem carregar as preferencias pessoais do aplicativo. SwiftLint e ShellCheck precisam estar instalados para as verificacoes de codigo e scripts.

## Documentacao

- [Historico de alteracoes](CHANGELOG.md)
- [Validacao da versao 0.29](docs/VALIDACAO_0.29.md)
- [Limitacoes conhecidas](RECOVERY_BACKLOG.md)

## Licenca

[GPL-2.0](LICENSE).
