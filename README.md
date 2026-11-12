# TokenGraph

TokenGraph acompanha o consumo de tokens de assistentes de programacao no macOS. Compare ferramentas e modelos, consulte os totais de entrada e saida e visualize como o uso varia ao longo do tempo.

O aplicativo le os historicos das ferramentas instaladas e consulta os dados de uso do Cursor com a autenticacao existente no computador. A interface esta em portugues do Brasil.

## Recursos

- Graficos de linhas, barras, empilhados e consumo acumulado, por ferramenta e por modelo.
- Skills: chamadas de skill por skill, ferramenta e modelo em 17 ferramentas (Codex, Claude Code, Cursor, Cursor Agent, Devin, Mimo, Zcode, Hermes, omp, pi, Grok, MiniMax, OpenCode, Copilot, DSH, Antigravity, Qoder); nos paineis por ferramenta e por modelo, um seletor mostra as skills da ferramenta ou do modelo escolhido em ordem decrescente. Skills carregadas inteiras no inicio da sessao (hook do Claude Code e do Qoder, prompt de sistema do pi) contam uma vez por sessao, e a mesma skill com e sem o prefixo do plugin aparece numa linha so. Ajustes > Deteccao tem a Leitura completa de skills, que abre tambem o rollout do Zcode e as transcricoes do Cursor.
- Modelos mais utilizados: uma barra por bloco de tempo (4 h, dia, semana, 2 ou 4 semanas, conforme o periodo) com o modelo mais usado nele e o nome acima da barra.
- Mapa de calor para identificar dias e horarios de maior uso.
- Filtros por ferramenta, modelo e periodo, com totais IN, OUT e TOTAL.
- Origem do uso: separa uso direto, automacao (Cursor Automation e Cloud Agent, Claude SDK, Codex exec, Grok headless) e pedidos que passaram por proxy local (OpenCodex, claude-tap, VibeProxy, Claude Code Router, ProxyPal), com filtro na barra lateral e graficos empilhados por origem.
- Paineis configuraveis e exportacao de graficos: um painel por vez ou todos de uma vez (menu Grafico), com e sem tema e, se quiser, em todos os temas.
- Atualizacao automatica a cada hora (ajustavel ou desligavel nas Configuracoes).
- Indicadores de fontes disponiveis.
- Registro de erros no titulo da janela: lista os erros de leitura e as variacoes suspeitas de total apontadas pela conferencia do banco, com Copiar tudo, Exportar para arquivo de texto e Marcar como conferido.

## Compilar e executar

Requer macOS 14 ou superior e Xcode com Swift 6.2 ou superior. A compilacao foi validada em Macs com Apple Silicon.

Na raiz do repositorio:

```bash
SIGNING_MODE=adhoc Scripts/package_app.sh release
```

Por padrao o pacote e universal (Apple Silicon e Intel). Para gerar so a arquitetura desta maquina, use `ARCHES="$(uname -m)"`.

```bash
open TokenGraph.app
```

O script gera `TokenGraph.app` na raiz do repositorio. Se houver mais de uma instalacao do Xcode, defina `DEVELOPER_DIR` com o caminho da versao desejada.

### Abrir um pacote recebido

O pacote e assinado sem Developer ID e nao e notarizado. Na primeira abertura o macOS bloqueia o app: abra Ajustes do Sistema > Privacidade e Seguranca e clique em "Abrir Mesmo Assim". Pelo Terminal, o mesmo efeito:

```bash
xattr -dr com.apple.quarantine /Applications/TokenGraph.app
```

Na primeira abertura o app procura historicos na pasta pessoal, inclusive Mesa, Documentos e Downloads; o macOS pede permissao uma vez para cada uma. Negar nao impede o uso: as pastas padrao das ferramentas continuam lidas.

## Locais dos arquivos

| Arquivo | Conteudo |
| --- | --- |
| `~/Library/Application Support/TokenGraph/settings.json` | Preferencias de interface, ferramentas e paineis. |
| `~/Library/Application Support/TokenGraph/usage.sqlite3` | Historico de consumo e metadados, indice das fontes e registro das migracoes. |
| `~/Library/Application Support/TokenGraph/erros.json` | Registro circular dos ultimos 300 erros. |
| `~/.tokengraph/usage-backup.sqlite3` | Backup consistente do historico, atualizado quando ausente ou com pelo menos 24 h. Roda em segundo plano depois de o app ficar 10 min aberto, separado da atualizacao dos dados. |
| `~/.tokengraph/usage-backup-semana-*.sqlite3.lzfse` e `...-antes-perda-*.sqlite3.lzfse` | Copias comprimidas: as 8 ultimas semanais e as 4 ultimas feitas antes de uma perda detectada. Restaurar: `compression_tool -decode -a lzfse -i <copia>.lzfse -o usage.sqlite3`. |
| `usage-cache.plist` e `usage-cache.json` nos diretorios atuais e antigos | Fontes legadas preservadas; seus registros sao incorporados ao SQLite. |

`settings.json` e `procura.json` comecam com um campo `_aviso`: editar a mao pode impedir o app de abrir; para voltar ao padrao, feche o app e apague o arquivo.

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
- [Limitacoes conhecidas](RECOVERY_BACKLOG.md)

## Licenca

[GPL-2.0](LICENSE).
