import Foundation
import Testing
@testable import TokenGraphCore

struct MiniMaxLoaderTests {
    private func withSession(_ body: (URL, URL) throws -> Void) throws {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent("minimax-\(UUID())")
        let session = base.appendingPathComponent("15-26-41-887-session_unica")
        try FileManager.default.createDirectory(at: session, withIntermediateDirectories: true)
        defer {
            do { try FileManager.default.removeItem(at: base) } catch { Issue.record(error) }
        }
        try body(base, session)
    }

    private func record(_ id: String, input: Int = 80, date: String = "2026-10-05T15:26:42Z") -> [String: Any] {
        ["message_id": id, "turn_id": "turno", "message": [
            "role": "assistant", "timestamp": date, "model": "MiniMax-M2.5", "provider": "minimax",
            "responseId": "resposta-\(id)", "content": "texto privado nao deve entrar em metadata",
            "usage": ["input": input, "output": 20, "cacheRead": 0, "cacheWrite": 0,
                      "totalTokens": input + 20]
        ]]
    }

    private func write(_ records: [[String: Any]], to file: URL) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        var data = Data()
        for record in records {
            data.append(try JSONSerialization.data(withJSONObject: record, options: [.sortedKeys]))
            data.append(0x0A)
        }
        try data.write(to: file)
    }

    @Test func uneMensagemESnapshotMantendoMensagemExclusivaDoSnapshot() throws {
        try withSession { base, session in
            let main = session.appendingPathComponent("messages.jsonl")
            let snapshot = session.appendingPathComponent("snapshots/g000--ctx.jsonl")
            try write([record("a")], to: main)
            try write([record("a"), record("b", input: 880, date: "2026-10-05T15:27:42Z")], to: snapshot)
            let loaded = try MiniMaxLoader.load(roots: [base, session])
            #expect(loaded.events.count == 2)
            #expect(loaded.events.map(\.total) == [100, 900])
            #expect(loaded.events.map { $0.metadata?.sourcePath } == [main.path, snapshot.path])
            #expect(loaded.events.first?.sourceEventID == "\(session.path):message:a")
            #expect(loaded.events.first?.metadata?.sessionID == session.path)
            #expect(loaded.events.first?.metadata?.turnID == "turno")
            #expect(loaded.events.first?.metadata?.requestID == "resposta-a")
            #expect(loaded.events.allSatisfy { $0.metadata?.timePrecision == "event" })
            #expect(loaded.events.allSatisfy { $0.metadata?.rawUsageJSON?.contains("texto privado") == false })
            let isolated = try MiniMaxLoader.load(roots: [snapshot])
            #expect(isolated.events.count == 2)
        }
    }

    @Test func mesmaMensagemComContadoresDivergentesInterrompeImportacao() throws {
        try withSession { base, session in
            try write([record("a")], to: session.appendingPathComponent("messages.jsonl"))
            try write([record("a", input: 81)], to: session.appendingPathComponent("snapshots/g000--ctx.jsonl"))
            #expect(throws: (any Error).self) { try MiniMaxLoader.load(roots: [base]) }
        }
    }

    @Test func preservaMetadataOpcionalDoSnapshotEDoHistoricoComprovado() throws {
        try withSession { base, session in
            let main = session.appendingPathComponent("messages.jsonl")
            let snapshot = session.appendingPathComponent("snapshots/g000--ctx.jsonl")
            var copyRecord = record("a")
            var message = try #require(copyRecord["message"] as? [String: Any])
            var usage = try #require(message["usage"] as? [String: Any])
            usage["cost"] = "0.02"
            message["usage"] = usage
            copyRecord["message"] = message
            try write([record("a")], to: main)
            try write([copyRecord], to: snapshot)
            var historical = try #require(MiniMaxLoader.load(roots: [base]).events.first)
            #expect(historical.metadata?.cost == "0.02")
            #expect(historical.metadata?.sourcePath == main.path)
            historical.sourceEventID = nil
            historical.metadata?.sourcePath = snapshot.path
            historical.metadata?.durationMilliseconds = 123
            historical.metadata?.rawUsageJSON = "{\"context\":{\"oldField\":7}}"
            let event = try #require(MiniMaxLoader.load(roots: [base], historicalEvents: [historical]).events.first)
            #expect(event.metadata?.cost == "0.02")
            #expect(event.metadata?.durationMilliseconds == 123)
            #expect(event.metadata?.sourcePath == main.path)
            let raw = try #require(event.metadata?.rawUsageJSON)
            let object = try #require(JSONValue.object(JSONValue.parse(Data(raw.utf8))))
            #expect(JSONValue.firstInt(JSONValue.object(object["context"]) ?? [:], keys: ["oldField"]) == 7)
            #expect(JSONValue.firstInt(object, keys: ["input"]) == 80)
            #expect(event.metadata?.supersededLegacySourcePaths == [snapshot.path])
        }
    }

    @Test func declaraSomenteHistoricoComMesmoFingerprintEOrigemComprovada() throws {
        try withSession { base, session in
            let main = session.appendingPathComponent("messages.jsonl")
            let snapshot = session.appendingPathComponent("snapshots/g000--ctx.jsonl")
            try write([record("a")], to: main)
            try write([record("a")], to: snapshot)
            let current = try #require(MiniMaxLoader.load(roots: [base]).events.first)
            var historical = current
            historical.sourceEventID = nil
            var copy = historical
            copy.metadata?.sourcePath = snapshot.path
            var unknown = historical
            unknown.metadata?.sourcePath = base.appendingPathComponent("origem-ausente.jsonl").path
            var changed = historical
            changed.input += 1
            changed.total += 1
            let event = try #require(MiniMaxLoader.load(
                roots: [base], historicalEvents: [historical, copy, unknown, changed]).events.first)
            #expect(event.metadata?.supersededLegacyFingerprints == [try UsageIdentity.fingerprint(current)])
            #expect(event.metadata?.supersededLegacySourcePaths == [main.path, snapshot.path].sorted())
        }
    }

    @Test func fingerprintCompartilhadoPorDuasMensagensNaoProvaOrigemAmbigua() throws {
        try withSession { base, session in
            let main = session.appendingPathComponent("messages.jsonl")
            let snapshot = session.appendingPathComponent("snapshots/g000--ctx.jsonl")
            try write([record("a"), record("b")], to: main)
            try write([record("a")], to: snapshot)
            var historical = try #require(MiniMaxLoader.load(roots: [base]).events.first)
            historical.sourceEventID = nil
            historical.metadata?.sourcePath = main.path
            var copy = historical
            copy.metadata?.sourcePath = snapshot.path
            let events = try MiniMaxLoader.load(roots: [base], historicalEvents: [historical, copy]).events
            #expect(events.count == 2)
            #expect(events.first { $0.sourceEventID?.hasSuffix(":message:a") == true }?
                .metadata?.supersededLegacySourcePaths == [snapshot.path])
            #expect(events.first { $0.sourceEventID?.hasSuffix(":message:b") == true }?
                .metadata?.supersededLegacySourcePaths == nil)
        }
    }

    @Test func sessaoHomonimaEmOutraOrigemNaoFundeMensagens() throws {
        try withSession { base, session in
            let another = base.appendingPathComponent("outra").appendingPathComponent(session.lastPathComponent)
            try write([record("a")], to: session.appendingPathComponent("messages.jsonl"))
            try write([record("a")], to: another.appendingPathComponent("messages.jsonl"))
            let events = try MiniMaxLoader.load(roots: [base]).events
            #expect(events.count == 2)
            #expect(Set(events.compactMap(\.sourceEventID)).count == 2)
        }
    }

    @Test func preservaFormatoGenericoEOrigemCustomizadaSemWrapper() throws {
        try withSession { base, _ in
            let file = base.appendingPathComponent("custom.jsonl")
            try write([["timestamp": "2026-10-05T15:26:42Z", "model": "MiniMax-M2.5",
                        "usage": ["input": 80, "output": 20]]], to: file)
            let loaded = try MiniMaxLoader.load(roots: [file])
            #expect(loaded.events.count == 1)
            #expect(loaded.events.first?.total == 100)
            #expect(loaded.events.first?.sourceEventID == nil)
            #expect(loaded.events.first?.metadata?.sourcePath == file.path)
        }
    }

    @Test func contextoCronologicoPreservaRotaNasMensagensGenericasEIdentificadas() throws {
        try withSession { base, session in
            let file = session.appendingPathComponent("messages.jsonl")
            let route = "nvidia/deepseek-ai/deepseek-v4-pro-0813"
            let selection: [String: Any] = ["type": "model_selection", "session_id": "sessao",
                                          "model": route, "resolvedModelIsFallback": true]
            let generic: [String: Any] = ["timestamp": "2026-10-05T15:26:42Z", "session_id": "sessao",
                                        "usage": ["input": 80, "output": 20]]
            var wrapped = record("a", date: "2026-10-05T15:27:42Z")
            var message = try #require(wrapped["message"] as? [String: Any])
            message.removeValue(forKey: "model")
            message.removeValue(forKey: "provider")
            wrapped["message"] = message
            wrapped["session_id"] = "sessao"
            try write([selection, generic, wrapped], to: file)
            let previous = try ExtraJSONLLoader.loadWithCoverage(.minimax, roots: [base]).events
            let current = try MiniMaxLoader.load(roots: [base]).events
            #expect(current.count == previous.count)
            for old in previous {
                let event = try #require(current.first { $0.date == old.date })
                #expect(event.model == old.model && event.model == route)
                #expect(event.provider == old.provider && event.provider == "nvidia")
                #expect(event.modelFallback == old.modelFallback && event.modelFallback == true)
                #expect(event.qualifiedModel == old.qualifiedModel)
                #expect(event.metadata?.requestedModel == old.metadata?.requestedModel)
                #expect(event.metadata?.effectiveModel == nil)
                #expect(event.metadata?.modelOrigin == "selected")
                if event.sourceEventID == nil {
                    #expect(event.metadata?.sessionID == old.metadata?.sessionID)
                } else {
                    #expect(event.metadata?.sessionID == session.path)
                }
            }
        }
    }

    @Test func identidadeHistoricaDiferenteImpedePromocaoAnonimaAmbigua() throws {
        try withSession { base, session in
            let main = session.appendingPathComponent("messages.jsonl")
            try write([record("a"), record("b")], to: main)
            let earlier = try MiniMaxLoader.load(roots: [base]).events
            var anonymous = try #require(earlier.first)
            anonymous.sourceEventID = nil
            anonymous.metadata?.cost = "999"
            anonymous.metadata?.durationMilliseconds = 888
            try write([record("a")], to: main)
            let event = try #require(MiniMaxLoader.load(
                roots: [base], historicalEvents: earlier + [anonymous]).events.first)
            #expect(event.metadata?.supersededLegacyFingerprints == nil)
            #expect(event.metadata?.supersededLegacySourcePaths == nil)
            #expect(event.metadata?.cost == nil)
            #expect(event.metadata?.durationMilliseconds == nil)
        }
    }

    @Test func identidadeHistoricaNaoSubstituiProvaDeArquivoAtualAusente() throws {
        try withSession { base, session in
            let main = session.appendingPathComponent("messages.jsonl")
            let snapshot = session.appendingPathComponent("snapshots/g000--ctx.jsonl")
            try write([record("a")], to: main)
            try write([record("a")], to: snapshot)
            let earlier = try #require(MiniMaxLoader.load(roots: [base]).events.first)
            var anonymous = earlier
            anonymous.sourceEventID = nil
            anonymous.metadata?.cost = "999"
            try FileManager.default.removeItem(at: main)
            let event = try #require(MiniMaxLoader.load(
                roots: [base], historicalEvents: [earlier, anonymous]).events.first)
            #expect(event.metadata?.sourcePath == snapshot.path)
            #expect(event.metadata?.supersededLegacyFingerprints == nil)
            #expect(event.metadata?.supersededLegacySourcePaths == nil)
            #expect(event.metadata?.cost == nil)
        }
    }
}
