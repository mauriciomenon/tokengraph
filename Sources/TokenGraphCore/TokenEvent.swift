import Foundation

public struct UsageMetadata: Sendable, Hashable, Codable {
    public var reasoningTokens: Int?
    public var reasoningEffort: String?
    public var cacheReadTokens: Int?
    public var cacheWriteTokens: Int?
    public var requestedModel: String?
    public var sessionModel: String?
    public var effectiveModel: String?
    public var modelOrigin: String?
    public var modelResolution: ModelResolution?
    public var sessionID: String?
    public var threadID: String?
    public var turnID: String?
    public var requestID: String?
    public var sourcePath: String?
    public var timePrecision: String?
    public var eventDateField: String?
    public var sourceTimestampsJSON: String?
    public var durationMilliseconds: Double?
    public var cost: String?
    public var currency: String?
    public var rawUsageJSON: String?
    public var sourceUsageJSON: String?
    public var supersededSourceEventIDs: [String]?
    public var supersededLegacyFingerprints: [String]?
    public var supersededLegacySourcePaths: [String]?
    public var reconciledResidual: Bool?

    public init() {}
}

public struct ModelResolution: Sendable, Hashable, Codable {
    public var canonicalModel: String
    public var basis: String
    public var evidence: String
    public var ruleVersion: Int = 1
}

public struct TokenEvent: Sendable, Hashable, Codable {
    public var date: Date
    public var tool: ToolID
    public var model: String
    public var input: Int
    public var output: Int
    public var cache: Int
    public var total: Int
    /// Rota ou provedor que a ferramenta gravou junto do consumo (por exemplo
    /// `nvidia`, `openrouter`, `siliconflow`). A identidade de um modelo e por
    /// provedor mais nome: o mesmo id pode apontar para modelos diferentes em
    /// provedores diferentes, entao a rota nao pode ser descartada na leitura.
    public var provider: String?
    /// Id completo como a ferramenta gravou na selecao do modelo, com rota, dono
    /// e build (por exemplo `nvidia/deepseek-ai/deepseek-v4-flash-0731`), quando
    /// o consumo traz apenas o nome curto. Fica separado de `model` de proposito:
    /// guardar a evidencia nao muda o rotulo exibido.
    public var qualifiedModel: String?
    /// Verdadeiro quando a propria ferramenta declarou ter resolvido o pedido em
    /// outro modelo. E a evidencia de redirecionamento que o registro traz; nulo
    /// quando nao ha informacao no registro.
    public var modelFallback: Bool?
    /// Identidade da resposta declarada pela fonte, usada para deduplicar copias.
    public var sourceEventID: String?
    private var metadataStorage: MetadataStorage?
    public var metadata: UsageMetadata? {
        get {
            if case .value(let value)? = metadataStorage { return value }
            return nil
        }
        set { metadataStorage = newValue.map(MetadataStorage.value) }
    }

    private enum CodingKeys: String, CodingKey {
        case date, tool, model, input, output, cache, total
        case provider, qualifiedModel, modelFallback, sourceEventID
        case metadataStorage = "metadata"
    }

    // Indirecao conserva semantica de valor sem reservar metadata vazia por evento.
    private indirect enum MetadataStorage: Sendable, Hashable, Codable {
        case value(UsageMetadata)

        init(from decoder: Decoder) throws {
            self = .value(try UsageMetadata(from: decoder))
        }

        func encode(to encoder: Encoder) throws {
            switch self {
            case .value(let value): try value.encode(to: encoder)
            }
        }
    }

    /// Tira da memoria o JSON bruto da fonte (a maior parte do tamanho do evento).
    /// So para o snapshot exibido: o banco funde metadados por chave e preserva
    /// as chaves ausentes ao regravar, entao a evidencia continua no SQLite.
    /// `sourceTimestampsJSON` fica: a validacao da gravacao confere a data do
    /// evento contra ele (`eventDateField`) e ele e pequeno.
    mutating func dropRawEvidence() {
        guard var value = metadata, value.rawUsageJSON != nil || value.sourceUsageJSON != nil else { return }
        value.rawUsageJSON = nil
        value.sourceUsageJSON = nil
        metadata = value
    }

    /// Eventos so para as telas (nunca regravados): ficam apenas os campos de
    /// metadata que a exibicao le, para resolver o nome do modelo.
    mutating func keepDisplayMetadataOnly() {
        guard let value = metadata else { return }
        guard value.effectiveModel != nil || value.timePrecision != nil else {
            metadata = nil
            return
        }
        var display = UsageMetadata()
        display.effectiveModel = value.effectiveModel
        display.timePrecision = value.timePrecision
        metadata = display
    }

    public init(
        date: Date, tool: ToolID, model: String = "", input: Int, output: Int, cache: Int = 0, total: Int,
        provider: String? = nil, qualifiedModel: String? = nil, modelFallback: Bool? = nil,
        sourceEventID: String? = nil, metadata: UsageMetadata? = nil
    ) {
        self.date = date
        self.tool = tool
        self.model = model
        self.input = input
        self.output = output
        self.cache = cache
        self.total = total
        self.provider = provider
        self.qualifiedModel = qualifiedModel
        self.modelFallback = modelFallback
        self.sourceEventID = sourceEventID
        self.metadataStorage = metadata.map(MetadataStorage.value)
    }
}
