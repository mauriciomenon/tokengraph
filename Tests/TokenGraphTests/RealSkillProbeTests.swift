import Foundation
import Testing
@testable import TokenGraphCore

/// Sonda de skills no disco real (so roda com TG_SKILL_PROBE=1): le todas as
/// fontes num cache temporario e imprime as chamadas por ferramenta nos
/// ultimos 30 dias, mais as skills e modelos mais usados.
struct RealSkillProbeTests {
    /// Leitura completa no disco real (so com TG_DEEP_PROBE=1), sobre uma copia do cache.
    @Test func realDeepScanProbe() throws {
        guard ProcessInfo.processInfo.environment["TG_DEEP_PROBE"] == "1" else { return }
        let copia = FileManager.default.temporaryDirectory.appendingPathComponent("deep-probe-\(UUID()).json")
        defer { try? FileManager.default.removeItem(at: copia) }
        try FileManager.default.copyItem(at: SkillUsageLoader.cacheURL, to: copia)
        let relatorio = try SkillUsageLoader.deepScan(
            cacheURL: copia, sources: SkillUsageLoader.sources(), fileSources: SkillUsageLoader.fileSources(injection: SkillUsageLoader.installedInjectionIndex()),
            heavy: SkillUsageLoader.heavySources(injection: SkillUsageLoader.installedInjectionIndex()), mirror: nil)
        print("DEEP segundos \(relatorio.seconds) novas \(relatorio.novas) depois \(relatorio.after)")
        let eventos = try SkillUsageLoader.loadCache(from: copia).events
            .filter { ["zcode", "cursor"].contains($0.tool) }
        let porSkill = Dictionary(grouping: eventos, by: { "\($0.tool)|\($0.skill)" }).mapValues(\.count)
            .sorted { $0.value > $1.value }.prefix(8)
        print("DEEP top \(porSkill.map { "\($0.key)=\($0.value)" })")
    }

    @Test func realSkillProbe() throws {
        guard ProcessInfo.processInfo.environment["TG_SKILL_PROBE"] == "1" else { return }
        let cache = FileManager.default.temporaryDirectory.appendingPathComponent("skill-probe-\(UUID()).json")
        defer { try? FileManager.default.removeItem(at: cache) }
        for fonte in SkillUsageLoader.sources() {
            let tempo = Date()
            let present = fonte.databases.filter { FileManager.default.fileExists(atPath: $0.path) }
            do {
                let lidos = try SkillUsageLoader.read(fonte, databases: present)
                print("PROBE fonte \(fonte.id): \(lidos.count) em \(Date().timeIntervalSince(tempo)) s")
            } catch {
                print("PROBE fonte \(fonte.id): ERRO \(error)")
            }
        }
        for fonte in SkillUsageLoader.fileSources(injection: SkillUsageLoader.installedInjectionIndex()) {
            let tempo = Date()
            var unico = SkillUsageLoader.SkillCache(stamp: nil, events: [], fileStamps: [:])
            _ = try SkillUsageLoader.importFiles(fonte, cache: &unico)
            print("PROBE arquivo \(fonte.id): \(unico.events.count) em \(Date().timeIntervalSince(tempo)) s")
        }
        let inicio = Date()
        let fontes = SkillUsageLoader.fileSources(injection: SkillUsageLoader.installedInjectionIndex())
        let eventos = try SkillUsageLoader.load(
            cacheURL: cache, sources: SkillUsageLoader.sources(), fileSources: fontes)
        let primeira = Date().timeIntervalSince(inicio)
        let inicio2 = Date()
        _ = try SkillUsageLoader.load(cacheURL: cache, sources: SkillUsageLoader.sources(), fileSources: fontes)
        print("PROBE leitura inicial \(primeira) s, segunda \(Date().timeIntervalSince(inicio2)) s")
        let corte = Date().addingTimeInterval(-30 * 86_400)
        let recentes = eventos.filter { $0.date >= corte }
        print("PROBE total \(eventos.count), 30 dias \(recentes.count)")
        let porFerramenta = Dictionary(grouping: recentes, by: \.tool).sorted { $0.value.count > $1.value.count }
        for (tool, lista) in porFerramenta {
            let semModelo = lista.filter(\.model.isEmpty).count
            let top = Dictionary(grouping: lista, by: \.skill).mapValues(\.count)
                .sorted { $0.value > $1.value }.prefix(5).map { "\($0.key)=\($0.value)" }.joined(separator: ", ")
            print("PROBE \(tool): \(lista.count) (sem modelo \(semModelo)) | \(top)")
        }
        let modelos = Dictionary(grouping: recentes, by: \.model).mapValues(\.count)
            .sorted { $0.value > $1.value }.prefix(8).map { "\($0.key.isEmpty ? "(vazio)" : $0.key)=\($0.value)" }
        print("PROBE modelos: \(modelos.joined(separator: ", "))")
        let juntadas = SkillUsageLoader.statsBySkill(SkillUsageLoader.unifyingPluginPrefixes(recentes))
        print("PROBE skills (nomes juntados): \(juntadas.prefix(15).map { "\($0.name)=\($0.calls)" })")
    }
}
