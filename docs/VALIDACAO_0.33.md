# Validacao 0.33

16/09/2026. TokenGraph 0.33.0, build 24, branch dev. macOS 27 beta arm64, UID 501.

## Solicitacao original

Analise profunda da logica geral: disparos por acoes minimas, atualizacoes desnecessarias e falhas de uso. Adicionar ferramentas por pasta (pasta inicial como padrao, ou pasta indicada pelo usuario) validando igual a varredura. Tirar da sidebar as ferramentas nao instaladas que ficavam esmaecidas e leva-las para uma janela separada em Settings, com instaladas normais e suportadas-sem-instalacao esmaecidas.

## Disparos e atualizacoes corrigidos

- Titulo do painel gravava o settings.json a cada tecla: persistPanelLayout agora e debounced (400 ms) e o flush roda ao sair de cena, gravando so quando o layout mudou de verdade.
- Ligar uma ferramenta inseria-a nos paineis sem persistir o layout: a mudanca se perdia na sessao seguinte. Agora persiste.
- Painel cumulativo recalculava a serie densa a cada movimento do mouse (1,5 ms por 92 dias, medido no 0.29). denseCumulative passou a ser memoizado no UsageStore, com cache proprio invalidado junto dos demais.
- Varredura de programas rodava em toda recarga, inclusive automaticas. Agora roda na abertura, em recarga forcada, depois de mudar origens e no botao de Settings; recargas leves reutilizam a ultima deteccao.

## Origens adicionais

- CustomSource (ferramenta + caminho) persiste em AppSettings.
- Validacao igual a varredura: caminho existente, leitura permitida e contagem de arquivos reconhecidos pela ferramenta, com mensagem clara de falha.
- Pasta inicial do usuario como padrao no formulario; o usuario pode indicar qualquer pasta ou arquivo, incluindo ~/... .
- As raizes customizadas atravessam deteccao, leitura, stamps e reutilizacao de cache (UsageSources.stampRoots), entao mudar a pasta invalida o cache e entra nos totais.
- Adicionar ou remover origem dispara releitura imediata.

## Sidebar e janela de ferramentas

- Sidebar mostra somente ferramentas instaladas; a secao esmaecida "Outras ferramentas" saiu.
- Nova janela "Ferramentas" (menu Grafico e botao em Settings): lista todas as suportadas com instaladas normais e nao instaladas esmaecidas, os agentes sem integracao e o gerenciador de origens adicionais.
- Seletor de ferramentas do painel passa a usar instaladas mais as que tem historico ou uso reconhecido, sem a opcao de mostrar ferramentas sem suporte local.

## Testes

275 testes em 16 suites, incluindo origens (pasta valida, caminho inexistente, pasta vazia, ~, leitura pelo loader, propagacao para stamps e deteccao), selecionaveis, memoizacao do acumulado e debounce do layout.

## Artefatos de distribuicao

Scripts/package_app.sh passou a gerar, alem do app: TokenGraph-0.33.0.zip (app direto), TokenGraph-0.33.0.dmg (com atalho para Applications) e TokenGraph-0.33.0.dmg.zip. MAKE_ARCHIVES=0 desliga os arquivos quando so o bundle interessar. Verificado: CFBundleShortVersionString 0.33.0, CFBundleVersion 24, GitCommit 07816c7, assinatura ad-hoc valida no app, no zip e no conteudo do dmg, binario arm64.

## Limites

- A janela de ferramentas nao cria ferramentas novas: as origens precisam pertencer a uma ferramenta suportada.
- Agentes sem integracao continuam informativos, sem leitura de historico.
