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
    /// Origem do uso (`UsageOrigin.stored`): ausente vale uso direto.
    public var usageOrigin: String?

    public init() {}

    private enum CodingKeys: String, CodingKey {
        case reasoningTokens, reasoningEffort, cacheReadTokens, cacheWriteTokens, requestedModel, sessionModel
        case effectiveModel, modelOrigin, modelResolution, sessionID, threadID, turnID, requestID, sourcePath
        case timePrecision, eventDateField, sourceTimestampsJSON, durationMilliseconds, cost, currency
        case rawUsageJSON, sourceUsageJSON, supersededSourceEventIDs, supersededLegacyFingerprints
        case supersededLegacySourcePaths, reconciledResidual, usageOrigin
    }

    /// `sourceUsageJSON` igual a `rawUsageJSON` (todo registro lido de uma fonte) e gravado so uma vez:
    /// `null` ou ausente no JSON significa igual ao bruto. Ler restaura os dois campos.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        reasoningTokens = try container.decodeIfPresent(Int.self, forKey: .reasoningTokens)
        reasoningEffort = try container.decodeIfPresent(String.self, forKey: .reasoningEffort)
        cacheReadTokens = try container.decodeIfPresent(Int.self, forKey: .cacheReadTokens)
        cacheWriteTokens = try container.decodeIfPresent(Int.self, forKey: .cacheWriteTokens)
        requestedModel = try container.decodeIfPresent(String.self, forKey: .requestedModel)
        sessionModel = try container.decodeIfPresent(String.self, forKey: .sessionModel)
        effectiveModel = try container.decodeIfPresent(String.self, forKey: .effectiveModel)
        modelOrigin = try container.decodeIfPresent(String.self, forKey: .modelOrigin)
        modelResolution = try container.decodeIfPresent(ModelResolution.self, forKey: .modelResolution)
        sessionID = try container.decodeIfPresent(String.self, forKey: .sessionID)
        threadID = try container.decodeIfPresent(String.self, forKey: .threadID)
        turnID = try container.decodeIfPresent(String.self, forKey: .turnID)
        requestID = try container.decodeIfPresent(String.self, forKey: .requestID)
        sourcePath = try container.decodeIfPresent(String.self, forKey: .sourcePath)
        timePrecision = try container.decodeIfPresent(String.self, forKey: .timePrecision)
        eventDateField = try container.decodeIfPresent(String.self, forKey: .eventDateField)
        sourceTimestampsJSON = try container.decodeIfPresent(String.self, forKey: .sourceTimestampsJSON)
        durationMilliseconds = try container.decodeIfPresent(Double.self, forKey: .durationMilliseconds)
        cost = try container.decodeIfPresent(String.self, forKey: .cost)
        currency = try container.decodeIfPresent(String.self, forKey: .currency)
        rawUsageJSON = try container.decodeIfPresent(String.self, forKey: .rawUsageJSON)
        sourceUsageJSON = try container.decodeIfPresent(String.self, forKey: .sourceUsageJSON) ?? rawUsageJSON
        supersededSourceEventIDs = try container.decodeIfPresent([String].self, forKey: .supersededSourceEventIDs)
        supersededLegacyFingerprints = try container.decodeIfPresent([String].self, forKey: .supersededLegacyFingerprints)
        supersededLegacySourcePaths = try container.decodeIfPresent([String].self, forKey: .supersededLegacySourcePaths)
        reconciledResidual = try container.decodeIfPresent(Bool.self, forKey: .reconciledResidual)
        usageOrigin = try container.decodeIfPresent(String.self, forKey: .usageOrigin)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(reasoningTokens, forKey: .reasoningTokens)
        try container.encodeIfPresent(reasoningEffort, forKey: .reasoningEffort)
        try container.encodeIfPresent(cacheReadTokens, forKey: .cacheReadTokens)
        try container.encodeIfPresent(cacheWriteTokens, forKey: .cacheWriteTokens)
        try container.encodeIfPresent(requestedModel, forKey: .requestedModel)
        try container.encodeIfPresent(sessionModel, forKey: .sessionModel)
        try container.encodeIfPresent(effectiveModel, forKey: .effectiveModel)
        try container.encodeIfPresent(modelOrigin, forKey: .modelOrigin)
        try container.encodeIfPresent(modelResolution, forKey: .modelResolution)
        try container.encodeIfPresent(sessionID, forKey: .sessionID)
        try container.encodeIfPresent(threadID, forKey: .threadID)
        try container.encodeIfPresent(turnID, forKey: .turnID)
        try container.encodeIfPresent(requestID, forKey: .requestID)
        try container.encodeIfPresent(sourcePath, forKey: .sourcePath)
        try container.encodeIfPresent(timePrecision, forKey: .timePrecision)
        try container.encodeIfPresent(eventDateField, forKey: .eventDateField)
        try container.encodeIfPresent(sourceTimestampsJSON, forKey: .sourceTimestampsJSON)
        try container.encodeIfPresent(durationMilliseconds, forKey: .durationMilliseconds)
        try container.encodeIfPresent(cost, forKey: .cost)
        try container.encodeIfPresent(currency, forKey: .currency)
        try container.encodeIfPresent(rawUsageJSON, forKey: .rawUsageJSON)
        // Igual ao bruto vira `null`, nao ausente: ao fundir com a linha ja gravada (json_patch ou mescla em
        // memoria) o `null` apaga um original antigo diferente, como a gravacao anterior substituia o texto.
        if let raw = rawUsageJSON, sourceUsageJSON == raw {
            try container.encodeNil(forKey: .sourceUsageJSON)
        } else {
            try container.encodeIfPresent(sourceUsageJSON, forKey: .sourceUsageJSON)
        }
        try container.encodeIfPresent(supersededSourceEventIDs, forKey: .supersededSourceEventIDs)
        try container.encodeIfPresent(supersededLegacyFingerprints, forKey: .supersededLegacyFingerprints)
        try container.encodeIfPresent(supersededLegacySourcePaths, forKey: .supersededLegacySourcePaths)
        try container.encodeIfPresent(reconciledResidual, forKey: .reconciledResidual)
        try container.encodeIfPresent(usageOrigin, forKey: .usageOrigin)
    }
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

    /// Metadata completa. Nas telas o evento so carrega o modelo efetivo e a precisao do horario
    /// (forma compacta, sem a caixa de ~430 B por evento); ler `metadata` monta a forma completa.
    public var metadata: UsageMetadata? {
        get { metadataStorage?.materialized }
        set { metadataStorage = newValue.map(MetadataStorage.value) }
    }

    /// Modelo efetivo e precisao do horario sem montar a metadata completa.
    var effectiveModel: String? {
        switch metadataStorage {
        case .value(let value)?: value.effectiveModel
        case .display(let effective, _, _)?: effective
        case nil: nil
        }
    }

    var timePrecision: String? {
        switch metadataStorage {
        case .value(let value)?: value.timePrecision
        case .display(_, let precision, _)?: precision
        case nil: nil
        }
    }

    /// Origem gravada (`UsageOrigin.stored`) sem montar a metadata completa.
    var storedUsageOrigin: String? {
        switch metadataStorage {
        case .value(let value)?: value.usageOrigin
        case .display(_, _, let origin)?: origin
        case nil: nil
        }
    }

    /// Tem JSON bruto da fonte (o que `dropRawEvidence` tira), sem montar a metadata completa.
    var hasRawEvidence: Bool {
        guard case .value(let value)? = metadataStorage else { return false }
        return value.rawUsageJSON != nil || value.sourceUsageJSON != nil
    }

    /// Evento das telas: so os campos de metadata que a exibicao consulta.
    mutating func setDisplayMetadata(effectiveModel: String?, timePrecision: String?, usageOrigin: String? = nil) {
        metadataStorage = (effectiveModel == nil && timePrecision == nil && usageOrigin == nil)
            ? nil : .display(effectiveModel: effectiveModel, timePrecision: timePrecision, usageOrigin: usageOrigin)
    }

    private enum CodingKeys: String, CodingKey {
        case date, tool, model, input, output, cache, total
        case provider, qualifiedModel, modelFallback, sourceEventID
        case metadataStorage = "metadata"
    }

    // `value` fica em caixa (semantica de valor sem reservar metadata vazia por evento); `display` e
    // pequeno e fica dentro do proprio evento. Duas formas do mesmo conteudo sao iguais.
    private enum MetadataStorage: Sendable, Hashable, Codable {
        indirect case value(UsageMetadata)
        case display(effectiveModel: String?, timePrecision: String?, usageOrigin: String?)

        var materialized: UsageMetadata {
            switch self {
            case .value(let value): return value
            case .display(let effective, let precision, let origin):
                var value = UsageMetadata()
                value.effectiveModel = effective
                value.timePrecision = precision
                value.usageOrigin = origin
                return value
            }
        }

        init(from decoder: Decoder) throws {
            self = .value(try UsageMetadata(from: decoder))
        }

        func encode(to encoder: Encoder) throws {
            try materialized.encode(to: encoder)
        }

        static func == (lhs: Self, rhs: Self) -> Bool { lhs.materialized == rhs.materialized }

        func hash(into hasher: inout Hasher) { materialized.hash(into: &hasher) }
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

    public init(
        date: Date, tool: ToolID, model: String = "", input: Int, output: Int, cache: Int = 0, total: Int,
        provider: String? = nil, qualifiedModel: String? = nil, modelFallback: Bool? = nil,
        sourceEventID: String? = nil, metadata: UsageMetadata? = nil
    ) {
        self.date = date
        self.tool = tool
        // Texto de prompt ou JSON como "modelo" e erro do leitor: modelo desconhecido fica vazio.
        if ModelNameCheck.isPlausible(model) {
            self.model = model
        } else {
            self.model = ""
            // O texto descartado pode ser prompt do usuario: o log leva so o tamanho, nunca o conteudo.
            let tamanho = model.count
            AppLog.loader.error(
                "\(tool.rawValue, privacy: .public): nome de modelo descartado (\(tamanho, privacy: .public) car.)")
        }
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

/// Cada evento lido do banco traz copias proprias de textos que se repetem em dezenas de milhares
/// de linhas (modelo, caminho da fonte, sessao). Guardar uma copia so por valor corta centenas de MB.
struct StringInterner {
    private var table: [String: String] = [:]

    mutating func callAsFunction(_ text: String?) -> String? {
        guard let text, text.utf8.count > 15 else { return text }  // ate 15 bytes o Swift guarda sem alocar
        if let known = table[text] { return known }
        table[text] = text
        return text
    }

    mutating func callAsFunction(_ text: String) -> String { self(Optional(text)) ?? text }
}

extension TokenEvent {
    mutating func intern(with interner: inout StringInterner) {
        model = interner(model)
        provider = interner(provider)
        qualifiedModel = interner(qualifiedModel)
        switch metadataStorage {
        case nil: return
        case .display(let effective, let precision, let origin)?:
            metadataStorage = .display(
                effectiveModel: interner(effective), timePrecision: interner(precision), usageOrigin: interner(origin))
            return
        case .value?: break
        }
        guard var value = metadata else { return }
        value.reasoningEffort = interner(value.reasoningEffort)
        value.requestedModel = interner(value.requestedModel)
        value.sessionModel = interner(value.sessionModel)
        value.effectiveModel = interner(value.effectiveModel)
        value.modelOrigin = interner(value.modelOrigin)
        value.sessionID = interner(value.sessionID)
        value.threadID = interner(value.threadID)
        value.sourcePath = interner(value.sourcePath)
        value.timePrecision = interner(value.timePrecision)
        value.eventDateField = interner(value.eventDateField)
        value.currency = interner(value.currency)
        value.usageOrigin = interner(value.usageOrigin)
        metadata = value
    }
}
