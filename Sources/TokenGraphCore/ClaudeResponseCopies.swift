import Foundation
import os

// Claude Code grava um envelope por content_block_stop e replica o uso final
// da resposta nos blocos. Esses horarios pertencem aos blocos, nao ao message_delta.
enum ClaudeResponseCopies {
    /// Fusao da ultima recarga por resposta (ferramenta + id), so em memoria: o resumo dos blocos
    /// (hash SipHash de 64 bits por processo) e o evento pronto. Guardar os blocos inteiros custava
    /// centenas de MB; o resumo basta para saber que a resposta nao mudou.
    private static let mergedCache = OSAllocatedUnfairLock(
        initialState: [String: (signature: Signature, event: TokenEvent)]())

    /// Resumo dos blocos de uma resposta: hash SipHash de 64 bits por processo, mais a quantidade de
    /// blocos e a soma dos tokens. Uma colisao do hash so passa se as outras duas tambem baterem.
    struct Signature: Sendable, Equatable {
        let hash: Int
        let count: Int
        let tokens: Int

        init(_ records: [Record]) {
            hash = records.hashValue
            count = records.count
            tokens = records.reduce(0) { $0 &+ $1.event.total }
        }
    }

    struct Record: Sendable, Hashable {
        var event: TokenEvent
        let usage: Data
        let blockIndex: Int?
        let timestamp: String
        let thinkingDuration: Double?
        var envelopeUUID: String?

        init(event: TokenEvent, usage: [String: Any], object: [String: Any]) throws {
            self.event = event
            self.usage = try JSONSerialization.data(withJSONObject: usage, options: [.sortedKeys])
            envelopeUUID = JSONValue.string(object["uuid"])
            if let value = object["apiBlockIndex"] {
                guard let index = JSONValue.int(value), index >= 0 else {
                    throw LoaderError.message("Claude: indice do bloco invalido.")
                }
                blockIndex = index
            } else {
                blockIndex = nil
            }
            timestamp = (object["timestamp"] as? String) ?? ""
            guard blockIndex == nil || JSONValue.date(timestamp) != nil else {
                throw LoaderError.message("Claude: bloco sem horario original valido.")
            }
            if let value = object["thinkingDurationMs"] {
                let duration = (value as? NSNumber)?.doubleValue ?? (value as? String).flatMap(Double.init)
                guard let duration, duration.isFinite, duration >= 0,
                      JSONValue.bool(value) == nil else {
                    throw LoaderError.message("Claude: duracao do bloco invalida.")
                }
                thinkingDuration = duration
            } else {
                thinkingDuration = nil
            }
        }

        var evidence: [String: Any] {
            var result: [String: Any] = ["timestamp": timestamp]
            if let blockIndex { result["apiBlockIndex"] = blockIndex }
            if let thinkingDuration { result["thinkingDurationMs"] = thinkingDuration }
            if let envelopeUUID { result["uuid"] = envelopeUUID }
            return result
        }
    }

    static func events(_ records: [Record]) throws -> [TokenEvent] {
        var identities: [String: Int] = [:]
        var groups: [[Record]] = []
        for record in records {
            if let id = record.event.sourceEventID, let position = identities[id] {
                groups[position].append(record)
            } else {
                if let id = record.event.sourceEventID { identities[id] = groups.count }
                groups.append([record])
            }
        }
        // Uma resposta com blocos divergentes nao derruba a leitura inteira do
        // Claude (todo o historico sumia por um registro). Ela entra UMA vez, com
        // o bloco de maior uso (o final do streaming), e fica no log.
        let previous = mergedCache.withLock { $0 }
        var current: [String: (signature: Signature, event: TokenEvent)] = [:]
        let events = groups.map { grupo in
            do {
                // Resposta com os mesmos blocos da recarga anterior: o resultado e o mesmo, sem refazer a
                // fusao dos metadados (codificar e decodificar JSON por bloco era o custo do leitor).
                let key = grupo[0].event.sourceEventID.map { grupo[0].event.tool.rawValue + "|" + $0 }
                let signature = Signature(grupo)
                if let key, let hit = previous[key], hit.signature == signature {
                    current[key] = hit
                    return hit.event
                }
                let merged = try response(grupo)
                if let key { current[key] = (signature, merged) }
                return merged
            } catch {
                let motivo = error.localizedDescription
                AppLog.loader.notice("Claude: resposta divergente contada uma vez: \(motivo, privacy: .public)")
                return grupo.max { $0.event.total < $1.event.total }!.event
            }
        }
        // So as respostas desta leitura ficam; as das outras ferramentas que usam a mesma fusao
        // (CC Mirror, Qoder) continuam.
        if let tool = records.first?.event.tool.rawValue {
            // Filtra e junta dentro do mesmo lock: outra leitura em paralelo nao perde as entradas dela.
            let fresh = current
            mergedCache.withLock { cache in
                cache = cache.filter { !$0.key.hasPrefix(tool + "|") }.merging(fresh) { _, new in new }
            }
        }
        return events
    }

    private static func response(_ records: [Record]) throws -> TokenEvent {
        let first = records[0]
        guard records.allSatisfy({ $0.blockIndex != nil }) else {
            guard records.allSatisfy({ $0.blockIndex == nil }) else {
                throw LoaderError.message("Claude: identidade com evidencia de blocos incompleta.")
            }
            for record in records.dropFirst() {
                try UsageIdentity.validateCopies(first.event, record.event)
                guard record.usage == first.usage else {
                    throw LoaderError.message("Claude: detalhes de uso divergentes para a mesma resposta.")
                }
            }
            return first.event
        }
        var blocks: [Int: Record] = [:]
        for record in records {
            let index = record.blockIndex!
            if let previous = blocks[index] {
                try validateBlocks(previous, record)
                try UsageIdentity.validateCopies(previous.event, record.event)
                guard previous.usage == record.usage, previous.thinkingDuration == record.thinkingDuration,
                      previous.envelopeUUID == nil || record.envelopeUUID == nil
                        || previous.envelopeUUID == record.envelopeUUID else {
                    throw LoaderError.message("Claude: evidencia divergente para o mesmo bloco.")
                }
                var preserved = previous
                preserved.event.metadata = try UsageMetadataCapture.preservingMetadata(
                    previous.event.metadata, current: record.event.metadata)
                preserved.envelopeUUID = record.envelopeUUID ?? previous.envelopeUUID
                blocks[index] = preserved
            } else {
                if !blocks.isEmpty { try validateBlocks(first, record) }
                blocks[index] = record
            }
        }
        let ordered = blocks.sorted { $0.key < $1.key }.map(\.value)
        for (index, record) in ordered.enumerated() {
            guard record.blockIndex == index, index == 0 || record.event.date >= ordered[index - 1].event.date else {
                throw LoaderError.message("Claude: blocos ausentes ou horarios fora da ordem da resposta.")
            }
        }
        return try annotated(ordered)
    }

    private static func validateBlocks(_ previous: Record, _ current: Record) throws {
        let left = previous.event.metadata
        let right = current.event.metadata
        guard previous.event.sourceEventID != nil, previous.event.model == current.event.model,
              !previous.event.model.isEmpty, left?.sessionID != nil, left?.sessionID == right?.sessionID,
              left?.requestID == right?.requestID,
              left?.sourcePath != nil, left?.sourcePath == right?.sourcePath,
              previous.usage == current.usage else {
            throw LoaderError.message("Claude: contexto ou uso divergente entre blocos da mesma resposta.")
        }
        var comparable = current.event
        // A diferenca de data e comprovada por indices distintos; os demais
        // contratos de consumo continuam validados pelo comparador comum.
        comparable.date = previous.event.date
        try UsageIdentity.validateCopies(previous.event, comparable)
    }

    private static func annotated(_ blocks: [Record]) throws -> TokenEvent {
        var event = blocks.last!.event
        var metadata: UsageMetadata?
        for block in blocks {
            metadata = try UsageMetadataCapture.preservingMetadata(metadata, current: block.event.metadata)
        }
        guard var metadata else { throw LoaderError.message("Claude: bloco sem metadados de origem.") }
        let evidence = blocks.map(\.evidence)
        var timestamps = metadata.sourceTimestampsJSON.flatMap { JSONValue.parse(Data($0.utf8)) }
            .flatMap(JSONValue.object) ?? [:]
        timestamps["claudeBlocks"] = evidence
        metadata.sourceTimestampsJSON = try json(timestamps)
        var raw = metadata.rawUsageJSON.flatMap { JSONValue.parse(Data($0.utf8)) }
            .flatMap(JSONValue.object) ?? [:]
        var context = JSONValue.object(raw["recordMetadata"]) ?? [:]
        context["claudeBlocks"] = evidence
        raw["recordMetadata"] = context
        let annotatedRaw = try json(raw)
        guard annotatedRaw.utf8.count <= UsageMetadataCapture.rawUsageLimit else {
            throw LoaderError.message("Claude: evidencia dos blocos excede o limite de 64 KiB.")
        }
        metadata.rawUsageJSON = annotatedRaw
        metadata.timePrecision = "segment"
        event.metadata = metadata
        return event
    }

    private static func json(_ object: [String: Any]) throws -> String {
        String(data: try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]), encoding: .utf8)!
    }
}
