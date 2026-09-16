# Validacao 0.30

16/09/2026. TokenGraph 0.30.0, build 21, branch dev. macOS 27 beta arm64, UID 501.

## Solicitacao original

O Devin (CLI e as duas GUIs, Devin.app e Devin - Next.app) nao aparecia no relatorio. Rever o mecanismo, explicar quando a deteccao roda e corrigir o problema. Auditoria anterior read-only concluida antes do round.

## Diagnostico

- Deteccao de programas roda na abertura do app e no botao de Settings; sem timer e sem persistencia entre execucoes.
- O devin era detectado como instalado, mas os roots de dados apontavam para `~/.devin`, pasta de configuracao de extensoes do fork, sem nenhum arquivo de uso. O leitor generico de JSONL nao encontrava nada e a ferramenta ficava sem eventos, invisivel no periodo.
- O uso real do CLI vive em `~/.local/share/devin/cli/sessions.db`, por mensagem do agente, no campo metrics do JSON de chat_message. As GUIs compartilham o mesmo motor e o mesmo banco; os state.vscdb delas guardam apenas estado de extensoes e autenticacao.
- `Devin - Next.app` nao constava da lista de aplicativos da deteccao.

## Entregue

- Roots do devin: sessions.db do CLI e state.vscdb de Devin e Devin - Next em Application Support. O antigo `~/.devin` deixou de ser root.
- DevinLoader dedicado: um evento por resposta do agente com metrics, data do created_at da mensagem, modelo da sessao via LEFT JOIN, linhas malformadas isoladas por json_valid e schema incompativel falhando alto. Cache de leitura e criacao entra no IN, na convencao de OMP/Pi e Claude. Banco em escrita lido por snapshot readonly.
- Deteccao: `Devin - Next.app` reconhecido como programa do devin.
- Testes: loader com banco ausente, cache somado ao IN com modelo da sessao, linha malformada e sessao removida preservando contadores, schema futuro com erro claro; roots reais e o novo aplicativo verificados na deteccao.
- Versao 0.30.0, build 21. Handoff atualizado com a secao Devin com uso real 0.30.

## Limites

- Sem leitura dos state.vscdb das GUIs como fonte de tokens: eles nao guardam uso.
- Deteccao continua sem verificacao periodica; instalar um programa com o app aberto exige reabrir ou usar o botao de Settings.
