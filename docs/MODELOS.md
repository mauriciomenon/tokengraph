# Modelos: datas de entrada, saida e aliases

Registro historico. As paginas dos fornecedores costumam apagar essas informacoes depois; aqui fica a copia usada pelas regras do TokenGraph.

## DeepSeek (API oficial)

Fonte: <https://api-docs.deepseek.com/updates/>, consultada em 2026-10-07.

| Data | Evento |
| --- | --- |
| 2024-05-17 | `deepseek-chat` aponta para DeepSeek-V2-0517. |
| 2024-06-14 | `deepseek-coder` aponta para DeepSeek-Coder-V2-0614. |
| 2024-06-28 | `deepseek-chat` aponta para DeepSeek-V2-0628. |
| 2024-07-24 | `deepseek-coder` aponta para DeepSeek-Coder-V2-0724. |
| 2024-09-05 | `deepseek-chat` e `deepseek-coder` passam a DeepSeek V2.5 (fusao de V2 Chat e Coder V2). |
| 2024-12-10 | `deepseek-chat` aponta para DeepSeek-V2.5-1210. |
| 2024-12-26 | `deepseek-chat` aponta para DeepSeek-V3. |
| 2025-01-20 | `deepseek-reasoner` lancado como DeepSeek-R1. |
| 2025-03-24 | `deepseek-chat` aponta para DeepSeek-V3-0324. |
| 2025-05-28 | `deepseek-reasoner` aponta para DeepSeek-R1-0528. |
| 2025-08-21 | `deepseek-chat`/`deepseek-reasoner` apontam para V3.1 (sem e com thinking). |
| 2025-09-22 | Idem para V3.1-Terminus. |
| 2025-09-29 | Idem para V3.2-Exp. |
| 2025-12-01 | Idem para V3.2; `deepseek-v3.2-speciale` disponivel ate 2025-12-15. |
| 2026-04-24 | Lancamento V4: `deepseek-v4-pro` e `deepseek-v4-flash`. `deepseek-chat`/`deepseek-reasoner` apontam para `deepseek-v4-flash` (sem e com thinking) e saem em 2026-07-24. |
| 2026-07-31 | `deepseek-v4-flash` sai do beta (versao oficial). |
| 2026-08-13 | `deepseek-v4-pro` GA, esforco de thinking low/high/max; preco pico/fora de pico desde 2026-08-16. |
| 2026-08-21 | `deepseek-v4-flash-vision-exp` (experimental multimodal). |
| 2026-09-10 | DeepSeek-V4.1-Flash. Alias `deepseek-flash` aponta para V4.1 Flash. V4 Flash e V4 Flash Vision Exp aposentados; `deepseek-v4-flash` e `deepseek-v4-flash-vision-exp` roteados temporariamente para V4.1 Flash. V4 Pro continua apos 2026-09-14. |

### Regra no TokenGraph

- `deepseek-flash` (qualquer rota) e `deepseek-v4-flash*` na API oficial: antes de 2026-09-10T00:00Z = `deepseek-v4.0-flash`; a partir dai = `deepseek-v4.1-flash`. A publicacao da o dia, nao a hora.
- Nome com versao explicita (`deepseek-v4.1-flash`, builds `-0731`/`-0813`) vale como declarado. `deepseek-v4-flash` fora da API oficial (ex.: opencode-go) fica V4.0.
- O `model` original fica no SQLite; a versao resolvida vai em `resolved_model`, com `model_resolution_basis` e `model_resolution_evidence`.

## Primeiro e ultimo uso local

Datas (UTC) em que cada modelo aparece no historico SQLite desta maquina, pelo nome gravado pela ferramenta. Ajuda a datar trocas de alias quando o fornecedor nao publica. Gerado em 2026-10-07.

| Modelo | Primeiro | Ultimo | Ferramentas |
| --- | --- | --- | --- |
| `gpt-5-codex` | 2025-09-16 | 2025-09-29 | codex |
| `gpt-5` | 2025-09-29 | 2025-11-10 | codex |
| `gpt-5.1-codex` | 2025-11-17 | 2025-11-17 | codex |
| `gpt-5.1-codex-max` | 2025-11-21 | 2026-02-13 | codex |
| `coder-model` | 2026-02-07 | 2026-04-08 | qwen |
| `gpt-5.3-codex` | 2026-02-07 | 2026-04-16 | codex |
| `gpt-5.2` | 2026-02-09 | 2026-02-09 | codex |
| `gpt-5.2-codex` | 2026-02-09 | 2026-04-11 | codex |
| `qwen3-coder-plus` | 2026-02-23 | 2026-03-13 | qwen |
| `gpt-5.4` | 2026-03-06 | 2026-09-02 | codex,copilot |
| `gpt-5.3-codex-spark` | 2026-03-07 | 2026-07-12 | codex |
| `glm-4.7` | 2026-03-10 | 2026-09-26 | hermes,ccMirror |
| `nemotron-3-super-free` | 2026-04-07 | 2026-05-10 | opencode |
| `glm-5.1` | 2026-04-07 | 2026-08-20 | opencode,pi,qwen |
| `claude-sonnet-4.6` | 2026-04-10 | 2026-04-11 | copilot |
| `gpt-5.4-mini` | 2026-04-11 | 2026-07-05 | codex |
| `minimax-m2.5-free` | 2026-04-12 | 2026-04-12 | opencode |
| `gpt-5.5` | 2026-04-24 | 2026-09-14 | codex |
| `gemini-3.1-flash-lite` | 2026-05-10 | 2026-05-10 | opencode |
| `openrouter/free` | 2026-05-10 | 2026-06-26 | opencode,pi |
| `accounts/fireworks/models/glm-5p1` | 2026-05-10 | 2026-05-10 | opencode |
| `qwen3.5-plus` | 2026-05-21 | 2026-08-20 | pi,qwen |
| `zai-glm-4.7` | 2026-06-04 | 2026-06-04 | opencode |
| `minimaxai/minimax-m2.7` | 2026-06-04 | 2026-06-04 | opencode |
| `grok-4.20-0309-reasoning` | 2026-06-04 | 2026-06-20 | pi |
| `mimo-auto` | 2026-06-10 | 2026-07-09 | mimo |
| `composer-2.5-fast` | 2026-06-12 | 2026-09-27 | cursor |
| `auto` | 2026-06-19 | 2026-10-05 | cursor |
| `glm-5.2` | 2026-06-21 | 2026-08-26 | opencode,pi,hermes,zcode |
| `zai-org/glm-5.2` | 2026-06-21 | 2026-06-21 | opencode |
| `z-ai/glm-5.1` | 2026-06-21 | 2026-06-21 | opencode,pi |
| `cohere/north-mini-code:free` | 2026-06-21 | 2026-06-21 | pi |
| `moonshotai/kimi-k2.7-code` | 2026-06-21 | 2026-06-21 | pi |
| `nvidia/nemotron-3-ultra-550b-a55b:free` | 2026-06-21 | 2026-08-20 | opencode,pi |
| `glm-5-turbo` | 2026-06-21 | 2026-07-16 | opencode,hermes |
| `claude-4.6-sonnet-medium` | 2026-06-24 | 2026-06-24 | cursor |
| `big-pickle` | 2026-06-24 | 2026-09-26 | opencode |
| `stepfun/step-3.7-flash:free` | 2026-06-24 | 2026-06-24 | hermes |
| `{"id":"big-pickle","providerid":"opencode","variant":"default"}` | 2026-06-26 | 2026-06-26 | opencode |
| `gemma-4-31b-it` | 2026-06-26 | 2026-06-26 | pi |
| `{"id":"nvidia/nemotron-3-ultra-550b-a55b:free","providerid":"openrouter","variant":"high"}` | 2026-06-27 | 2026-06-27 | opencode |
| `gemma-4-26b-a4b-it` | 2026-06-30 | 2026-07-12 | pi |
| `nemotron-3-ultra-free` | 2026-06-30 | 2026-06-30 | opencode |
| `minimax-m3` | 2026-07-02 | 2026-10-06 | opencode,omp |
| `grok-4.3` | 2026-07-04 | 2026-07-04 | hermes |
| `swe-1-6-slow` | 2026-07-06 | 2026-07-09 | devin |
| `kimi-k2.7-code` | 2026-07-07 | 2026-07-08 | opencode |
| `claude-opus-4-8-thinking-high` | 2026-07-08 | 2026-07-31 | cursor |
| `grok-4.5-fast-xhigh` | 2026-07-08 | 2026-07-10 | cursor |
| `gpt-5.6-sol` | 2026-07-10 | 2026-09-03 | codex |
| `gpt-5.6-terra` | 2026-07-11 | 2026-09-26 | codex |
| `hy3-free` | 2026-07-12 | 2026-07-17 | opencode |
| `z-ai/glm-5.2` | 2026-07-12 | 2026-07-16 | pi |
| `cursor-grok-4.5-high-fast` | 2026-07-14 | 2026-07-14 | cursor |
| `codex-auto-review` | 2026-07-14 | 2026-09-07 | codex |
| `gpt-5.6-luna` | 2026-07-15 | 2026-09-15 | codex,copilot |
| `gemini-3.5-flash` | 2026-07-15 | 2026-07-15 | pi |
| `tencent/hy3:free` | 2026-07-15 | 2026-07-16 | pi |
| `deepseek-v4-pro` | 2026-07-16 | 2026-10-06 | pi,omp |
| `deepseek-v4-flash` | 2026-07-20 | 2026-10-06 | omp,hermes |
| `grok-build-0.1` | 2026-07-20 | 2026-07-27 | hermes |
| `cursor-grok-4.5-medium` | 2026-07-29 | 2026-08-13 | cursor |
| `gpt-5.3-codex-high` | 2026-07-30 | 2026-07-30 | cursor |
| `kimi-k3-high` | 2026-07-31 | 2026-07-31 | cursor |
| `kimi-k3-max` | 2026-07-31 | 2026-09-05 | cursor |
| `cursor-grok-4.5-high` | 2026-08-02 | 2026-10-06 | cursor |
| `claude-opus-5-thinking-high` | 2026-08-02 | 2026-09-26 | cursor |
| `cursor-grok-4.5-medium-fast` | 2026-08-12 | 2026-08-12 | cursor |
| `cursor-grok-4.6-xhigh` | 2026-08-12 | 2026-09-27 | cursor |
| `gemma4:31b` | 2026-08-17 | 2026-08-17 | opencode |
| `gpt-oss:120b` | 2026-08-17 | 2026-08-17 | opencode |
| `gpt-oss:20b` | 2026-08-17 | 2026-08-17 | opencode |
| `nemotron-3-nano:30b` | 2026-08-17 | 2026-08-17 | opencode |
| `nemotron-3-super` | 2026-08-17 | 2026-08-17 | opencode |
| `nemotron-3-ultra` | 2026-08-17 | 2026-08-17 | opencode |
| `cursor-grok-4.6-high` | 2026-08-20 | 2026-10-06 | cursor |
| `glm-5.3` | 2026-08-20 | 2026-10-06 | pi,hermes,qwen,zcode,opencodex |
| `zai/glm-5.3` | 2026-08-21 | 2026-10-06 | pi,omp |
| `cursor-grok-4.5-low` | 2026-08-21 | 2026-08-24 | cursor |
| `cursor-grok-4.6-high-fast` | 2026-08-23 | 2026-09-06 | cursor |
| `claude-sonnet-4-6` | 2026-08-25 | 2026-10-05 | claude |
| `opencode-go/glm-5.3` | 2026-08-27 | 2026-08-27 | omp |
| `grok-4.6` | 2026-08-27 | 2026-09-15 | grok,opencodex |
| `xai/grok-4.6` | 2026-08-27 | 2026-08-27 | pi |
| `cursor/auto` | 2026-08-28 | 2026-08-28 | omp |
| `cursor-grok-4.6-fast` | 2026-08-28 | 2026-09-04 | omp |
| `cursor-grok-4.6-medium-fast` | 2026-08-28 | 2026-09-04 | cursor |
| `cursor-grok-4.6-medium` | 2026-08-29 | 2026-10-06 | cursor |
| `claude-4.5-sonnet` | 2026-08-30 | 2026-08-30 | cursor |
| `composer-2.5` | 2026-09-01 | 2026-09-01 | cursor |
| `gemini-3.1-pro` | 2026-09-01 | 2026-09-01 | cursor |
| `glm-5.3-flash` | 2026-09-03 | 2026-10-04 | pi,omp,hermes,zcode |
| `gpt-6-astra` | 2026-09-05 | 2026-09-26 | codex |
| `deepseek-ai/deepseek-v4-pro-0813` | 2026-09-08 | 2026-09-09 | omp |
| `muse-spark-1.3-contributor-free` | 2026-09-08 | 2026-09-08 | omp |
| `muse-spark-1.3-contributor` | 2026-09-09 | 2026-09-09 | omp |
| `swe-2-high` | 2026-09-11 | 2026-10-06 | devin |
| `compactor (luna)` | 2026-09-11 | 2026-10-06 | devin |
| `claude-opus-5-high` | 2026-09-11 | 2026-09-29 | omp,devin |
| `gpt-5.6 luna medium thinking` | 2026-09-15 | 2026-09-16 | devin |
| `moonshotai.kimi-k2.5` | 2026-09-15 | 2026-10-06 | bito |
| `mai-code-1.1-flash` | 2026-09-15 | 2026-09-15 | copilot |
| `hy4-preview` | 2026-09-16 | 2026-10-01 | omp,zcode |
| `deepseek-flash` | 2026-09-16 | 2026-10-04 | dsh,zcode |
| `claude-fable-5-1-medium` | 2026-09-16 | 2026-09-16 | devin |
| `swe-2-medium` | 2026-09-16 | 2026-09-16 | devin |
| `qwen3.8-max` | 2026-09-16 | 2026-09-24 | opencode,zcode |
| `mimo-pro` | 2026-09-18 | 2026-09-27 | mimo |
| `grok-bot-default` | 2026-09-18 | 2026-09-18 | cursor |
| `summarizer` | 2026-09-19 | 2026-10-05 | devin |
| `gpt-6-luna` | 2026-09-23 | 2026-09-27 | codex,copilot |
| `grok-4.7` | 2026-09-23 | 2026-10-06 | grok |
| `~typesafe/jev-latest` | 2026-09-23 | 2026-10-01 | omp |
| `swe-2-max` | 2026-09-23 | 2026-09-24 | devin |
| `gpt-6-sol` | 2026-09-24 | 2026-09-29 | codex |
| `gemini-3-8-flash-medium` | 2026-09-24 | 2026-09-24 | devin |
| `claude-opus-5-5-medium` | 2026-09-25 | 2026-09-25 | devin |
| `glm-5.3-flashx` | 2026-09-26 | 2026-09-26 | hermes |
| `cursor-grok-4.6` | 2026-09-26 | 2026-09-27 | omp |
| `claude-4.6-opus-high-thinking` | 2026-09-26 | 2026-09-26 | cursor |
| `mimo-v2.6-pro` | 2026-09-27 | 2026-09-27 | mimo |
| `gemini-3.8-flash` | 2026-09-29 | 2026-09-29 | opencode |
| `grok-4.7-high` | 2026-09-29 | 2026-10-02 | cursor |
| `moonshotai/kimi-k3` | 2026-09-29 | 2026-09-29 | pi |
| `deepseek-v4.1-flash` | 2026-09-29 | 2026-10-05 | pi,zcode |
| `claude-sonnet-5` | 2026-10-01 | 2026-10-01 | claude |
| `claude-sonnet-5-5` | 2026-10-01 | 2026-10-06 | claude |
| `swe-2` | 2026-10-02 | 2026-10-06 | omp |
| `gpt-6.1-sol` | 2026-10-02 | 2026-10-06 | codex |
| `omen-alpha` | 2026-10-04 | 2026-10-06 | hermes |
| `gemini 3.8 flash (high)` | 2026-10-04 | 2026-10-04 | agy |
| `claude-opus-5-5` | 2026-10-04 | 2026-10-06 | claude |
| `grok-4.7-high-fast` | 2026-10-05 | 2026-10-05 | cursor |
| `minimax-m3.1-flash-preview` | 2026-10-05 | 2026-10-05 | minimax |
| `grok-4.7-medium` | 2026-10-06 | 2026-10-06 | cursor |
