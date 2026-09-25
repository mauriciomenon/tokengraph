# Validacao 0.44

Data: 2026-09-25. Build 0.44.0 (36).

## O que foi verificado

- 308 testes em 21 suites (Swift Testing, DEVELOPER_DIR do Xcode-beta): suite
  completa passando, incluindo o novo teste da redundancia da janela recente
  dos insights (semana repete, periodo de 60 dias diverge).
- Cursor recuperado de ponta a ponta na maquina real: apos a 0.44, a varredura
  das 23:01 UTC gravou `failedTools` vazio e cursor com 2.302 eventos, o ultimo
  exatamente o evento forcado pelo usuario as 22:36:17Z, sem aviso de
  preservacao. Antes: falha repetida desde as 18:39 com ultimo evento de ontem
  14:30 local.
- Diagnostico do proxy confirmado por fora e por dentro: `scutil --proxy`
  mostra WPAD/PAC ativo (`http://wpad/wpad.dat`) e o host `wpad` nao resolve
  (falha em ~5 s); fetch direto do endpoint de exportacao retorna 200 com CSV
  de 280 KB em ~2 s; o log unificado mostra o cancelamento -999 as 18:42:17.8,
  30,8 s apos o inicio da varredura das 18:41:47, e erros de PAC -1001 na
  mesma janela.
- Insights do heatmap: em periodo de 1 semana a janela recente
  (min(30, 7) = 7 dias) cobre o periodo inteiro e as secoes "Mais usados" e
  "Uso recente (7 dias)" exibiam listas identicas (confirmado no print do
  usuario: mesmas 4 linhas com os mesmos valores). `recentIsRedundant` agora
  esconde a segunda secao nesses casos.
- Borda de cabelo nos paineis: overlay `strokeBorder(theme.cardBorder,
  lineWidth: 1)` sobre o card completo; cor por tema (separador do sistema,
  branco 14% nos escuros, preto 10% nos claros). Empacotamento com smoke test
  de abertura e instalacao em /Applications concluidos.

## Limites

- O caminho de fallback do cursor (rede que exige proxy) nao e exercitavel
  nesta maquina; garantido por desenho (sessao do sistema apos a direta) e
  revisao, nao por execucao.
- A borda nao foi verificada por captura de tela (permissao de gravacao de
  tela nao solicitada); o app reaberto com a mudanca esta disponivel para
  inspecao direta do usuario.
