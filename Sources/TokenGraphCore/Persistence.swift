import Foundation

struct FileStamp: Codable, Equatable, Sendable {
    var path: String
    var size: Int64
    var mtime: TimeInterval
    var walSize: Int64?
    var walMtime: TimeInterval?
    var changeTime: TimeInterval?
    var fileIdentity: UInt64?
    var walChangeTime: TimeInterval?
    var walFileIdentity: UInt64?
}

struct UsageSnapshot: Codable, Sendable {
    /// 8: o Codex passou a preencher o modelo das primeiras respostas da
    /// sessao (turn_context vem depois dos primeiros token_count); a
    /// releitura unica abaixo de 8 conserta os eventos ja gravados.
    /// 9: rota/provedor do modelo e o sinal de redirecionamento declarado pela
    /// ferramenta passaram a ser gravados no evento; o id completo da selecao
    /// (rota, dono e build) fica em `qualifiedModel`. A base e recriada abaixo de
    /// 9: esse dado existe apenas na fonte e nao pode ser deduzido dos eventos
    /// antigos.
    /// 10: o agy passou a atribuir o MODELO aos passos (lido da nota de
    /// configuracao do transcript) e o Copilot ganhou loader proprio. Como o
    /// carimbo da varredura so olha os ARQUIVOS aceitos, a mudanca de loader nao
    /// invalidaria o cache sozinha — a versao sobe para forcar a releitura.
    /// 12: chamadas Copilot, sessoes DSH comprimidas e respostas Codex modernas.
    /// 14: releitura unica para reconciliar aliases historicos de mensagens Zcode.
    /// 15: identidades de mensagens Devin pelo node_id do schema atual.
    /// 16: respostas Devin por message_id e horario proprio, sem copias de nodes; precisao herdada explicita.
    /// 17: mensagens MiniMax com identidade de sessao e reconciliacao das copias de snapshots.
    /// 18: proveniencia de horarios, uso bruto da fonte e detalhes tecnicos para validacao do espelho SQLite.
    /// 19: contexto do cliente e do projeto (cwd, git, versao, origem) no registro original.
    static let currentVersion = 19
    /// Leitores sem campo proprio no snapshot: subir a versao aqui rele so aquela ferramenta.
    static let currentReaderVersions: [String: Int] = [
        ToolID.grok.rawValue: GrokLoader.readerVersion,
        ToolID.ccMirror.rawValue: ClaudeLoader.clientReaderVersion,
        ToolID.qcoder.rawValue: ClaudeLoader.clientReaderVersion,
        ToolID.codewhale.rawValue: CodeWhaleLoader.readerVersion,
        ToolID.hermes.rawValue: HermesLoader.readerVersion,
        ToolID.copilot.rawValue: CopilotLoader.readerVersion,
        ToolID.qwen.rawValue: QwenLoader.readerVersion
    ]
    var version: Int = UsageSnapshot.currentVersion
    var savedAt: Date
    var stamps: [String: FileStamp]
    var events: [TokenEvent]
    var failedTools: [String] = []
    var statuses: [ToolStatus]?
    var fileRanges: [String: Range<Int>]?
    var codexModernFiles: Set<String>?
    var devinReaderVersion: Int? = DevinLoader.readerVersion
    var piReaderVersion: Int? = PiLoader.readerVersion
    var agyReaderVersion: Int? = AntigravityCLILoader.readerVersion
    var dshReaderVersion: Int? = DSHLoader.readerVersion
    var codexReaderVersion: Int? = CodexLoader.readerVersion
    /// Versao dos leitores sem campo proprio (Grok, CC Mirror, Qoder, CodeWhale), pela ferramenta.
    var readerVersions: [String: Int]? = UsageSnapshot.currentReaderVersions
    // Manifesto do descritor SQLite; ausente nos caches anteriores.
    var activeEventCount: Int?
    /// Assinatura por linha da fonte do Devin (`row_id` -> "hash|marcas|id"): a proxima
    /// recarga reaproveita o evento das linhas que nao mudaram. Vai para o descritor.
    var devinRows: [String: String]?
    /// Identidades de registros copiados do pai por sessoes filhas do Codex, vistos nesta
    /// leitura: a gravacao aposenta as linhas antigas delas. Nao vai para o disco.
    var replayedCodexIDs: [String] = []
    /// Os eventos vieram das linhas ativas do banco, na ordem de `active_order`
    /// (lido do banco ou recem-gravado). O gravador ainda confere posicao e
    /// identidade de cada trecho antes de reaproveitar; nao vai para o disco.
    var matchesArchive = false
    /// Trechos copiados sem alteracao de um snapshot que correspondia ao
    /// banco: o gravador nao reprocessa esses eventos, so confere e reposiciona
    /// as linhas. Nao vai para o disco.
    var archivedSpans: [ArchivedSpan] = []
    /// Identidade do banco no inicio da leitura (`UsageArchive.contentIdentity`): a gravacao confere dentro
    /// da propria transacao e desiste se o banco foi trocado (o cache do Claude trouxe eventos sem o JSON
    /// bruto, contando com a evidencia daquele banco). Nao vai para o disco.
    var expectedArchive: UInt64?
    /// Eventos soltos da memoria: o banco tem todos e as telas leem os delas pelo historico. Ficam carimbos,
    /// indice do Codex, estados e o resto do descritor; a recarga que precisar reler alguma ferramenta
    /// rele o snapshot do banco (`UsageRefresh.run`). Nao vai para o disco.
    var eventsReleased = false

    /// Solta os eventos (centenas de MB com metadados) quando o snapshot ja e o do banco e tem estados.
    mutating func releaseEvents() {
        guard matchesArchive, statuses != nil, !events.isEmpty else { return }
        events = []
        eventsReleased = true
    }

    struct ArchivedSpan: Sendable, Equatable {
        /// Posicoes no banco (`active_order`) antes desta gravacao.
        let archived: Range<Int>
        /// Posicoes neste snapshot.
        let current: Range<Int>
    }

    private enum CodingKeys: String, CodingKey {
        case version, savedAt, stamps, events, failedTools, statuses, fileRanges
        case codexModernFiles, devinReaderVersion, piReaderVersion, dshReaderVersion, codexReaderVersion
        case agyReaderVersion, activeEventCount, devinRows, readerVersions
    }

    var hasValidFileRanges: Bool {
        // Eventos soltos: o indice foi validado quando eles estavam aqui; volta a valer com o snapshot relido.
        guard let fileRanges, !eventsReleased else { return true }
        var end = 0
        var covered = 0
        for range in fileRanges.values.sorted(by: { $0.lowerBound < $1.lowerBound }) {
            guard range.lowerBound >= 0, range.upperBound <= events.count else { return false }
            if range.isEmpty { continue }
            guard range.lowerBound >= end,
                events[range].allSatisfy({ $0.tool == .codex })
            else { return false }
            covered += range.count
            end = range.upperBound
        }
        return covered == events.lazy.filter { $0.tool == .codex }.count
    }
}
