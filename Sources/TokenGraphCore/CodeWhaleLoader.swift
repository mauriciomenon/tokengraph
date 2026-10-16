import Foundation

/// Sessoes `~/.codewhale/sessions/<uuid>.json` (JSON unico, nao JSONL).
/// A fonte so informa `total_tokens` (sem IN/OUT); um evento por sessao com uso.
enum CodeWhaleLoader {
    /// 1: leitor dedicado; o generico ExtraJSONL nao lia este formato.
    static let readerVersion = 1

    static let ignoredFiles: Set<String> = ["session_boot_owners.json"]

    static func load(
        roots: [URL] = UsageSources.stampRoots(for: .codewhale)
    ) throws -> (events: [TokenEvent], detail: String?) {
        var events: [TokenEvent] = []
        var byID: [String: TokenEvent] = [:]
        for root in roots {
            for file in try sessionFiles(in: root) {
                do {
                    guard let event = try event(from: file) else { continue }
                    guard let id = event.sourceEventID else {
                        events.append(event)
                        continue
                    }
                    // Mesma sessao em mais de uma raiz: fica a data mais nova.
                    if let previous = byID[id], previous.date >= event.date { continue }
                    byID[id] = event
                } catch {
                    // Arquivo quebrado nao derruba as outras sessoes.
                    let path = file.path
                    let reason = error.localizedDescription
                    AppLog.loader.error(
                        "CodeWhale: sessao ilegivel em \(path, privacy: .public): \(reason, privacy: .public)"
                    )
                }
            }
        }
        events.append(contentsOf: byID.values)
        events.sort {
            $0.date != $1.date
                ? $0.date < $1.date
                : ($0.sourceEventID ?? "") < ($1.sourceEventID ?? "")
        }
        let detail: String?
        if events.isEmpty {
            detail =
                ToolID.codewhale.isPresentOnDisk
                ? "Uso nao medido na fonte local; nao equivale a consumo zero."
                : nil
        } else {
            detail = "Totais por sessao CodeWhale (TOTAL informado pela fonte, sem IN/OUT)."
        }
        return (events, detail)
    }

    /// So JSON na raiz da pasta de sessoes; subpastas e boot owners ficam de fora.
    static func isSessionFile(_ file: URL, in root: URL) -> Bool {
        UsageSources.accepts(file, tool: .codewhale, in: root)
    }

    private static func sessionFiles(in root: URL) throws -> [URL] {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: root.path, isDirectory: &isDirectory) else {
            return []
        }
        if !isDirectory.boolValue {
            return isSessionFile(root, in: root) ? [root] : []
        }
        return try FileManager.default.contentsOfDirectory(
            at: root, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]
        )
        .filter { isSessionFile($0, in: root) }
        .sorted { $0.path < $1.path }
    }

    private static func event(from file: URL) throws -> TokenEvent? {
        let data = try Data(contentsOf: file)
        guard let object = JSONValue.parse(data).flatMap(JSONValue.object),
            let meta = JSONValue.object(object["metadata"])
        else {
            throw LoaderError.message("JSON de sessao ilegivel.")
        }
        let total = JSONValue.int(meta["total_tokens"]) ?? 0
        guard total > 0 else { return nil }
        guard let id = JSONValue.string(meta["id"]), !id.isEmpty else {
            throw LoaderError.message("Sessao sem id.")
        }
        guard
            let date = JSONValue.date(meta["updated_at"]) ?? JSONValue.date(meta["created_at"])
        else {
            throw LoaderError.message("Sessao sem data.")
        }
        let model = JSONValue.string(meta["model"]) ?? ""
        let provider = JSONValue.string(meta["model_provider"])
        var metadata = UsageMetadata()
        metadata.sessionID = id
        metadata.sourcePath = file.path
        if let cost = JSONValue.object(meta["cost"]) {
            let usd = cost["session_cost_usd"]
            if let text = JSONValue.string(usd) ?? (usd as? NSNumber)?.stringValue {
                metadata.cost = text
                metadata.currency = "USD"
            }
        }
        return TokenEvent(
            date: date, tool: .codewhale, model: model, input: 0, output: 0, cache: 0, total: total,
            provider: provider, sourceEventID: id, metadata: metadata)
    }
}
