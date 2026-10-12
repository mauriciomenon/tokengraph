# Handoff TokenGraph (branch dev)

Plano obrigatorio `docs/PLANO_ARQUITETURA.md` (banco e a verdade; usuario vai apagar as fontes). Ultima release publicada (push): 0.203.0. Na dev, SEM push: 0.204.0 (instalada em /Applications) e 0.205.0 (build 257, commit 693ba5d, tag local `v0.205.0`, pacote `TokenGraph.app` na raiz do repo, NAO instalada).

Medido no app real (pacote 0.205.0, 12/10 15:30): regime normal = recarga de 5,5 s (antes 20 a 30 s). Primeiro ciclo da versao nova 21,5 s, uma vez (Devin cria as marcas).

Feito em 12/10: Devin incremental por sessao (18,6 s -> 0,37 s, identico); alerta de auditoria com canal proprio; Skills por chamada e por ferramenta na barra Adicionar; seta para baixo e organizador (tres pontos do painel: Configuracoes, por forma, por dados); nunca dois paineis do mesmo tipo (tambem no seletor Tipo); "Excluir este painel"; Claude em paralelo (1,7 s); tags v0.159.0 a v0.202.0 publicadas; zip das fontes do Claude em `.build/backup/`. Suite 1.040 testes (rodar `swift test --no-parallel`: em paralelo, com a maquina carregada, os testes de cancelamento de recarga falham por tempo).

Instalar a 0.205.0 (o guard barra o `mv` em /Applications; a linha de liberacao em `plugins/synced/.../hooks/allowlist.conf` NAO entrou): o usuario roda `! mv /Applications/TokenGraph.app ~/.Trash/TokenGraph-0.204.0.app && ditto ~/git/tokengrafos/TokenGraph.app /Applications/TokenGraph.app`.

Pendente, em ordem de ganho (custos medidos no app):
1. Gravacao 3 a 9 s: no primeiro ciclo ~32 mil eventos fora do reaproveitamento (`Gravacao: 210253 de 242735`); no segundo 6 mil. Entender o que impede o reaproveitamento (eventos com relacao de substituicao: Codex ~26 mil, Devin).
2. Codex 8 s sempre que um arquivo moderno muda: trava `canReuseModern` em `CodexLoader.loadFiles` (todos os modernos sao relidos) porque o cache guarda os trechos DEPOIS da deduplicacao entre arquivos. Liberar so com prova de equivalencia nos dados reais (sonda `TG_LOADER_BASELINE=codex`, completo 44 s).
3. OpenCode 2,5 s, historico para reconciliar 2 s, carga do snapshot 4 s na abertura, Zcode 6,7 s e Cursor 3,7 s (completos), Claude 1,7 s (maior arquivo 54 MB).
4. FEITO (commits 5abd42c, cb1e5cc, ainda sem versao nem instalacao): Agy gravava texto de prompt como modelo (34 eventos de 12/10) porque `modeloDaNota` pegava o primeiro " to " de qualquer mensagem que citasse os marcadores; agora so vale o ultimo bloco `<USER_SETTINGS_CHANGE>` com a frase exata, e as 34 linhas antigas saem por `supersededLegacyFingerprints` (conferido no banco real: 34 identidades casam com 34 linhas). OpenCode: modelo em objeto vale pelo `id`. Trava geral `ModelNameCheck` em `TokenEvent.init` (quebra de linha, JSON, >8 palavras, >100 caracteres) com log so do tamanho. Cartao do mapa de calor corta nome comprido. Para ver o efeito no banco real e preciso empacotar, instalar e deixar uma recarga rodar.
4b. REVISOES em andamento (12/10 15:49, somente leitura, saidas em `.build/revisoes/`): codex `gpt-6-astra` esforco max, devin `swe-2-max`, hermes, pi, omp. Prompt em `.build/revisao_prompt.md` (escopo `git diff 4917d27..HEAD`). Falta FILTRAR os achados (conferir cada um no codigo antes de aceitar) e corrigir os validos. Outros nomes de modelo suspeitos no banco que ficaram: "Compactor (Luna)" (Devin, 138 eventos, papel auxiliar) e "GPT-5.6 Luna Medium Thinking" (4); conferir se sao rotulo legitimo.
5. Auditoria: salto de tokens com eventos crescendo junto (Agy 56 -> 90 eventos, 63%) vira alerta falso. So alertar se a media de tokens por evento saltar, ou se os eventos nao crescerem.
6. Conferencia visual no app: eixo X do grafico por modelo com colunas estreitas; botoes de Skills e o organizador (nao vistos renderizados).
7. SwiftLint estrito: 86 avisos antigos. Acumulado por modelo (novo ChartKind) por ultimo. Push (GitHub e GitLab, branch e tags) sem pedido ainda; `v0.76` local difere da remota, nao tocar.

Validacao: `swift test --no-parallel`, `.build/dois_ciclos_pacote.sh` (abre o pacote duas vezes), `.build/revalida.sh`, `erros.json`, probes `TG_DEVIN_INCREMENTAL=1 TG_DEVIN_DB=<copia>` / `TG_CYCLE_PROBE=1`.

Open questions: none.

**Autostart:** no
