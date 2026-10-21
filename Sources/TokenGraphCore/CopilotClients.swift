import Foundation

extension CopilotLoader {
    /// Cliente que abriu cada sessao (`client_name` do workspace.yaml em
    /// session-state/<sessao>/): github/cli, github/autopilot, hermes-agent...
    /// Vai para o contexto do evento e decide a origem (automacao ou direto).
    static func clientNames(sessionState: URL) -> [String: String] {
        let pastas =
            (try? FileManager.default.contentsOfDirectory(at: sessionState, includingPropertiesForKeys: nil)) ?? []
        var nomes: [String: String] = [:]
        for pasta in pastas {
            guard let texto = try? String(contentsOf: pasta.appendingPathComponent("workspace.yaml"), encoding: .utf8)
            else { continue }
            for linha in texto.split(separator: "\n") where linha.hasPrefix("client_name:") {
                let valor = linha.dropFirst("client_name:".count).trimmingCharacters(in: .whitespaces)
                if !valor.isEmpty { nomes[pasta.lastPathComponent] = valor }
            }
        }
        return nomes
    }
}
