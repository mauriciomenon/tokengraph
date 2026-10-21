import Foundation

extension UsageStore {
    /// Leitura completa de skills pedida em Ajustes: roda fora da tela, guarda o
    /// resultado e recarrega os paineis de skill com o cache novo.
    public func runSkillDeepScan() async {
        guard !skillDeepScanRunning else { return }
        skillDeepScanRunning = true
        defer { skillDeepScanRunning = false }
        let scanner = skillDeepScanner ?? { try SkillUsageLoader.deepScan() }
        do {
            let relatorio = try await Task.detached(priority: .utility) { try scanner() }.value
            skillDeepScanReport = relatorio
            await ensureSkillEvents(force: true)
        } catch {
            let message = "Falha na leitura completa de skills: \(error.localizedDescription)"
            lastError = [lastError, message].compactMap { $0 }.joined(separator: "\n")
            AppLog.refresh.error("\(message, privacy: .public)")
        }
    }

    /// Ultimo resultado gravado, para Ajustes mostrar ao abrir.
    public func loadLastSkillDeepScan() async {
        guard skillDeepScanReport == nil, skillDeepScanner == nil else { return }
        skillDeepScanReport = await Task.detached(priority: .utility) { SkillUsageLoader.lastDeepScan() }.value
    }
}
