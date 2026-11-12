import Foundation

extension ZcodeLoader {
    /// Linha de transcript ja lida, antes da deduplicacao entre arquivos.
    struct TranscriptEntry: Sendable {
        let event: TokenEvent
        let session: String
        let message: String?
        let transcriptKey: String?
    }

    /// Arquivos em lotes (granularidade do cancelamento), os maiores primeiro; resultado na ordem por caminho.
    static func parseTranscripts(agents: URL) throws -> [[TranscriptEntry]] {
        let files = try FileWalker.filesChecked(in: agents, extensions: ["jsonl"]).sorted(by: { $0.path < $1.path })
        let slices = ParallelSlices<[TranscriptEntry]>(count: files.count)
        let sizes = files.map { (try? $0.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0 }
        let order = files.indices.sorted { sizes[$0] > sizes[$1] }
        var start = 0
        while start < order.count {
            try Task.checkCancellation()
            let base = start
            let end = min(base + ClaudeLoader.readBatch, order.count)
            DispatchQueue.concurrentPerform(iterations: end - base) { offset in
                let index = order[base + offset]
                slices.store(Result { try entries(in: files[index]) }, at: index)
            }
            start = end
        }
        try Task.checkCancellation()
        return try slices.values()
    }

    static func entries(in file: URL) throws -> [TranscriptEntry] {
        var result: [TranscriptEntry] = []
        var currentModel = ""
        try FileWalker.forEachJSONL(in: file) { line in
            // `try`: o erro de JSON chega ao leitor, que tolera a ultima linha incompleta.
            guard let object = JSONValue.object(try JSONSerialization.jsonObject(with: Data(line.utf8))) else {
                throw LoaderError.message("Zcode: transcript com JSON invalido.")
            }
            guard var event = try process(line: object, currentModel: &currentModel) else { return }
            let payload = JSONValue.object(object["payload"]) ?? [:]
            let message =
                JSONValue.string(payload["assistantMessageId"])
                ?? JSONValue.string(payload["assistant_message_id"])
                ?? JSONValue.string(object["assistantMessageId"])
                ?? JSONValue.string(object["assistant_message_id"])
            let session = JSONValue.string(object["sessionId"]) ?? "arquivo:" + file.path
            event.metadata?.sessionID = JSONValue.string(object["sessionId"])
            event.metadata?.sourcePath = file.path
            event.sourceEventID = message ?? JSONValue.string(object["id"]).map { "\(session):\($0)" }
            let key = JSONValue.string(object["id"]).map { "\(session)/\($0)" }
            result.append(TranscriptEntry(event: event, session: session, message: message, transcriptKey: key))
        }
        return result
    }
}
