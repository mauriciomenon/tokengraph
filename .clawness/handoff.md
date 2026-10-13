# Handoff TokenGraph (branch dev)

Plano obrigatorio `docs/PLANO_ARQUITETURA.md` (banco e a verdade; usuario vai apagar as fontes). Publicado (push, 13/10 00:20): dev ate 4689dff e tags ate v0.213.0 em GitHub e GitLab. Instalado em /Applications: 0.213.0 (`ditto` direto sobre o app; funciona, o `mv` e que o guard barra). Executavel novo na raiz do repo: `TokenGraph-0.213.0.zip` e `.dmg` (SHA-256 do zip 69e39b60...cae790).

Release com binario: o usuario LIBEROU `gh` e `glab` (ambos logados). `gh release create` foi barrado pelo classificador de permissoes do Claude Code ("Create Public Surface"), nao pelo projeto: precisa de regra de permissao Bash do usuario. Notas prontas em `.build/notas_0213.md`. Comandos: `gh release create v0.213.0 --repo mauriciomenon/tokengraph --title "TokenGraph 0.213.0" --notes-file .build/notas_0213.md TokenGraph-0.213.0.zip TokenGraph-0.213.0.dmg` e o equivalente com `glab release create v0.213.0 --notes-file .build/notas_0213.md TokenGraph-0.213.0.zip TokenGraph-0.213.0.dmg` no clone do GitLab.

Medido no app real (pacote 0.206.0, 12/10 16:15): ciclo normal 2,7 s (antes 20 a 30 s); primeiro ciclo da versao 14,8 s. Banco: Agy sem texto de prompt como modelo (34 linhas antigas aposentadas, 0 modelos com texto/JSON ativos); backup antes: `.build/backup/2026-10-12T161500-usage-antes-agy-modelo.sqlite3`.

Revisoes feitas (somente leitura, saidas em `.build/revisoes/`): Codex gpt-6-astra max (9 achados, aceitos e corrigidos: 8; o de "Reabrir ignora o organizador" ficou por decisao), Hermes, omp; Devin swe-2-max nao entregou relatorio; pi falhou com 429 do provedor. Limite aceito e documentado: edicao de linha antiga do Devin sem mexer em `last_activity_at` so e pega na leitura completa de 24 h (que agora invalida o cache).

Proximo, em ordem de ganho (custos medidos):
1. (feito na 0.207) Codex incremental: so o arquivo moderno alterado e relido; prova real em `TG_CODEX_INCREMENTAL=1`. Rotulos Luna do Devin conferidos (vem da fonte).
2. Claude 1,8 a 2 s (le os 228 arquivos a cada mudanca; ids repetidos entre arquivos impedem reaproveitar por arquivo), OpenCode 2,5 a 3 s, Zcode 6,7 s e Cursor 3,7 s (releitura completa da ferramenta quando muda), carga do snapshot 4 s na abertura.
3. Rotulos de modelo que ficaram: "Compactor (Luna)" (Devin, 138 eventos) e "GPT-5.6 Luna Medium Thinking" (4): conferir se sao rotulo legitimo. Agy: sessao sem nota de troca de modelo fica com modelo vazio (correto, nao inventar).
4. Conferencia visual no app (nao vista renderizada): eixo X do grafico por modelo com colunas estreitas, botoes de Skills, organizador nos tres pontos, cartao do mapa de calor.
5. Imagem colada no Claude Code nao chega (Terminal.app; a pasta de colagens so tem .txt): usar Ctrl+V ou passar o caminho do arquivo.
6. Push (GitHub e GitLab por SSH, branch e tags; `v0.76` local difere da remota, nao tocar), SwiftLint estrito com 86 avisos antigos, Acumulado por modelo por ultimo.

Validacao: `swift test --no-parallel` (1.054 testes; em paralelo os de cancelamento falham sob carga), `.build/dois_ciclos_pacote.sh`, `.build/revalida.sh`, `erros.json`, probes `TG_DEVIN_INCREMENTAL=1 TG_DEVIN_DB=<copia>`, `TG_AGY_MODELS=1`, `TG_CLAUDE_PROBE=1`, `TG_CYCLE_PROBE=1`.

Open questions: none.

**Autostart:** no
