import Foundation

extension DSHLoader {
    struct CacheContext {
        let calendar: Calendar
        let historicalEvents: [TokenEvent]
    }

    static func lerCache(
        _ arquivo: URL, context: CacheContext, transcripts: inout [Chave: TokenEvent],
        eventos: inout [Chave: TokenEvent], avisos: inout [String]
    ) throws {
        var reader = DailyCacheReader(transcripts: transcripts, eventos: eventos, avisos: avisos)
        try reader.read(arquivo, context: context)
        transcripts = reader.transcripts
        eventos = reader.eventos
        avisos = reader.avisos
    }

    private struct DailyBucket {
        let session: String
        let day: String
        let model: String
        let date: Date
        let source: URL
        let calendar: Calendar
    }

    private struct CoverageProof {
        let currentKeys: [String: Chave]
        let groups: [Chave: [TokenEvent]]
    }

    private struct DailyCacheReader {
        var transcripts: [Chave: TokenEvent]
        var eventos: [Chave: TokenEvent]
        var avisos: [String]

        mutating func read(_ arquivo: URL, context: CacheContext) throws {
            guard let objeto = JSONValue.object(try JSONSerialization.jsonObject(with: Data(contentsOf: arquivo))),
                JSONValue.int(objeto["version"]) == 5, let sessoes = JSONValue.object(objeto["sessions"])
            else {
                throw LoaderError.message("DSH: schema de cache diario nao suportado.")
            }
            let chavesAtuais = Dictionary(
                uniqueKeysWithValues: transcripts.compactMap { key, event in event.sourceEventID.map { ($0, key) } })
            let detalhes = UsageMetadataCapture.reconciliationEvents(
                current: Array(transcripts.values),
                historical: context.historicalEvents.filter { $0.tool == .dsh && $0.metadata?.timePrecision == "event" }
            )
            let grupos = Dictionary(grouping: detalhes) { evento in
                chaveCobertura(
                    evento.metadata?.sessionID ?? "", data: evento.date, modelo: evento.model,
                    calendar: context.calendar)
            }
            for (id, valor) in sessoes {
                guard let sessao = JSONValue.object(valor), let dias = JSONValue.object(sessao["days"]) else {
                    continue
                }
                for (dia, valor) in dias {
                    let data = try dataDoBucket(dia, calendar: context.calendar)
                    guard let diario = JSONValue.object(valor),
                        let modelos = JSONValue.object(diario["models"])
                    else {
                        throw LoaderError.message("DSH: bucket diario sem data ou modelos.")
                    }
                    for (modelo, valor) in modelos {
                        guard let uso = JSONValue.object(valor) else {
                            throw LoaderError.message("DSH: bucket diario sem contadores.")
                        }
                        let item = DailyBucket(
                            session: id, day: dia, model: modelo, date: data,
                            source: arquivo, calendar: context.calendar)
                        try consume(uso, item: item, proof: CoverageProof(currentKeys: chavesAtuais, groups: grupos))
                    }
                }
            }
        }

        private mutating func consume(_ uso: [String: Any], item: DailyBucket, proof: CoverageProof) throws {
            var consumo = try evento(uso, data: item.date, modelo: item.model)
            let originalFingerprint = try UsageIdentity.fingerprint(consumo)
            let bucket = chaveCobertura(item.session, data: item.date, modelo: item.model, calendar: item.calendar)
            let medidos = proof.groups[bucket] ?? []
            let chaveAtual = medidos.compactMap { $0.sourceEventID.flatMap { proof.currentKeys[$0] } }.first
            guard try subtract(medidos, from: &consumo, fingerprint: originalFingerprint) else { return }
            let agregadoID = "daily:\(item.session):\(item.day):\(item.model)"
            if consumo.total == 0, let chave = chaveAtual {
                transcripts[chave]?.metadata?.supersededSourceEventIDs = [agregadoID]
                let fingerprints = transcripts[chave]?.metadata?.supersededLegacyFingerprints ?? []
                transcripts[chave]?.metadata?.supersededLegacyFingerprints =
                    fingerprints + [originalFingerprint]
            }
            consumo.metadata?.reconciledResidual = !medidos.isEmpty
            consumo.sourceEventID = agregadoID
            consumo.metadata?.sessionID = item.session
            consumo.metadata?.timePrecision = "day"
            consumo.metadata?.sourcePath = item.source.path
            guard consumo.total > 0 else { return }
            let chave = Chave(sessao: item.session, registro: "\(item.day):\(item.model)")
            if let anterior = eventos[chave],
                (anterior.input, anterior.output, anterior.cache, anterior.total, anterior.model) != (
                    consumo.input, consumo.output, consumo.cache, consumo.total, consumo.model
                ) {
                throw LoaderError.message("DSH: caches diarios divergentes para a mesma sessao.")
            }
            eventos[chave] = consumo
        }

        private mutating func subtract(
            _ medidos: [TokenEvent], from consumo: inout TokenEvent, fingerprint originalFingerprint: String
        ) throws -> Bool {
            if !medidos.isEmpty {
                consumo.metadata?.supersededLegacyFingerprints = [originalFingerprint]
                let entrada = try DatabaseUsage.sum(medidos.map(\.input))
                let saida = try DatabaseUsage.sum(medidos.map(\.output))
                let cache = try DatabaseUsage.sum(medidos.map(\.cache))
                let total = try DatabaseUsage.sum(medidos.map(\.total))
                guard consumo.input >= entrada, consumo.output >= saida, consumo.cache >= cache,
                    consumo.total >= total
                else {
                    let aviso = "DSH: agregado diario menor que mensagens; residual nao reconciliavel."
                    AppLog.loader.error("\(aviso, privacy: .public)")
                    avisos.append(aviso)
                    return false
                }
                consumo.input -= entrada; consumo.output -= saida; consumo.cache -= cache
                consumo.total -= total
                for campo in [
                    \UsageMetadata.reasoningTokens, \UsageMetadata.cacheReadTokens,
                    \UsageMetadata.cacheWriteTokens
                ] {
                    if let valor = consumo.metadata?[keyPath: campo] {
                        let detalhado = try DatabaseUsage.sum(
                            medidos.compactMap { $0.metadata?[keyPath: campo] })
                        consumo.metadata?[keyPath: campo] = valor >= detalhado ? valor - detalhado : nil
                    }
                }
            }
            return true
        }
    }
}
