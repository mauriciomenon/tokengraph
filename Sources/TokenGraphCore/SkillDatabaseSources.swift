import Foundation

extension SkillUsageLoader {
    static func sources() -> [DatabaseSource] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return [
            zcodeSource(home: home),
            devinSource(home: home),
            codexSource(home: home),
            hermesSource(home: home),
            mimocodeSource(home: home),
            opencodeSource(home: home),
            cursorSource(home: home),
            cursorAgentSource(home: home)
        ]
    }

    static func zcodeSource(home: URL) -> DatabaseSource {
        DatabaseSource(
            id: "zcode", tool: "zcode",
            databases: [home.appendingPathComponent(".zcode/cli/db/db.sqlite")],
            query: """
                SELECT
                p.time_created AS created_at,
                json_extract(p.data, '$.state.input.skill') AS skill_name,
                COALESCE(json_extract(p.data, '$.callID'), p.id) AS dedupe,
                COALESCE(
                (SELECT json_extract(ma.data, '$.modelId')
                FROM message ma
                WHERE ma.session_id = p.session_id
                AND json_extract(ma.data, '$.modelId') IS NOT NULL
                AND ma.time_created <= p.time_created
                ORDER BY ma.time_created DESC LIMIT 1),
                (SELECT json_extract(mu.data, '$.model.modelID')
                FROM message mu
                WHERE mu.session_id = p.session_id
                AND json_extract(mu.data, '$.model.modelID') IS NOT NULL
                AND mu.time_created <= p.time_created
                ORDER BY mu.time_created DESC LIMIT 1),
                ''
                ) AS model_id
                FROM part p
                WHERE json_extract(p.data, '$.type') = 'tool'
                AND json_extract(p.data, '$.tool') = 'Skill'
                AND json_extract(p.data, '$.state.input.skill') IS NOT NULL
                ORDER BY p.time_created
                """)
    }

    /// Devin: data da propria chamada (primeiro no da mensagem com o id da
    /// chamada), nao a da sessao, e modelo de quem gerou a chamada. Os nos se
    /// repetem entre ramos da conversa: a identidade e sessao + id da chamada.
    /// `rawInput.command = list` e listagem, nao uso.
    static func devinSource(home: URL) -> DatabaseSource {
        DatabaseSource(
            id: "devin", tool: "devin",
            databases: [
                ToolID.dataHome(home: home).appendingPathComponent("devin/cli/sessions.db"),
                ToolID.dataHome(home: home).appendingPathComponent("devin/cli-next/sessions.db")
            ],
            // Uma passada pelos nos das sessoes com skill (subconsulta por chamada
            // levava 16 s no banco real; assim, 3,5 s). Os nos da chamada e do
            // resultado citam "skill" (nome da ferramenta e id `skill:N`).
            query: """
                WITH chamadas AS (
                SELECT tc.session_id, tc.tool_call_id,
                json_extract(tc.tool_call_json, '$.rawInput.skill') AS skill_name,
                s.created_at AS sessao, s.model AS modelo_sessao
                FROM tool_call_state tc JOIN sessions s ON s.id = tc.session_id
                WHERE tc.tool_call_json LIKE '%cognition.ai/inferenceToolName":"skill"%'
                AND json_extract(tc.tool_call_json, '$.rawInput.skill') IS NOT NULL),
                nos AS (
                SELECT n.session_id, n.created_at, n.chat_message FROM message_nodes n
                WHERE n.session_id IN (SELECT session_id FROM chamadas)
                AND n.chat_message LIKE '%skill%'),
                tempos AS (
                SELECT session_id, json_extract(chat_message, '$.tool_call_id') AS id, MIN(created_at) AS t
                FROM nos WHERE json_extract(chat_message, '$.tool_call_id') IS NOT NULL GROUP BY 1, 2),
                modelos AS (
                SELECT nos.session_id, json_extract(c.value, '$.id') AS id,
                json_extract(nos.chat_message, '$.metadata.generation_model') AS m
                FROM nos, json_each(nos.chat_message, '$.tool_calls') c
                WHERE json_extract(nos.chat_message, '$.role') = 'assistant')
                SELECT
                COALESCE(MIN(t.t), ch.sessao) AS created_at,
                ch.skill_name AS skill_name,
                ch.session_id || '|' || ch.tool_call_id AS dedupe,
                COALESCE(MAX(m.m), ch.modelo_sessao) AS model_id
                FROM chamadas ch
                LEFT JOIN tempos t ON t.session_id = ch.session_id AND t.id = ch.tool_call_id
                LEFT JOIN modelos m ON m.session_id = ch.session_id AND m.id = ch.tool_call_id
                GROUP BY ch.session_id, ch.tool_call_id
                ORDER BY created_at
                """)
    }

    /// Historico e estado do Codex tem versao no nome (thread_history_1.sqlite,
    /// state_5.sqlite): vale o maior numero. O modelo por thread vem do estado.
    /// Todo item de execucao que cita SKILL.md entra; quais skills foram LIDAS
    /// sai das acoes do item (`codexSkillNames`). Reler a mesma skill no mesmo
    /// turno nao e outro uso (identidade thread + turno).
    static func codexSource(home: URL) -> DatabaseSource {
        // Mesma pasta das sessoes: `CODEX_HOME` quando definido.
        let pasta = home == FileManager.default.homeDirectoryForCurrentUser
            ? ToolID.codexHome : home.appendingPathComponent(".codex")
        let estado = maiorNumerado(em: pasta, prefixo: "state_")
        return DatabaseSource(
            id: "codex", tool: "codex",
            databases: maiorNumerado(em: pasta, prefixo: "thread_history_").map { [$0] } ?? [],
            query: """
                SELECT
                created_at_ms AS created_at,
                item_json AS payload,
                thread_id AS thread_id,
                thread_id || '|' || COALESCE(turn_id, item_id) AS dedupe
                FROM thread_items
                WHERE item_type = 'commandExecution'
                AND item_json LIKE '%SKILL.md%'
                ORDER BY created_at_ms
                """,
            extractNames: { codexSkillNames(itemJSON: $0["payload"] ?? "") },
            stampExtras: estado.map { [$0] } ?? [],
            modelLookup: { try estado.map(threadModels(in:)) ?? [:] })
    }

    /// Hermes: cada chamada `skill_view` da mensagem (uma mensagem pode ter
    /// varias). `skills_list` e `skill_manage` nao sao uso.
    static func hermesSource(home: URL) -> DatabaseSource {
        DatabaseSource(
            id: "hermes", tool: "hermes",
            databases: [home.appendingPathComponent(".hermes/state.db")],
            query: """
                SELECT
                m.timestamp AS created_at,
                json_extract(json_extract(c.value, '$.function.arguments'), '$.name') AS skill_name,
                COALESCE(json_extract(c.value, '$.id'), m.timestamp || '|' || c.key) AS dedupe,
                COALESCE((SELECT su.model FROM session_model_usage su
                WHERE su.session_id = m.session_id
                ORDER BY su.api_call_count DESC LIMIT 1), '') AS model_id
                FROM messages m, json_each(m.tool_calls) c
                WHERE m.tool_calls LIKE '%skill_view%'
                AND json_valid(m.tool_calls)
                AND json_extract(c.value, '$.function.name') = 'skill_view'
                ORDER BY m.timestamp
                """)
    }

    /// Mimo: chamadas nativas (`skill`, nome em `input.name`) e no formato do
    /// Claude (`Skill`, nome em `input.skill`). Sessoes que o Mimo IMPORTOU do
    /// Claude Code (`external_import`) ficam de fora: ja contam no Claude.
    static func mimocodeSource(home: URL) -> DatabaseSource {
        DatabaseSource(
            id: "mimocode", tool: "mimocode",
            databases: [ToolID.dataHome(home: home).appendingPathComponent("mimocode/mimocode.db")],
            query: """
                SELECT
                p.time_created AS created_at,
                COALESCE(json_extract(p.data, '$.state.input.name'),
                json_extract(p.data, '$.state.input.skill')) AS skill_name,
                COALESCE(json_extract(p.data, '$.callID'), p.id) AS dedupe,
                COALESCE(
                (SELECT json_extract(mu.data, '$.model.modelID')
                FROM message mu
                WHERE mu.session_id = p.session_id
                AND json_extract(mu.data, '$.model.modelID') IS NOT NULL
                AND mu.time_created <= p.time_created
                ORDER BY mu.time_created DESC LIMIT 1),
                (SELECT json_extract(mf.data, '$.model.modelID')
                FROM message mf
                WHERE mf.session_id = p.session_id
                AND json_extract(mf.data, '$.model.modelID') IS NOT NULL
                ORDER BY mf.time_created LIMIT 1),
                ''
                ) AS model_id
                FROM part p
                WHERE json_extract(p.data, '$.type') = 'tool'
                AND json_extract(p.data, '$.tool') IN ('skill', 'Skill')
                AND COALESCE(json_extract(p.data, '$.state.input.name'),
                json_extract(p.data, '$.state.input.skill')) IS NOT NULL
                AND p.session_id NOT IN (SELECT session_id FROM external_import)
                ORDER BY p.time_created
                """)
    }

    /// OpenCode: a tabela `session_message` (formato novo) tem todo o historico,
    /// inclusive o que a antiga `part` ainda guarda; a `part` parou de receber
    /// chamadas em 29/09.
    static func opencodeSource(home: URL) -> DatabaseSource {
        DatabaseSource(
            id: "opencode", tool: "opencode",
            databases: [ToolID.dataHome(home: home).appendingPathComponent("opencode/opencode.db")],
            query: """
                SELECT
                sm.time_created AS created_at,
                COALESCE(json_extract(c.value, '$.state.input.name'),
                json_extract(c.value, '$.state.input.id')) AS skill_name,
                COALESCE(json_extract(c.value, '$.id'), sm.id || '|' || c.key) AS dedupe,
                COALESCE(json_extract(sm.data, '$.model.id'), '') AS model_id
                FROM session_message sm, json_each(sm.data, '$.content') c
                WHERE sm.type = 'assistant'
                AND json_extract(c.value, '$.type') = 'tool'
                AND json_extract(c.value, '$.name') = 'skill'
                ORDER BY sm.time_created
                """)
    }

    /// Cursor (IDE): leitura do SKILL.md pela ferramenta `read_file_v2`. O
    /// modelo mora no compositor da conversa (`composerData:<id>`).
    static func cursorSource(home: URL) -> DatabaseSource {
        DatabaseSource(
            id: "cursor", tool: ToolID.cursor.rawValue,
            databases: [
                home.appendingPathComponent("Library/Application Support/Cursor/User/globalStorage/state.vscdb")
            ],
            query: """
                SELECT
                json_extract(b.value, '$.createdAt') AS created_at,
                json_extract(b.value, '$.toolFormerData.params') AS payload,
                COALESCE(json_extract(b.value, '$.toolFormerData.toolCallId'), b.key) AS dedupe,
                COALESCE((SELECT json_extract(c.value, '$.modelConfig.modelName') FROM cursorDiskKV c
                WHERE c.key = 'composerData:' || substr(b.key, 10, instr(substr(b.key, 10), ':') - 1)), '') AS model_id
                FROM cursorDiskKV b
                WHERE b.key LIKE 'bubbleId:%'
                AND json_extract(b.value, '$.toolFormerData.name') = 'read_file_v2'
                AND json_extract(b.value, '$.toolFormerData.params') LIKE '%SKILL.md%'
                """,
            extractNames: { row in
                guard let params = JSONValue.object(
                    (try? JSONSerialization.jsonObject(with: Data((row["payload"] ?? "").utf8))) ?? nil),
                    let alvo = JSONValue.string(params["targetFile"]) ?? JSONValue.string(params["effectiveUri"]),
                    let nome = skillName(fromSkillFile: alvo)
                else { return [] }
                return [nome]
            })
    }

    /// Cursor Agent (CLI): um banco por conversa em ~/.cursor/chats; a leitura
    /// do SKILL.md e a chamada `Read`. O banco nao guarda horario por chamada:
    /// vale o inicio da conversa (`meta` em hexadecimal) e o modelo fica vazio.
    static func cursorAgentSource(home: URL) -> DatabaseSource {
        let raiz = home.appendingPathComponent(".cursor/chats")
        let bancos = ((try? FileManager.default.contentsOfDirectory(at: raiz, includingPropertiesForKeys: nil)) ?? [])
            .flatMap { pasta in
                ((try? FileManager.default.contentsOfDirectory(at: pasta, includingPropertiesForKeys: nil)) ?? [])
                    .map { $0.appendingPathComponent("store.db") }
            }
            .filter { FileManager.default.fileExists(atPath: $0.path) }
            .sorted { $0.path < $1.path }
        return DatabaseSource(
            id: "cursor-agent", tool: ToolID.cursorAgent.rawValue,
            databases: bancos,
            query: """
                SELECT
                (SELECT json_extract(CAST(unhex(value) AS TEXT), '$.createdAt')
                FROM meta WHERE key = '0') AS created_at,
                CAST(data AS TEXT) AS payload,
                id AS dedupe
                FROM blobs
                WHERE CAST(data AS TEXT) LIKE '%"tool-call"%'
                AND CAST(data AS TEXT) LIKE '%SKILL.md%'
                """,
            extractNames: { row in
                guard let mensagem = JSONValue.object(
                    (try? JSONSerialization.jsonObject(with: Data((row["payload"] ?? "").utf8))) ?? nil),
                    JSONValue.string(mensagem["role"]) == "assistant",
                    let conteudo = mensagem["content"] as? [Any]
                else { return [] }
                return conteudo.compactMap { item -> String? in
                    guard let chamada = JSONValue.object(item),
                        JSONValue.string(chamada["type"]) == "tool-call",
                        JSONValue.string(chamada["toolName"]) == "Read",
                        let argumentos = JSONValue.object(chamada["args"]),
                        let caminho = JSONValue.string(argumentos["path"])
                    else { return nil }
                    return skillName(fromSkillFile: caminho)
                }
            })
    }
}
