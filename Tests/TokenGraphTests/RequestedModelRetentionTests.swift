import Foundation
import Testing
@testable import TokenGraphCore

struct RequestedModelRetentionTests {
    static let validMetadata: [UsageMetadata] = {
        var values: [UsageMetadata] = []
        for requested in ["pedido", "sessao"] {
            var old = UsageMetadata()
            old.requestedModel = requested
            old.sessionModel = "sessao"
            old.rawUsageJSON = "{\"recordMetadata\":{\"session_model\":\"sessao\"}}"
            values.append(old)
        }
        var distinct = UsageMetadata()
        distinct.requestedModel = "pedido"
        values.append(distinct)
        for raw in [nil, "JSON legado incompleto"] as [String?] {
            var uncertain = UsageMetadata()
            uncertain.requestedModel = "sessao"
            uncertain.rawUsageJSON = raw
            values.append(uncertain)
        }
        for key in ["requestedModel", "requested_model", "model_requested"] {
            for sourceUsage in [false, true] {
                var old = UsageMetadata()
                old.requestedModel = "sessao"
                let proof = "{\"recordMetadata\":{\"\(key)\":\"sessao\",\"session_model\":\"sessao\"}}"
                if sourceUsage { old.sourceUsageJSON = proof } else { old.rawUsageJSON = proof }
                values.append(old)
            }
        }
        return values
    }()

    static let recoverableMetadata: [UsageMetadata] = {
        var values: [UsageMetadata] = []
        for key in ["requestedModel", "requested_model", "model_requested"] {
            for origin in ["raw", "source", "conflict"] {
                var old = UsageMetadata()
                old.requestedModel = "sessao"
                let proof = "{\"recordMetadata\":{\"\(key)\":\"pedido\",\"session_model\":\"sessao\"}}"
                // Registro lido de uma fonte traz os dois iguais; so a origem "source" guarda apenas o original.
                if origin == "raw" { old.rawUsageJSON = proof; old.sourceUsageJSON = proof } else { old.sourceUsageJSON = proof }
                if origin == "conflict" {
                    old.rawUsageJSON = proof.replacingOccurrences(of: "pedido", with: "pedido-enriquecido")
                }
                values.append(old)
            }
        }
        return values
    }()

    @Test(arguments: recoverableMetadata)
    func mergeEmMemoriaRecuperaPedidoOriginalDiferenteDaSessao(previous: UsageMetadata) throws {
        var current = UsageMetadata()
        current.sessionModel = "sessao"
        current.rawUsageJSON = "{\"input_tokens\":10}"
        current.sourceUsageJSON = current.rawUsageJSON
        let merged = try #require(try UsageMetadataCapture.preservingMetadata(previous, current: current))
        #expect(merged.requestedModel == "pedido")
        #expect(merged.sessionModel == "sessao")
        #expect(merged.sourceUsageJSON == current.sourceUsageJSON)
        if let raw = previous.rawUsageJSON {
            let original = try #require(JSONValue.object(JSONValue.parse(Data(raw.utf8)))?["recordMetadata"])
            let stored = try #require(merged.rawUsageJSON.flatMap { JSONValue.parse(Data($0.utf8)) }
                .flatMap(JSONValue.object)?["recordMetadata"])
            #expect((stored as? NSDictionary) == (original as? NSDictionary))
        }
    }

    @Test(arguments: recoverableMetadata)
    func mesmoIDNoSQLiteRecuperaPedidoOriginalDiferenteDaSessao(previous: UsageMetadata) throws {
        try DevinLoaderTests().fixture { root in
            let archive = root.appendingPathComponent("recovered-request.sqlite3")
            var event = TokenEvent(date: Date(timeIntervalSince1970: 1_700_000_000), tool: .devin,
                                   model: "efetivo", input: 10, output: 2, total: 12,
                                   sourceEventID: "s:message:m", metadata: previous)
            try UsageArchive.save(UsageSnapshot(savedAt: Date(timeIntervalSince1970: 1), stamps: [:],
                                               events: [event]), at: archive)
            var current = UsageMetadata()
            current.sessionModel = "sessao"
            current.rawUsageJSON = "{\"input_tokens\":10}"
            current.sourceUsageJSON = current.rawUsageJSON
            event.metadata = current
            for step in 2...3 {
                try UsageArchive.save(UsageSnapshot(savedAt: Date(timeIntervalSince1970: Double(step)), stamps: [:],
                                                   events: [event]), at: archive)
                let persisted = try #require(try UsageArchive.events(at: archive).first)
                #expect(persisted.metadata?.requestedModel == "pedido")
                #expect(persisted.metadata?.sessionModel == "sessao")
                #expect(persisted.metadata?.sourceUsageJSON == current.sourceUsageJSON)
                #expect(persisted.total == 12)
                if let raw = previous.rawUsageJSON {
                    let original = try #require(JSONValue.object(JSONValue.parse(Data(raw.utf8)))?["recordMetadata"])
                    let stored = try #require(persisted.metadata?.rawUsageJSON
                        .flatMap { JSONValue.parse(Data($0.utf8)) }.flatMap(JSONValue.object)?["recordMetadata"])
                    #expect((stored as? NSDictionary) == (original as? NSDictionary))
                }
                #expect(try SQLite.query(archive, sql: "SELECT event_key FROM usage_events").count == 1)
            }
        }
    }

    @Test(arguments: validMetadata)
    func mergeEmMemoriaPreservaModeloSolicitadoComOrigemPropria(previous: UsageMetadata) throws {
        var current = UsageMetadata()
        current.sessionModel = "sessao"
        current.rawUsageJSON = "{\"input_tokens\":10}"
        let merged = try #require(try UsageMetadataCapture.preservingMetadata(previous, current: current))
        #expect(merged.requestedModel == previous.requestedModel)
        #expect(merged.sessionModel == "sessao")
        if let proof = previous.sourceUsageJSON { #expect(merged.sourceUsageJSON == proof) }
    }

    @Test(arguments: validMetadata.filter { $0.rawUsageJSON != "JSON legado incompleto" })
    func mesmoIDNoSQLitePreservaModeloSolicitadoComOrigemPropria(previous: UsageMetadata) throws {
        try DevinLoaderTests().fixture { root in
            let archive = root.appendingPathComponent("requested.sqlite3")
            var event = TokenEvent(date: Date(timeIntervalSince1970: 1_700_000_000), tool: .devin,
                                   model: "efetivo", input: 10, output: 2, total: 12,
                                   sourceEventID: "s:message:m", metadata: previous)
            try UsageArchive.save(UsageSnapshot(savedAt: Date(timeIntervalSince1970: 1), stamps: [:],
                                               events: [event]), at: archive)
            try DevinLoaderTests().database(archive, sql: """
                UPDATE usage_events SET metadata_json=json_set(metadata_json,
                  '$.future',json('null'),'$.extra',123)
                """)
            var current = UsageMetadata()
            current.sessionModel = "sessao"
            current.rawUsageJSON = "{\"input_tokens\":10}"
            event.metadata = current
            for step in 2...3 {
                try UsageArchive.save(UsageSnapshot(savedAt: Date(timeIntervalSince1970: Double(step)), stamps: [:],
                                                   events: [event]), at: archive)
                let persisted = try #require(try UsageArchive.events(at: archive).first)
                #expect(persisted.metadata?.requestedModel == previous.requestedModel)
                #expect(persisted.metadata?.sessionModel == "sessao")
                #expect(persisted.total == 12)
                let rows = try SQLite.query(archive, sql: """
                    SELECT requested_model,json_type(metadata_json,'$.future') AS future_type,
                      json_extract(metadata_json,'$.extra') AS extra FROM usage_events
                    """)
                #expect(rows.count == 1 && rows.first?["requested_model"] == previous.requestedModel)
                #expect(rows.first?["future_type"] == "null" && rows.first?["extra"] == "123")
            }
        }
    }

    @Test func somenteRotuloLegadoDaSessaoSemProvaPropriaEEliminado() throws {
        var previous = UsageMetadata()
        previous.requestedModel = "sessao"
        previous.rawUsageJSON = "{\"recordMetadata\":{\"session_model\":\"sessao\"},\"future\":123}"
        var current = UsageMetadata()
        current.sessionModel = "sessao"
        current.rawUsageJSON = "{\"input_tokens\":10}"
        current.sourceUsageJSON = current.rawUsageJSON
        let merged = try #require(try UsageMetadataCapture.preservingMetadata(previous, current: current))
        #expect(merged.requestedModel == nil)
        #expect(merged.rawUsageJSON?.contains("future") == true)
    }
}
