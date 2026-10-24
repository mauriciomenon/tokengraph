import Foundation
import os

// Claude Code grava um envelope por content_block_stop e replica o uso final
// da resposta nos blocos. Esses horarios pertencem aos blocos, nao ao message_delta.
enum ClaudeResponseCopies {
    typealias Entry = (signature: Signature, event: TokenEvent)

    /// Fusao por resposta (ferramenta + id), so em memoria: o resumo dos blocos (hash SipHash de 64 bits
    /// por processo) e o evento pronto, sem o JSON bruto (`slim`). Guardar os blocos inteiros custava
    /// centenas de MB; o resumo basta para saber que a resposta nao mudou.
    /// Duas fases: a leitura deixa as entradas em `pending` (por ferramenta); so `commit`, depois de uma
    /// gravacao aplicada no banco com a leitura daquela ferramenta aceita, as passa para `committed`, a
    /// unica fonte de acertos. Assim um evento sem o bruto so volta se o banco ja tem a evidencia.
    /// Os acertos valem so para o mesmo arquivo de banco (inode): banco trocado ou sumido com o app aberto
    /// (outra instancia, backup restaurado a mao, recuperacao) pode nao ter a evidencia deles.
    struct State {
        var committed: [String: Entry] = [:]
        var pending: [String: [String: Entry]] = [:]
        var archive: UInt64?

        /// Inicio de uma passada: sobras pendentes (passada abortada, leitura fora da recarga) saem, e os
        /// acertos so continuam se o banco e o mesmo da ultima gravacao aplicada.
        mutating func begin(archive current: UInt64?) {
            pending.removeAll()
            if current == nil || current != archive { committed.removeAll() }
        }

        mutating func commit(excluding failed: Set<String>, archive current: UInt64?) {
            for (tool, entries) in pending where !failed.contains(tool) {
                committed = committed.filter { !$0.key.hasPrefix(tool + "|") }.merging(entries) { _, new in new }
            }
            pending.removeAll()
            archive = current
        }
    }
    private static let cache = OSAllocatedUnfairLock(initialState: State())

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

    static func events(_ records: [Record], tool: ToolID) throws -> [TokenEvent] {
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
        let previous = cache.withLock { $0.committed }
        var current: [String: Entry] = [:]
        // Um pool por resposta: a fusao interpreta e gera JSON pelo Foundation, e sem drenar aqui esse lixo
        // so saia no fim da recarga inteira (~335 MB no Claude deste Mac).
        let events = groups.map { grupo in autoreleasepool {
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
                if let key { current[key] = (signature, slim(merged)) }
                return merged
            } catch {
                let motivo = error.localizedDescription
                AppLog.loader.notice("Claude: resposta divergente contada uma vez: \(motivo, privacy: .public)")
                return grupo.max { $0.event.total < $1.event.total }!.event
            }
        } }
        // So as respostas desta leitura ficam, pendentes ate a gravacao (leitura vazia tambem: fontes
        // apagadas soltam as entradas antigas); as das outras ferramentas (CC Mirror, Qoder) continuam.
        let fresh = current
        cache.withLock { $0.pending[tool.rawValue] = fresh }
        return events
    }

    static func begin(archive: UInt64?) {
        cache.withLock { $0.begin(archive: archive) }
    }

    /// Gravacao aplicada no banco: as leituras pendentes das ferramentas aceitas viram a base dos acertos
    /// (substituindo as entradas antigas delas). Ferramenta com falha de leitura fica de fora: os eventos
    /// novos dela foram descartados e nao estao no banco.
    static func commit(excluding failed: Set<String>, archive: UInt64?) {
        cache.withLock { $0.commit(excluding: failed, archive: archive) }
    }

    /// Sem gravacao aplicada (falha, cancelamento, outra instancia): as leituras pendentes saem. As ja
    /// confirmadas continuam validas, o banco tem a evidencia delas.
    static func discardPending() {
        cache.withLock { $0.pending.removeAll() }
    }

    /// Banco substituido (recuperacao de backup): pode faltar ali a evidencia das respostas confirmadas.
    static func forgetAll() {
        cache.withLock { $0 = State() }
    }

    /// Evento guardado no cache sem o JSON bruto (~100 MB no Claude): o acerto so acontece para resposta
    /// ja gravada no banco (`commit`), que conserva a evidencia que ja tem quando o evento volta sem ela.
    /// A origem, que depende do bruto, sai calculada antes.
    static func slim(_ event: TokenEvent) -> TokenEvent {
        var result = event
        if let origin = UsageOrigin.classify(event).stored { result.metadata?.usageOrigin = origin }
        result.dropRawEvidence()
        return result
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
