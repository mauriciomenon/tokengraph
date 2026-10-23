import Foundation
import Testing
@testable import TokenGraphCore

/// Leitura completa de skills (Ajustes): fontes pesadas fora do fluxo normal.
struct SkillDeepScanTests {
    private func pasta() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("deep-scan-\(UUID())")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func escrever(_ linhas: [String], em url: URL) throws {
        try (linhas.joined(separator: "\n") + "\n").write(to: url, atomically: true, encoding: .utf8)
    }

    private let pedidoComInjecao =
        #"{"completedAt":"2026-10-04T01:04:45Z","model":{"modelId":"GLM-5.3-Flash"},"#
        + #""request":{"body":{"messages":[{"content":"<system-reminder>SessionStart hook additional "#
        + #"context: **Below is the full content of your 'superpowers:using-superpowers' skill"}]}}}"#

    private func fonteZcode(_ raiz: URL) -> SkillUsageLoader.FileSkillSource {
        SkillUsageLoader.FileSkillSource(
            id: "zcode-rollout", tool: "zcode", roots: [raiz], extensions: ["jsonl"],
            accepts: { $0.lastPathComponent.hasPrefix("model-io-") }, parse: SkillUsageLoader.parseZcodeRollout)
    }

    @Test func rolloutDoZcodeContaAInjecaoUmaVezPorSessaoComDataEModelo() throws {
        let raiz = try pasta()
        let arquivo = raiz.appendingPathComponent("model-io-sess_a.jsonl")
        try escrever([pedidoComInjecao, pedidoComInjecao], em: arquivo)
        let eventos = try SkillUsageLoader.parseZcodeRollout(arquivo, fonteZcode(raiz))
        #expect(eventos.map(\.skill) == ["superpowers:using-superpowers"])
        #expect(eventos.first?.model == Aggregation.normalizedModel("GLM-5.3-Flash"))
        #expect(eventos.first?.date == JSONValue.date("2026-10-04T01:04:45Z"))
    }

    @Test func rolloutLeSoOComecoDaSessao() throws {
        let raiz = try pasta()
        let arquivo = raiz.appendingPathComponent("model-io-sess_b.jsonl")
        let vazio = #"{"completedAt":"2026-10-04T01:04:45Z","request":{}}"#
        try escrever(Array(repeating: vazio, count: 25) + [pedidoComInjecao], em: arquivo)
        #expect(try SkillUsageLoader.parseZcodeRollout(arquivo, fonteZcode(raiz)).isEmpty)
    }

    @Test func transcricaoDoCursorContaInjecaoUmaVezPorConversa() throws {
        let raiz = try pasta()
        let arquivo = raiz.appendingPathComponent("conversa.jsonl")
        try escrever([
            #"{"role":"user","message":{"content":"oi"}}"#,
            #"{"role":"user","message":{"content":"<hooks_context>full content of your "#
                + #"'superpowers:using-superpowers' skill</hooks_context>"}}"#,
            #"{"role":"user","message":{"content":"<hooks_context>full content of your "#
                + #"'superpowers:using-superpowers' skill</hooks_context>"}}"#,
            // Pedido do usuario que cita a frase nao e injecao.
            #"{"role":"user","message":{"content":"full content of your 'superpowers:brainstorming' skill"}}"#
        ], em: arquivo)
        let fonte = SkillUsageLoader.FileSkillSource(
            id: "cursor-transcripts", tool: "cursor", roots: [raiz], extensions: ["jsonl"],
            needles: [SkillUsageLoader.cursorHooksOpen], parse: SkillUsageLoader.parseCursorTranscript)
        let eventos = try SkillUsageLoader.parseCursorTranscript(arquivo, fonte)
        #expect(eventos.map(\.skill) == ["superpowers:using-superpowers"])
        #expect(eventos.first?.tool == "cursor")
    }

    /// A leitura completa rele do zero, guarda o relatorio e repetir nao duplica.
    @Test func leituraCompletaGuardaRelatorioERepetirNaoDuplica() throws {
        let raiz = try pasta()
        try escrever([pedidoComInjecao], em: raiz.appendingPathComponent("model-io-sess_c.jsonl"))
        let cache = raiz.appendingPathComponent("skill-cache.json")
        let primeira = try SkillUsageLoader.deepScan(
            cacheURL: cache, sources: [], fileSources: [], heavy: [fonteZcode(raiz)], mirror: nil)
        #expect(primeira.novas.map(\.tool) == ["zcode"])
        #expect(primeira.after["zcode"] == 1)
        let segunda = try SkillUsageLoader.deepScan(
            cacheURL: cache, sources: [], fileSources: [], heavy: [fonteZcode(raiz)], mirror: nil)
        #expect(segunda.after["zcode"] == 1)
        #expect(segunda.novas.isEmpty)
        #expect(try SkillUsageLoader.loadCache(from: cache).leituraCompleta == segunda)
    }

    @Test @MainActor func storeGuardaORelatorioERecarregaAsSkills() async {
        let store = UsageStore(settings: AppSettings())
        let relatorio = SkillDeepScanReport(
            date: Date(timeIntervalSince1970: 1_792_000_000), seconds: 3,
            before: ["zcode": 1], after: ["zcode": 3, "cursor": 1])
        store.skillDeepScanner = { relatorio }
        await store.runSkillDeepScan()
        #expect(store.skillDeepScanReport == relatorio)
        #expect(!store.skillDeepScanRunning)
        #expect(relatorio.novas.map(\.tool) == ["zcode", "cursor"])
    }
}
