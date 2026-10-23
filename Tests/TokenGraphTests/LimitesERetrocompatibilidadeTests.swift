import Foundation
import Testing
@testable import TokenGraphCore

/// Bordas que derrubavam o app ou que dependem de arquivo gravado por versao antiga.
struct LimitesERetrocompatibilidadeTests {
    @Test func textoDeExatamenteUmaJanelaNaoDerrubaOApp() {
        let trinta = String(repeating: "a", count: SkillInjectionIndex.janela)
        let indice = SkillInjectionFixtures.index()
        for tamanho in [SkillInjectionIndex.janela - 1, SkillInjectionIndex.janela, SkillInjectionIndex.janela + 1] {
            #expect(indice.skills(in: String(repeating: "b", count: tamanho)).isEmpty)
        }
        // Corpo de SKILL.md com exatamente uma janela tambem passa pela montagem.
        let curta = SkillInjectionIndex.parse("---\nname: curta\n---\n" + trinta, nome: "curta")
        #expect(curta.corpo.count == SkillInjectionIndex.janela)
        _ = SkillInjectionIndex.build([curta], pacotes: []).skills(in: trinta)
    }

    @Test func snapshotAntigoComDataDoCursorAindaAbre() throws {
        let antigo: [String: Any] = [
            "version": UsageSnapshot.currentVersion, "savedAt": 1_000.0, "stamps": [String: Any](),
            "events": [Any](), "failedTools": [String](), "cursorSavedAt": 900.0
        ]
        let dados = try JSONSerialization.data(withJSONObject: antigo)
        let lido = try JSONDecoder().decode(UsageSnapshot.self, from: dados)
        #expect(lido.savedAt == Date(timeIntervalSinceReferenceDate: 1_000))
        #expect(lido.events.isEmpty)
    }

    @Test @MainActor func usoRecenteComFimNoFuturoAndaComOTempo() {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        let agora = Date()
        store.events = [TokenEvent(date: agora.addingTimeInterval(-3_600), tool: .codex, model: "m", input: 1, output: 1, total: 2)]
        let futuro = agora.addingTimeInterval(-7 * 86_400)...agora.addingTimeInterval(86_400)
        _ = store.insights(range: futuro, tools: [.codex])
        let chaves = store.memo.keys.filter { $0.hasPrefix("insights|") }
        #expect(chaves.count == 1)
        // A chave do fim no futuro leva a hora atual; com o fim no passado, fica fixa.
        #expect(chaves.first?.hasSuffix("|0") == false)
        let passado = agora.addingTimeInterval(-7 * 86_400)...agora.addingTimeInterval(-60)
        _ = store.insights(range: passado, tools: [.codex])
        #expect(store.memo.keys.contains { $0.hasPrefix("insights|") && $0.hasSuffix("|0") })
    }
}
