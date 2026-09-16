# Validacao 0.34

16/09/2026. TokenGraph 0.34.0, build 25, branch dev. macOS 27 beta arm64, UID 501.

## Solicitacao original

O app entregue na 0.33 nao abria: falha de abertura em /Applications, sem que o empacotamento tivesse testado isso. Corrigir a causa, impedir a repeticao e passar a verificar a abertura.

## Causa

- Relatorio de falha: EXC_BREAKPOINT em `Dictionary(uniqueKeysWithValues:)` na linha 209 de SidebarView, na primeira renderizacao.
- O cache real estava corrompido: 37 status, todos com a ferramenta omp e zero eventos. Uma lista com chave repetida derruba a construcao do dicionario.
- Origem da corrupcao: um teste deste round chamava UsageRefresh.run com o `save` padrao, que grava no cache real do usuario. Era a mesma violacao de regra ja corrigida no teste, mas o dano ja estava no disco.

## Entregue

- Teste nao toca mais em dado do usuario: store criado com preferencias injetadas neutraliza leitura e escrita do cache (refreshIO.save e loadCache), com `persistsUserData` exposto para verificacao. Um teste dedicado compara a data de modificacao do cache real antes e depois de uma recarga completa.
- Dado corrompido nao derruba a interface: `uniqueByTool()` sanitiza a lista de status ao carregar e ao recarregar; a sidebar e o heatmap nao usam mais construcao que estoura com chave repetida (o heatmap soma buckets que caiam no mesmo dia civil).
- Autorecuperacao: cache com status repetido dispara releitura completa uma vez e e regravado. Verificado no app real: o arquivo de 845 bytes com 37 status repetidos virou 16,6 MB com 37 status unicos e 254.054 eventos em 12 ferramentas, incluindo 13.756 do Devin.
- Diagnostico: falha de fontes, falha ao gravar cache e status repetido passam a registrar em log do sistema, em vez de so aparecer na janela.
- Processo: Scripts/package_app.sh executa teste de abertura depois de empacotar. Copia o bundle para um diretorio temporario, abre, confirma que continua vivo por 12 segundos e que nenhum relatorio de falha novo apareceu; reprova o empacotamento caso contrario. SMOKE_TEST=0 desliga.

## Verificacao

- 279 testes em 17 suites.
- Artefatos 0.34.0 gerados, com smoke test aprovado no empacotamento e abertura confirmada em /Applications.
- Binario do DMG identico, por hash, ao que abriu; assinatura ad-hoc validada no bundle, no zip e no conteudo do dmg.

## Limites

- O smoke test confirma abertura e permanencia, nao a correcao visual de cada painel.
- Releitura completa apos cache corrompido e lenta (Codex reparseia todos os arquivos); acontece uma vez.
