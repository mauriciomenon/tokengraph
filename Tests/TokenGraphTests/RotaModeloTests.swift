import Foundation
import Testing
@testable import TokenGraphCore

/// A ferramenta grava a rota (provedor) e, as vezes, o build do modelo em
/// registros proprios; a ingestao precisa levar isso para o evento em vez de
/// guardar apenas o nome curto que veio na mensagem — sem renomear o modelo e
/// sem misturar sessoes diferentes.
struct RotaModeloTests {
    func withFile(_ body: (URL) throws -> Void) throws {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent("tokengraph-rota-\(UUID())")
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        defer {
            do { try FileManager.default.removeItem(at: base) } catch { Issue.record(error) }
        }
        try body(base.appendingPathComponent("sessao.jsonl"))
    }

    func write(_ objects: [[String: Any]], to file: URL) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        var data = Data()
        for object in objects {
            data.append(try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]))
            data.append(0x0A)
        }
        try data.write(to: file)
    }

    func load(_ objects: [[String: Any]]) throws -> [TokenEvent] {
        var events: [TokenEvent] = []
        try withFile { file in
            try write(objects, to: file)
            try ExtraJSONLLoader.collect(file: file, tool: .omp, into: &events)
        }
        return events
    }

    private func message(model: String, extra: [String: Any] = [:]) -> [String: Any] {
        var usage: [String: Any] = ["input": 100, "output": 10, "totalTokens": 110]
        usage.merge(extra) { _, new in new }
        return [
            "type": "message",
            "timestamp": "2026-09-20T12:00:00Z",
            "message": ["role": "assistant", "model": model, "usage": usage]
        ]
    }

    private func change(model: String, fallback: Bool? = nil, session: String? = nil) -> [String: Any] {
        var object: [String: Any] = [
            "type": "model_change", "timestamp": "2026-09-19T12:00:00Z", "model": model
        ]
        if let fallback { object["resolvedModelIsFallback"] = fallback }
        if let session { object["sessionId"] = session }
        return object
    }

    @Test func rotaEIdCompletoDaTrocaAcompanhamOConsumo() throws {
        let events = try load([
            change(model: "nvidia/deepseek-ai/deepseek-v4-flash-0731"),
            message(model: "deepseek-v4-flash")
        ])
        #expect(events.count == 1)
        // O rotulo continua sendo o nome do consumo...
        #expect(events.first?.model == "deepseek-v4-flash")
        // ...e a evidencia da rota e do build fica guardada ao lado.
        #expect(events.first?.provider == "nvidia")
        #expect(events.first?.qualifiedModel == "nvidia/deepseek-ai/deepseek-v4-flash-0731")
    }

    @Test func trocaRecomecaARotaDoProvedorAnterior() throws {
        let events = try load([
            change(model: "nvidia/deepseek-ai/deepseek-v4-pro-0813"),
            change(model: "zai/glm-5.3"),
            message(model: "glm-5.3")
        ])
        // A rota vem sempre da troca mais recente: nada de "nvidia" em modelo da zai.
        #expect(events.first?.provider == "zai")
        #expect(events.first?.qualifiedModel == "zai/glm-5.3")
    }

    @Test func desvioNaoSobreviveATrocaSeguinte() throws {
        let events = try load([
            change(model: "nvidia/deepseek-ai/deepseek-v4-pro-0813", fallback: true),
            change(model: "nvidia/deepseek-ai/deepseek-v4-pro-0813"),
            message(model: "deepseek-v4-pro")
        ])
        // Uma declaracao de desvio vale para os consumos daquela selecao, nao
        // para o resto do arquivo.
        #expect(events.first?.modelFallback == nil)
    }

    @Test func desvioDeclaradoMarcaOsConsumosDaSelecao() throws {
        let events = try load([
            change(model: "nvidia/deepseek-ai/deepseek-v4-pro-0813", fallback: true),
            message(model: "deepseek-v4-pro")
        ])
        #expect(events.first?.modelFallback == true)
    }

    @Test func nomeDeProdutoNaoEhOMesmoModelo() throws {
        // `-codex`, `-flash` e `-high` sao outros modelos (produto ou esforco),
        // nao um build do mesmo: nada de herdar rota por hifen generico.
        let eventos = try load([
            change(model: "openai/gpt-5-codex"),
            message(model: "gpt-5"),
            change(model: "zai/glm-5.3-flash"),
            message(model: "glm-5.3")
        ])
        #expect(eventos.count == 2)
        #expect(eventos[0].model == "gpt-5")
        #expect(eventos[0].provider == nil)
        #expect(eventos[0].qualifiedModel == nil)
        #expect(eventos[1].model == "glm-5.3")
        #expect(eventos[1].provider == nil)
    }

    @Test func sufixoDeBuildEhOMesmoModelo() throws {
        #expect(TokenExtractor.sameModel("deepseek-v4-pro", session: "nvidia/deepseek-ai/deepseek-v4-pro-0813"))
        #expect(TokenExtractor.sameModel("deepseek-v4-flash", session: "deepseek/deepseek-v4-flash"))
        #expect(TokenExtractor.sameModel("gemini-3-8-flash", session: "google/gemini-3-8-flash:free"))
        #expect(!TokenExtractor.sameModel("gpt-5.6-luna", session: "openai/gpt-5.6-luna-high"))
        #expect(!TokenExtractor.sameModel("glm-5.3", session: "zai/glm-5.3-flash"))
        #expect(!TokenExtractor.sameModel("gpt-5", session: "openai/gpt-5-codex"))
    }

    @Test func sessoesDiferentesNoMesmoArquivoNaoMisturamRota() throws {
        let events = try load([
            change(model: "nvidia/deepseek-ai/deepseek-v4-pro-0813", session: "s1"),
            change(model: "zai/glm-5.3", session: "s2"),
            message(model: "deepseek-v4-pro").merging(["sessionId": "s1"]) { _, new in new },
            message(model: "glm-5.3").merging(["sessionId": "s2"]) { _, new in new }
        ])
        #expect(events.count == 2)
        let porModelo = Dictionary(uniqueKeysWithValues: events.map { ($0.model, $0.provider ?? "-") })
        #expect(porModelo["deepseek-v4-pro"] == "nvidia")
        #expect(porModelo["glm-5.3"] == "zai")
    }

    @Test func provedorDeclaradoNoProprioRegistroEhPreservado() throws {
        let events = try load([
            ["type": "message", "timestamp": "2026-09-20T12:00:00Z",
             "message": ["role": "assistant", "model": "opencodex/zai/glm-5.3", "provider": "opencodex",
                         "usage": ["input": 5, "output": 1, "totalTokens": 6]]]
        ])
        #expect(events.first?.provider == "opencodex")
        #expect(events.first?.model == "opencodex/zai/glm-5.3")
    }

    @Test func numeroNaoViraSinalDeRedirecionamento() throws {
        var object = change(model: "zai/glm-5.3")
        object["resolvedModelIsFallback"] = 1
        let events = try load([object, message(model: "zai/glm-5.3")])
        // `1` numerico nao e booleano: nada de inventar desvio a partir de contador.
        #expect(events.first?.modelFallback == nil)
    }

    @Test func eventoGravadoAntesDaRotaAindaDecodifica() throws {
        let original = TokenEvent(
            date: Date(timeIntervalSince1970: 1_700_000_000), tool: .omp, model: "deepseek-v4-flash",
            input: 10, output: 2, cache: 0, total: 12, provider: "nvidia",
            qualifiedModel: "nvidia/deepseek-ai/deepseek-v4-flash-0731", modelFallback: true)
        // O app grava em plist binario: a compatibilidade tem que valer nesse formato.
        let encoded = try PropertyListEncoder().encode(original)
        var object = try #require(
            try PropertyListSerialization.propertyList(from: encoded, format: nil) as? [String: Any])
        object.removeValue(forKey: "provider")
        object.removeValue(forKey: "qualifiedModel")
        object.removeValue(forKey: "modelFallback")
        let legacy = try PropertyListSerialization.data(fromPropertyList: object, format: .binary, options: 0)
        let decoded = try PropertyListDecoder().decode(TokenEvent.self, from: legacy)
        #expect(decoded.model == "deepseek-v4-flash")
        #expect(decoded.provider == nil)
        #expect(decoded.qualifiedModel == nil)
        #expect(decoded.modelFallback == nil)
    }
}
