import Foundation
import Testing
@testable import TokenGraphCore

extension ZcodeLoaderTests {
    @Test func ledgerPreservaCamposTecnicosEUsageBrutoSemTexto() throws {
        try fixture { connection, agents in
            try database(connection, sql: schema + """
                ALTER TABLE model_usage ADD COLUMN reasoning_tokens INTEGER;
                ALTER TABLE model_usage ADD COLUMN duration_ms INTEGER;
                ALTER TABLE model_usage ADD COLUMN provider_id TEXT;
                ALTER TABLE model_usage ADD COLUMN turn_id TEXT;
                ALTER TABLE model_usage ADD COLUMN logical_request_id TEXT;
                ALTER TABLE model_usage ADD COLUMN variant TEXT;
                ALTER TABLE model_usage ADD COLUMN status TEXT;
                ALTER TABLE model_usage ADD COLUMN raw_usage_json TEXT;
                ALTER TABLE model_usage ADD COLUMN provider_metadata_json TEXT;
                ALTER TABLE model_usage ADD COLUMN error_message TEXT;
                INSERT INTO model_usage(id,session_id,assistant_message_id,model_id,started_at,completed_at,
                  input_tokens,output_tokens,cache_read_input_tokens,cache_creation_input_tokens,
                  computed_total_tokens,reasoning_tokens,duration_ms,provider_id,turn_id,logical_request_id,
                  variant,status,raw_usage_json,provider_metadata_json,error_message)
                VALUES('r','s','m','modelo',1700000000000,1700000000100,10,3,5,1,13,2,37,'provedor',
                  'turno','pedido','high','completed','{"future_counter":7,"api_key":"segredo-api"}',
                  '{"region":"regiao","authorization":"segredo-auth"}','texto-privado');
                """)
            let event = try #require(try ZcodeLoader.load(database: connection, agents: agents).events.first)
            #expect(event.total == 13)
            #expect(event.metadata?.reasoningTokens == 2)
            #expect(event.metadata?.durationMilliseconds == 37)
            #expect(event.metadata?.eventDateField == "completed_at")
            #expect(event.provider == "provedor")
            #expect(event.metadata?.turnID == "turno")
            #expect(event.metadata?.requestID == "r")
            let raw = try #require(event.metadata?.rawUsageJSON)
            #expect(raw.contains("future_counter"))
            #expect(raw.contains("pedido"))
            #expect(raw.contains("high"))
            #expect(raw.contains("completed"))
            #expect(raw.contains("regiao"))
            #expect(!raw.contains("segredo"))
            #expect(!raw.contains("texto-privado"))
        }
    }

    @Test func ledgerNaoEscondeJSONTecnicoInvalido() throws {
        try fixture { connection, agents in
            try database(connection, sql: schema + """
                ALTER TABLE model_usage ADD COLUMN raw_usage_json TEXT;
                INSERT INTO model_usage(id,session_id,assistant_message_id,model_id,started_at,input_tokens,
                  output_tokens,cache_read_input_tokens,cache_creation_input_tokens,
                  computed_total_tokens,raw_usage_json)
                VALUES('r','s','m','modelo',1700000000000,1,1,0,0,2,'invalido');
                """)
            #expect(throws: (any Error).self) { try ZcodeLoader.load(database: connection, agents: agents) }
        }
    }
}
