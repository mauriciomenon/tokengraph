import Foundation

extension SkillUsageLoader {
    static func sources() -> [DatabaseSource] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return [
            zcodeSource(home: home),
            devinSource(home: home),
            codexSource(home: home),
            hermesSource(home: home),
            mimoSource(home: home),
            opencodeSource(home: home)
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

    static func devinSource(home: URL) -> DatabaseSource {
        DatabaseSource(
            id: "devin", tool: "devin",
            databases: [
                home.appendingPathComponent(".local/share/devin/cli/sessions.db"),
                home.appendingPathComponent(".local/share/devin/cli-next/sessions.db")
            ],
            query: """
                SELECT
                s.created_at AS created_at,
                s.model AS model_id,
                tc.tool_call_json AS payload
                FROM tool_call_state tc
                JOIN sessions s ON s.id = tc.session_id
                WHERE tc.tool_call_json LIKE '%cognition.ai/inferenceToolName":"skill"%'
                ORDER BY s.created_at
                """)
    }

    /// Historico e estado do Codex tem versao no nome (thread_history_1.sqlite,
    /// state_5.sqlite): vale o maior numero. O modelo por thread vem do estado.
    static func codexSource(home: URL) -> DatabaseSource {
        let pasta = home.appendingPathComponent(".codex")
        let estado = maiorNumerado(em: pasta, prefixo: "state_")
        return DatabaseSource(
            id: "codex", tool: "codex",
            databases: maiorNumerado(em: pasta, prefixo: "thread_history_").map { [$0] } ?? [],
            query: """
                SELECT
                created_at_ms AS created_at,
                item_json AS payload,
                thread_id AS thread_id
                FROM thread_items
                WHERE item_type = 'commandExecution'
                AND item_json LIKE '%"type":"read"%'
                AND item_json LIKE '%SKILL.md%'
                ORDER BY created_at_ms
                """,
            requiresRead: true,
            stampExtras: estado.map { [$0] } ?? [],
            modelLookup: { try estado.map(threadModels(in:)) ?? [:] })
    }

    static func hermesSource(home: URL) -> DatabaseSource {
        DatabaseSource(
            id: "hermes", tool: "hermes",
            databases: [home.appendingPathComponent(".hermes/state.db")],
            query: """
                SELECT
                m.timestamp AS created_at,
                COALESCE((SELECT su.model FROM session_model_usage su
                WHERE su.session_id = m.session_id
                ORDER BY su.api_call_count DESC LIMIT 1), '') AS model_id,
                m.tool_calls AS payload
                FROM messages m
                WHERE m.tool_calls LIKE '%skill_view%'
                ORDER BY m.timestamp
                """)
    }

    static func mimoSource(home: URL) -> DatabaseSource {
        DatabaseSource(
            id: "mimocode", tool: "mimocode",
            databases: [home.appendingPathComponent(".local/share/mimocode/mimocode.db")],
            query: """
                SELECT
                p.time_created AS created_at,
                json_extract(p.data, '$.state.input.name') AS skill_name,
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
                AND json_extract(p.data, '$.tool') = 'skill'
                AND json_extract(p.data, '$.state.input.name') IS NOT NULL
                ORDER BY p.time_created
                """)
    }

    static func opencodeSource(home: URL) -> DatabaseSource {
        DatabaseSource(
            id: "opencode", tool: "opencode",
            databases: [home.appendingPathComponent(".local/share/opencode/opencode.db")],
            query: """
                SELECT
                p.time_created AS created_at,
                json_extract(p.data, '$.state.input.name') AS skill_name,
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
                AND json_extract(p.data, '$.tool') = 'skill'
                AND json_extract(p.data, '$.state.input.name') IS NOT NULL
                ORDER BY p.time_created
                """)
    }

}
