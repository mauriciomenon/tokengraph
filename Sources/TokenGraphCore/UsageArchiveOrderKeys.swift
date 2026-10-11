import Foundation

extension UsageArchive {
    /// Chave de ordem de cada evento do snapshot no banco (`active_order`).
    ///
    /// A ordem do snapshot e a das ferramentas (`ToolID.allCases`) e, dentro de cada
    /// uma, a da leitura. A chave junta as duas coisas: ferramenta nos bits altos e
    /// posicao dentro da ferramenta nos baixos. Evento novo no fim de uma ferramenta
    /// nao muda a chave de ninguem; so a ferramenta que mudou no meio reposiciona as
    /// proprias linhas. Com uma chave densa (posicao global), qualquer evento novo
    /// deslocava todas as linhas das ferramentas seguintes e o banco reescrevia o
    /// historico inteiro a cada recarga.
    ///
    /// Snapshot fora da ordem das ferramentas (cache legado) cai na posicao global,
    /// que continua crescente e portanto correta.
    static func orderKeys(for events: [TokenEvent]) -> [Int64] {
        var keys: [Int64] = []
        keys.reserveCapacity(events.count)
        var counts = [Int: Int64]()
        var lastRank = -1
        for event in events {
            let rank = toolRank[event.tool, default: 0]
            guard rank >= lastRank else { return events.indices.map(Int64.init) }
            lastRank = rank
            let index = counts[rank, default: 0]
            counts[rank] = index + 1
            keys.append(Int64(rank) << 32 | index)
        }
        return keys
    }

    private static let toolRank: [ToolID: Int] = Dictionary(
        uniqueKeysWithValues: ToolID.allCases.enumerated().map { ($0.element, $0.offset) })
}
