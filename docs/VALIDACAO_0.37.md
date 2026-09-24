# Validacao 0.37

Rodada de 2026-09-24, logo apos a publicacao da 0.36 nos tres upstreams.
Escopo unico: agrupar variantes de esforco do mesmo modelo, a pedido do
usuario, usando os nomes reais do uso dele como referencia (Cursor com
grok-4.5/4.6 em low/medium/high/xhigh e combinacoes fast; Devin com
swe-2-high/swe-2-max; kimi-k3-max/kimi-k3-high).

## Regra

- normalizedModel ganhou a remocao iterativa de sufixos terminais de esforco
  em lista fechada: low, medium, high, xhigh, fast, slow, max, thinking,
  rapido. high-fast vira high e depois o modelo base; o nome nunca esvazia.
- Continuam sempre separados (regra do produto): flash, pro, mini, luna, sol,
  terra, astra, sonnet, opus, versoes distintas (swe-1-6 vs swe-2) e modelos
  de ferramentas diferentes (cursor-grok-4.5 vs grok-4.5 do CLI).

## Evidencias

- Suite: 296 testes em 20 suites, todos passando. Novos:
  modelBarsAgrupamVariantesDeEsforcoDoMesmoModelo (nomes reais do usuario;
  cursor-grok-4.5 soma low/high/medium-fast em 115; swe-2 soma high+max em
  39; kimi-k3 soma max+high em 10; claude-opus-5 absorve thinking-high) e
  modelBarsMantemModelosDistintosDaMesmaFamiliaSeparados (glm-5.3 e
  glm-5.3-flash, gpt-6-luna/sol/astra, claude-4.5-sonnet e swe-1-6 seguem
  separados).
- Validacao visual com dados reais: app de desenvolvimento aberto com o
  cache do usuario e janela capturada; os insights do heatmap passaram a
  mostrar "swe-2 (814.5M)" (high + max somados; antes eram linhas
  separadas), mantendo deepseek-v4-flash, gpt-6-sol e gpt-6-astra com os
  nomes de produto intactos. Consulta ao cache antes da mudanca listava as
  11 variantes grok do Cursor e as 4 do Devin separadas.
- Empacotamento apos o commit final (regra do 0.36): Info.plist com
  GitCommit igual ao hash publicado e smoke test aprovado.

## Limites

- Binarios entregues como artefatos locais na raiz do repo; nunca commitados
  (politica do usuario). Anexo como asset de release nas plataformas fica
  por conta de credencial de API (gh/glab proibidos).
