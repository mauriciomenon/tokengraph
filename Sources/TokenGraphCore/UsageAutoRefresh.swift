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
    public func runAutoRefresh(now: Date = Date()) async {
        guard !isRefreshingDisk else { return }
        // Varias janelas (Cmd+N) tem cada uma seu laco: sem isto, N janelas = N recargas por intervalo.
        // Folga de 10% para o laco que acordou um pouco antes do intervalo cheio. Relogio atrasado
        // (decorrido negativo) nao segura a recarga.
        if let last = lastAutoRefreshStart, let minutes = effectiveAutoRefreshMinutes {
            let decorrido = now.timeIntervalSince(last)
            if decorrido >= 0, decorrido < Double(minutes) * 60 * 0.9 { return }
        }
        lastAutoRefreshStart = now
        // App aberto por dias: com intervalo de procura nos Ajustes, a recarga que passar do prazo
        // procura de novo. "A cada abertura" (0) nao procura na recarga automatica.
        if settings.toolDetectionDays > 0, isToolDetectionDue(now: now) { pendingDetectionRefresh = true }
        await refreshFromDisk(force: false, refreshRemote: false)
    }
}
