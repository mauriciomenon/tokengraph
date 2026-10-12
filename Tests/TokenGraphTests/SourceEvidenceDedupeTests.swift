import Foundation
import SQLite3
import Testing
@testable import TokenGraphCore

/// O registro original da fonte (`sourceUsageJSON`) e identico ao bruto em todo evento lido de uma fonte.
/// Gravar os dois dobrava ~300 MB do banco: agora o igual vira um so, e ler devolve os dois campos.
struct SourceEvidenceDedupeTests {
    private let raw = #"{"usage":{"input_tokens":5},"recordMetadata":{"finish_reason":"stop","cwd":"/p"}}"#

    private func metadata(raw: String?, source: String?) -> UsageMetadata {
        var value = UsageMetadata()
        value.rawUsageJSON = raw
        value.sourceUsageJSON = source
        value.sessionID = "s"
        return value
    }

    private func encoded(_ value: UsageMetadata) throws -> [String: Any] {
        let data = try JSONEncoder().encode(value)
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    @Test func igualAoBrutoEGravadoUmaVezEVoltaNosDoisCampos() throws {
        let value = metadata(raw: raw, source: raw)
        let json = try encoded(value)
        #expect(json["rawUsageJSON"] as? String == raw)
        #expect(json["sourceUsageJSON"] is NSNull)
        let decoded = try JSONDecoder().decode(UsageMetadata.self, from: JSONEncoder().encode(value))
        #expect(decoded == value)
        #expect(decoded.sourceUsageJSON == raw)
    }

    @Test func diferenteDoBrutoContinuaGravado() throws {
        let value = metadata(raw: raw + " ", source: raw)
        #expect(try encoded(value)["sourceUsageJSON"] as? String == raw)
        let decoded = try JSONDecoder().decode(UsageMetadata.self, from: JSONEncoder().encode(value))
        #expect(decoded == value)
        let onlySource = metadata(raw: nil, source: raw)
        #expect(try JSONDecoder().decode(UsageMetadata.self, from: JSONEncoder().encode(onlySource)) == onlySource)
    }

    @Test func semEvidenciaContinuaSemEvidencia() throws {
        let value = metadata(raw: nil, source: nil)
        let decoded = try JSONDecoder().decode(UsageMetadata.self, from: JSONEncoder().encode(value))
        #expect(decoded == value)
        #expect(decoded.sourceUsageJSON == nil)
    }

    private func derived(_ url: URL) throws -> [[String: String]] {
        try SQLite.query(
            url, sql: """
                SELECT event_key,source_usage_json,finish_reason,project_path,context_window
                FROM usage_events ORDER BY event_key
                """)
    }

    /// A regravacao com original igual ao bruto apaga o original diferente guardado antes (como a gravacao
    /// anterior substituia o texto), em vez de o preservar por ele ter sumido do JSON.
    @Test func regravacaoComOriginalIgualSubstituiOriginalAntigoDiferente() throws {
        let fixture = ArchiveMigrationTests()
        try fixture.fixture { _, archive, _ in
            func evento(source: String) -> TokenEvent {
                var event = TokenEvent(
                    date: Date(timeIntervalSince1970: 1_700_000_000), tool: .codex, model: "m",
                    input: 5, output: 0, total: 5, sourceEventID: "a")
                event.metadata = metadata(raw: raw, source: source)
                return event
            }
            try UsageArchive.save(fixture.snapshot([evento(source: #"{"antigo":1}"#)], saved: 10), at: archive)
            #expect(try UsageArchive.events(at: archive).first?.metadata?.sourceUsageJSON == #"{"antigo":1}"#)
            try UsageArchive.save(fixture.snapshot([evento(source: raw)], saved: 20), at: archive)
            let stored = try #require(try UsageArchive.events(at: archive).first?.metadata)
            #expect(stored.sourceUsageJSON == raw && stored.rawUsageJSON == raw)
            let columns = try derived(archive)
            #expect(columns[0]["finish_reason"] == "stop")
        }
    }

    /// Banco gravado antes da mudanca: as duas copias no JSON. Depois de abrir, so o bruto fica, e as colunas
    /// derivadas e os eventos lidos sao os mesmos.
    @Test func bancoAntigoPerdeACopiaIgualSemMudarColunasNemEventos() throws {
        let fixture = ArchiveMigrationTests()
        try fixture.fixture { _, archive, _ in
            func evento(_ id: String, raw: String) -> TokenEvent {
                var event = TokenEvent(
                    date: Date(timeIntervalSince1970: 1_700_000_000), tool: .codex, model: "m",
                    input: 5, output: 0, total: 5, sourceEventID: id)
                event.metadata = metadata(raw: raw, source: raw)
                return event
            }
            let diferente = #"{"recordMetadata":{"finish_reason":"length"}}"#
            var annotated = evento("c", raw: raw)
            annotated.metadata?.sourceUsageJSON = diferente
            try UsageArchive.save(
                fixture.snapshot([evento("a", raw: raw), evento("b", raw: raw), annotated], saved: 10), at: archive)
            // Estado antigo: reescreve o JSON com as duas copias e tira o marcador da migracao.
            try fixture.sql(archive, """
                UPDATE usage_events SET metadata_json=json_set(metadata_json,'$.sourceUsageJSON',
                  json_extract(metadata_json,'$.rawUsageJSON')) WHERE source_event_id IN ('a','b');
                DELETE FROM usage_migrations;
                """)
            let before = try derived(archive)
            let eventsBefore = try UsageArchive.events(at: archive)
            try UsageArchive.save(fixture.snapshot([evento("a", raw: raw), evento("b", raw: raw), annotated], saved: 20), at: archive)
            #expect(try derived(archive) == before)
            #expect(try UsageArchive.events(at: archive) == eventsBefore)
            let stored = try SQLite.query(
                archive, sql: """
                    SELECT source_event_id,json_extract(metadata_json,'$.sourceUsageJSON') AS source
                    FROM usage_events ORDER BY source_event_id
                    """)
            #expect(stored[0]["source"] == nil && stored[1]["source"] == nil)
            #expect(stored[2]["source"] != nil)
            let columns = try derived(archive)
            #expect(columns[0]["finish_reason"] == "stop")
            #expect(columns[2]["finish_reason"] == "length")
        }
    }
}
