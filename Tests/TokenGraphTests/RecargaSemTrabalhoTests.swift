import Foundation
import os
import Testing
@testable import TokenGraphCore

/// Nada de recalculo, varredura ou levantamento quando nada mudou.
struct RecargaSemTrabalhoTests {
    @Test @MainActor func mesmosEventosNaoLimpamOCacheDosGraficos() {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        let agora = Date()
        let eventos = [TokenEvent(date: agora, tool: .codex, input: 1, output: 1, total: 2)]
        store.events = eventos
        let versao = store.dataVersion
        store.events = eventos
        store.events = Array(eventos)
        #expect(store.dataVersion == versao)
        store.events = eventos + [TokenEvent(date: agora, tool: .claude, input: 1, output: 0, total: 1)]
        #expect(store.dataVersion != versao)
    }

    @Test @MainActor func skillNovaSoLimpaOsGraficosDeSkill() async {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        let agora = Date()
        store.events = [TokenEvent(date: agora, tool: .codex, input: 1, output: 1, total: 2)]
        let periodo = agora.addingTimeInterval(-60)...agora.addingTimeInterval(60)
        _ = store.totals(range: periodo, tools: [.codex])
        let chavesAntes = store.memo.keys.filter { !$0.hasPrefix(UsageStore.skillKeyPrefix) }
        store.skillEventsLoader = { [SkillEvent(skill: "lazy-dev", model: "", date: agora, tool: "claude")] }
        await store.ensureSkillEvents(force: true)
        _ = store.skillStats(range: periodo, kind: .skillUsage)
        #expect(store.memo.keys.contains { $0.hasPrefix(UsageStore.skillKeyPrefix) })
        store.skillEventsLoader = { [SkillEvent(skill: "outra", model: "", date: agora, tool: "claude")] }
        await store.ensureSkillEvents(force: true)
        #expect(!store.memo.keys.contains { $0.hasPrefix(UsageStore.skillKeyPrefix) })
        #expect(Set(chavesAntes).isSubset(of: Set(store.memo.keys)))
    }

    @Test func bancoDoCursorMudandoNaoImpedeReusoDaRecargaDeFundo() {
        let raiz = UsageSources.stampRoots(for: .cursor).first?.path ?? "/cursor"
        let agora = Date()
        let antigo = [raiz: FileStamp(path: raiz, size: 1, mtime: 1), "/claude/a.jsonl": FileStamp(path: "/claude/a.jsonl", size: 1, mtime: 1)]
        let snapshot = UsageSnapshot(savedAt: agora, stamps: antigo, events: [])
        var novo = antigo
        novo[raiz] = FileStamp(path: raiz, size: 2, mtime: 2)
        #expect(UsageCache.canReuse(snapshot, stamps: novo))
        novo["/claude/a.jsonl"] = FileStamp(path: "/claude/a.jsonl", size: 2, mtime: 2)
        #expect(!UsageCache.canReuse(snapshot, stamps: novo))
    }

    @Test @MainActor func secaoDeteccaoNaoRefazAProcuraJaFeitaNaSessao() async {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        let varreduras = OSAllocatedUnfairLock(initialState: 0)
        store.detectionScan = {
            varreduras.withLock { $0 += 1 }
            return [ToolDetection(tool: .agy, dataPaths: [], programPaths: ["/fixture/bin/agy"])]
        }
        await store.refreshToolDetectionIfDue()
        await store.refreshToolDetectionIfDue()
        await store.refreshToolDetectionIfDue()
        #expect(varreduras.withLock { $0 } == 1)
    }

    @Test func indicePreguicosoSoMontaNoPrimeiroUso() {
        let montagens = OSAllocatedUnfairLock(initialState: 0)
        let indice = SkillInjectionIndex.lazy {
            montagens.withLock { $0 += 1 }
            return SkillInjectionFixtures.index()
        }
        #expect(montagens.withLock { $0 } == 0)
        #expect(indice.skills(in: SkillInjectionFixtures.lazyDevBody) == ["lazy-dev"])
        _ = indice.skills(in: "outro texto")
        #expect(montagens.withLock { $0 } == 1)
    }

    @Test func marcaDasPastasMudaComSkillNova() throws {
        let raiz = FileManager.default.temporaryDirectory.appendingPathComponent("marca-\(UUID())")
        defer { try? FileManager.default.removeItem(at: raiz) }
        let skills = raiz.appendingPathComponent("skills")
        try FileManager.default.createDirectory(at: skills.appendingPathComponent("a"), withIntermediateDirectories: true)
        let antes = SkillInjectionIndex.fingerprint(containers: [skills])
        #expect(SkillInjectionIndex.fingerprint(containers: [skills]) == antes)
        // Comando git dentro de um repositorio de skills nao conta como mudanca de skill.
        try FileManager.default.createDirectory(
            at: skills.appendingPathComponent("a/.git/objects"), withIntermediateDirectories: true)
        let comGit = SkillInjectionIndex.fingerprint(containers: [skills])
        try FileManager.default.createDirectory(
            at: skills.appendingPathComponent("a/.git/objects/novo"), withIntermediateDirectories: true)
        #expect(SkillInjectionIndex.fingerprint(containers: [skills]) == comGit)
        try FileManager.default.createDirectory(at: skills.appendingPathComponent("b"), withIntermediateDirectories: true)
        #expect(SkillInjectionIndex.fingerprint(containers: [skills]) != antes)
    }
}
