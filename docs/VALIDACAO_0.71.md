# Validacao 0.71.0 (build 69)

Rodada disparada pelo usuario: o MiMo desktop "foi usado bastante" e a fonte existe — `~/.local/share/mimocode/mimocode.db` (eu havia procurado no lugar errado, o Application Support do Electron, e declarado sem fonte legivel).

## O que foi implementado

- MimoLoader: le o banco do MiMoCode com copia consistente (mesma politica do Devin, banco vivo em WAL). Cada registro `step-finish` da tabela `part` vira um evento: IN = input + cache de leitura + cache de gravacao; OUT = output + raciocinio; modelo efetivo pela ultima mensagem de usuario da mesma sessao anterior ao passo (regra por-registro da 0.43); passos sem consumo positivo ficam de fora.
- Registro: raiz de dados `~/.local/share/mimocode` para o mimo (as raizes antigas seguem para deteccao), extensao db aceita apenas para `mimocode.db` na raiz; o -wal entra no stamp do banco.
- A janela Ferramentas e a sidebar passam a listar o MiMo com consumo; `mimo-pro` entra nos graficos de modelo e na secao Modelos.

## Verificacao

- 329 testes (24 suites) passando; novos MimoLoaderTests com fixture do banco: passo com cache no IN e raciocinio no OUT, troca de modelo no meio da sessao (mimo-pro -> mimo-flash pela mensagem do usuario), passo zerado descartado, banco ausente e schema incompativel falhando alto.
- Verificado com dado real do usuario: 550 eventos, 76,8M tokens (58,5M em setembro); Mimo em primeiro na sidebar por uso do periodo; modelo mimo-pro presente nos graficos e na secao Modelos. Captura da janela real anexada a sessao.
- SwiftLint sem violacao nova (refactors: collect() no UsageLoaders e acceptsChatTranscript no UsageSources para manter complexidade).
- Empacotamento com smoke test de abertura e instalacao em /Applications (0.71.0 b69).
