import Foundation

/// Atualizacao automatica em segundo plano: recarga leve por stamps (sem
/// varredura de programas, sem Cursor remoto) em prioridade utility, com
/// piso de 10 minutos e minimo adaptativo pelo tempo de varredura medido
/// (se o passe demorar, o intervalo minimo sobe sozinho).
extension UsageStore {
    /// Minimo efetivo em minutos: 10 de piso; se a ultima varredura leve
    /// demorar mais que 1/6 do intervalo escolhido, o piso sobe para
    /// garantir folga (regra: intervalo >= varredura * 6).
    public func effectiveAutoRefreshFloor() -> Int {
        let measured = Int(ceil((lastScanDuration ?? 0) * 6 / 60))
        return max(10, measured)
    }

    /// Padrao quando o usuario nunca escolheu: 1 h.
    public static let defaultAutoRefreshMinutes = 60

    public var effectiveAutoRefreshMinutes: Int? {
        let chosen = settings.autoRefreshMinutes ?? Self.defaultAutoRefreshMinutes
        guard chosen > 0 else { return nil }
        return max(chosen, effectiveAutoRefreshFloor())
    }

    /// Dispara uma recarga leve em baixa prioridade. O guard de reentrada
    /// (isRefreshingDisk) protege de sobreposicao com o botao e o bootstrap;
    /// o passe de stamps e a leitura diferencial rodam dentro do
    /// performRefresh em task de fundo.
    public func runAutoRefresh() async {
        guard !isRefreshingDisk else { return }
        await refreshFromDisk(force: false, refreshRemote: false)
    }
}
