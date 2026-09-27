# Validacao 0.60.0 (build 55)

Rodada com tres mudancas pedidas pelo usuario: rotulo do seletor de linhas, padroes gravados em Configuracoes e indicadores em janela propria.

## O que mudou

- Rodape dos seletores Ferramentas e Modelos: o rotulo "Visível:" fica FORA da caixa selecionavel (estilo secundario) e a caixa mantem o formato com o numero. Nada de numero solto.
- Quantidade padrao: Ferramentas = 5, Modelos = 6; os valores ficam gravados nas preferencias e mudar no rodape grava na hora. Configuracoes ganhou a secao "Linhas visíveis na barra lateral" com steppers de 0 a 50 para os dois; em execucao a lista sempre se limita as linhas existentes no periodo.
- Os indicadores (tokens das ferramentas ligadas, fonte, ultima leitura, duracao, cache, proxima leitura, avisos e falha de leitura) sairam da barra lateral e estao na janela "Indicadores", aberta pelo menu Ajuda > Indicadores, com a mesma informacao.

## Verificacao

- 321 testes (23 suites) passando; defaults de decodificacao para settings antigos (5 e 6) cobertos em AggregationSettingsTests.
- SwiftLint sem violacao nova em relacao ao baseline.
- Validacao ao vivo na janela real do app 0.60: rodape com "Visível:" + caixa numerica nas duas secoes, secao Indicadores ausente da sidebar, menu Ajuda com o item Indicadores e janela com as mesmas linhas de indicadores.
- Empacotamento com smoke test de abertura e instalacao em /Applications.
