import Foundation

extension CopilotLoader {
    static func readShutdowns(_ file: URL, warnings: inout [String]) throws -> [String: Record] {
        var snapshots: [String: Record] = [:]
        var session = file.deletingLastPathComponent().lastPathComponent
        var start: Date?
        try FileWalker.forEachJSONL(in: file) { line in
            // `try`: o erro de JSON chega ao leitor, que tolera a ultima linha incompleta.
            guard let data = line.data(using: .utf8),
                let record = JSONValue.object(try JSONSerialization.jsonObject(with: data)) else {
                throw LoaderError.message("Copilot: JSON invalido em \(file.lastPathComponent).")
            }
            guard let type = JSONValue.string(record["type"]),
                let payload = JSONValue.object(record["data"])
            else { return }
            if type == "session.start" || type == "session.resume" {
                session = JSONValue.string(payload["sessionId"]) ?? session
                start =
                    JSONValue.date(payload["startTime"]) ?? JSONValue.date(payload["resumeTime"])
                    ?? JSONValue.date(record["timestamp"])
            }
            guard type == "session.shutdown" else { return }
            guard let end = JSONValue.date(record["timestamp"]),
                let metrics = JSONValue.object(payload["modelMetrics"])
            else {
                warnings.append("Shutdown sem data ou metricas legiveis.")
                return
            }
            let segmentStart = start ?? JSONValue.date(payload["sessionStartTime"])
            for (model, value) in metrics {
                guard let metric = JSONValue.object(value),
                    let usage = JSONValue.object(metric["usage"])
                else { continue }
                guard
                    var event = try event(
                        date: end, model: model,
                        input: counter(usage["inputTokens"]), output: counter(usage["outputTokens"]),
                        cache: sum(counter(usage["cacheReadTokens"]), counter(usage["cacheWriteTokens"])))
                else { continue }
                let key = "\(session):\(segmentStart?.timeIntervalSince1970 ?? end.timeIntervalSince1970):\(model)"
                event.sourceEventID = "shutdown:\(key)"
                event.metadata = try UsageMetadataCapture.capture(
                    usage: usage, record: payload, model: model, source: file, precision: "segment")
                event.metadata?.sessionID = session
                if let segmentStart {
                    event.metadata?.durationMilliseconds = max(0, end.timeIntervalSince(segmentStart) * 1000)
                }
                if snapshots[key].map({ $0.event.date > end }) != true {
                    snapshots[key] = Record(session: session, event: event, start: segmentStart)
                }
            }
        }
        return snapshots
    }

}
