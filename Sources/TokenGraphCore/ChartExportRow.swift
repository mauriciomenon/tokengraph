import Foundation

/// Linha do exportador em lote: um grafico com periodo proprio, que sai como
/// arquivo individual ou entra num grupo (varios graficos numa imagem).
public struct ChartExportRow: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var enabled: Bool
    public var kind: ChartKind
    public var preset: PeriodPreset
    public var grouped: Bool
    /// Nome do grupo quando a saida e agrupada; curto, sem espaco.
    public var group: String

    public init(
        id: UUID = UUID(), enabled: Bool = true, kind: ChartKind, preset: PeriodPreset,
        grouped: Bool = false, group: String = ""
    ) {
        self.id = id
        self.enabled = enabled
        self.kind = kind
        self.preset = preset
        self.grouped = grouped
        self.group = group
    }

    /// Tipo aposentado cai em Linha sem perder a linha (o preset ja e tolerante).
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        enabled = try container.decode(Bool.self, forKey: .enabled)
        kind = container.decodeLenient(ChartKind.self, forKey: .kind) ?? .line
        preset = try container.decode(PeriodPreset.self, forKey: .preset)
        grouped = try container.decode(Bool.self, forKey: .grouped)
        group = try container.decode(String.self, forKey: .group)
    }

    /// Padrao de fabrica: seis linhas uteis, todas habilitadas como arquivo
    /// individual (o usuario transforma em grupo quando quiser).
    public static func factoryDefault() -> [ChartExportRow] {
        [
            ChartExportRow(kind: .heatmap, preset: .currentMonth),
            ChartExportRow(kind: .stackedModels, preset: .currentMonth),
            ChartExportRow(kind: .models, preset: .currentMonth),
            ChartExportRow(kind: .line, preset: .last7d),
            ChartExportRow(kind: .modelsVertical, preset: .last7d),
            ChartExportRow(kind: .stackedTools, preset: .last7d)
        ]
    }
}

public extension ExportNaming {
    /// Nome curto de saida do exportador em lote: grafico individual usa o
    /// identificador do tipo; grupo usa o nome do grupo saneado. Sem espacos,
    /// ASCII, carimbo ISO basico — mesmas regras do export de painel.
    static func batchName(kind: ChartKind, group: String, at date: Date = Date()) -> String {
        let sanitized = String(
            group.map { character -> Character in
                let ascii =
                    character.isASCII
                    && (character.isLetter || character.isNumber
                        || character == "-" || character == "_")
                return ascii ? character : "_"
            })
        let stem = sanitized.isEmpty ? kind.rawValue : sanitized
        let stamp = DateFormatter()
        stamp.locale = Locale(identifier: "en_US_POSIX")
        stamp.dateFormat = "yyyy-MM-dd'T'HHmmss"
        return "TokenGraph-\(stem)-\(stamp.string(from: date)).png"
    }
}
