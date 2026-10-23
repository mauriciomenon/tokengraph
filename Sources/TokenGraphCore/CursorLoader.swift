import Foundation

enum CursorLoader {
    static let exportSourcePath = "https://cursor.com/api/dashboard/export-usage-events-csv?strategy=tokens"
    struct Export {
        var events: [TokenEvent]
        var missingTokens: Int
        var detail: String? {
            missingTokens > 0
                ? "Exportacao Cursor: \(missingTokens) registros sem tokens informados; "
                    + "total contabiliza apenas valores fornecidos."
                : nil
        }
    }

    static func load() throws -> Export {
        try load(database: AppPaths.cursorStateDatabase)
    }

    /// Sem banco do Cursor ou sem login nele: nenhuma conexao e nenhum erro (antes cada Atualizar
    /// dados gravava um erro). A fonte fica inativa e a recarga preserva os eventos ja lidos, que
    /// nao somem quando a pessoa sai da conta.
    static func load(database: URL, fetch: (String) throws -> Export = { try fetchCSV(token: $0) }) throws -> Export {
        guard FileManager.default.fileExists(atPath: database.path) else { throw LoaderError.inactive }
        let rows = try SQLite.withSnapshot(of: database) { path in
            try SQLite.query(
                path, sql: "SELECT value FROM ItemTable WHERE key = ? LIMIT 1", bind: ["cursorAuth/accessToken"])
        }
        guard let token = rows.first?["value"], !token.isEmpty else { throw LoaderError.inactive }
        return try fetch(token)
    }

    /// Sessao sem proxy: conexao direta, imune a travar na resolucao de
    /// PAC/WPAD do sistema quando o host wpad nao resolve.
    private static let directSession: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.connectionProxyDictionary = [:]
        return URLSession(configuration: configuration)
    }()

    static func fetchCSV(token: String, sessions suppliedSessions: [URLSession]? = nil) throws -> Export {
        try Task.checkCancellation()
        let url = URL(string: exportSourcePath)!
        var attempts: [[String: String]] = []
        if let subject = jwtSubject(token) {
            attempts.append(["Cookie": "WorkosCursorSessionToken=\(subject)::\(token)"])
        }
        attempts.append(["Authorization": "Bearer \(token)"])
        attempts.append(["Cookie": "WorkosCursorSessionToken=\(token)"])
        // Direta primeiro (caminho comum); a sessao do sistema entra como
        // fallback para redes que exigem proxy para alcancar o dominio.
        // Prazo por tentativa de 10s deixa a passada direta consumir no
        // maximo 30s dos 45s totais, preservando janela para o fallback.
        let sessions = suppliedSessions ?? [directSession, URLSession.shared]
        let deadline = DispatchTime.now() + .seconds(45)
        var last = "sem resposta"
        outer: for session in sessions {
            for headers in attempts {
                try Task.checkCancellation()
                guard DispatchTime.now() < deadline else { break outer }
                var request = URLRequest(url: url, timeoutInterval: 10)
                request.setValue("text/csv", forHTTPHeaderField: "Accept")
                for (key, value) in headers { request.setValue(value, forHTTPHeaderField: key) }
                let result = try fetch(request, session: session, deadline: deadline)
                guard let result else { last = "excedeu o tempo limite"; continue }
                if let error = result.error { last = error.localizedDescription; continue }
                do {
                    return try validatedExport(data: result.data, response: result.response)
                } catch { last = error.localizedDescription }
            }
        }
        throw LoaderError.message("Falha ao exportar CSV do Cursor: \(last)")
    }

    private static func fetch(_ request: URLRequest, session: URLSession, deadline: DispatchTime) throws -> FetchBox? {
        let result = FetchBox()
        let semaphore = DispatchSemaphore(value: 0)
        let task = session.dataTask(with: request) { body, response, error in
            result.data = body
            result.response = response
            result.error = error
            semaphore.signal()
        }
        task.resume()
        var finished = false
        while DispatchTime.now() < deadline {
            if Task.isCancelled { task.cancel(); throw CancellationError() }
            if semaphore.wait(timeout: min(deadline, DispatchTime.now() + .milliseconds(50))) == .success {
                finished = true
                break
            }
        }
        try Task.checkCancellation()
        guard finished else {
            task.cancel()
            return nil
        }
        return result
    }

    static func validatedExport(data: Data?, response: URLResponse?) throws -> Export {
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw LoaderError.message("HTTP \((response as? HTTPURLResponse)?.statusCode ?? 0)")
        }
        guard http.mimeType != "text/html", http.mimeType != "application/json",
            let data, let text = String(data: data, encoding: .utf8)
        else {
            throw LoaderError.message("Cursor retornou conteudo diferente de CSV; verifique a sessao")
        }
        return try parseCSV(text)
    }

    private static func jwtSubject(_ token: String) -> String? {
        let parts = token.split(separator: ".")
        guard parts.count >= 2 else { return nil }
        var payload = String(parts[1])
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let remainder = payload.count % 4
        if remainder > 0 {
            payload += String(repeating: "=", count: 4 - remainder)
        }
        guard let data = Data(base64Encoded: payload),
            let object = JSONValue.object(JSONValue.parse(data))
        else {
            return nil
        }
        return JSONValue.string(object["sub"])
    }

    static func parseCSV(_ text: String) throws -> Export {
        let rows = try csvRows(text.hasPrefix("\u{feff}") ? String(text.dropFirst()) : text)
        guard let first = rows.first else { throw LoaderError.message("CSV Cursor vazio, sem cabecalho") }
        let headers = first.map {
            $0.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "\u{feff}", with: "")
        }
        guard Set(headers).count == headers.count else {
            throw LoaderError.message("CSV Cursor com cabecalhos repetidos.")
        }
        guard let dateColumn = headers.firstIndex(of: "Date"),
            let totalColumn = headers.firstIndex(of: "Total Tokens") ?? headers.firstIndex(of: "Tokens"),
            let modelColumn = headers.firstIndex(of: "Model")
        else {
            throw LoaderError.message("CSV Cursor sem colunas Date, Model e Total Tokens")
        }
        let inputNames = ["Input (w/ Cache Write)", "Input (w/o Cache Write)", "Cache Read"]
        let inputColumns = inputNames.compactMap { headers.firstIndex(of: $0) }
        let outputColumn = headers.firstIndex(of: "Output Tokens")
        let cacheColumn = headers.firstIndex(of: "Cache Read")
        var events: [TokenEvent] = []
        var missing = 0
        for (offset, row) in rows.dropFirst().enumerated() {
            guard row.count == headers.count, let date = JSONValue.date(row[dateColumn]) else {
                throw LoaderError.message("CSV Cursor: estrutura ou data invalida na linha \(offset + 2)")
            }
            let rawTotal = row[totalColumn].trimmingCharacters(in: .whitespaces)
            guard !rawTotal.isEmpty else { missing += 1; continue }
            guard let total = Int(rawTotal), total >= 0 else {
                throw LoaderError.message("CSV Cursor: TOTAL invalido na linha \(offset + 2)")
            }
            if let event = try csvEvent(
                row, total: total, date: date, offset: offset,
                columns: CSVColumns(
                    headers: headers, model: modelColumn, input: inputColumns,
                    output: outputColumn, cache: cacheColumn)) {
                events.append(event)
            }
        }
        return Export(events: events, missingTokens: missing)
    }

    private struct CSVColumns {
        let headers: [String]
        let model: Int
        let input: [Int]
        let output: Int?
        let cache: Int?
    }

    private static func csvEvent(
        _ row: [String], total: Int, date: Date, offset: Int, columns: CSVColumns
    ) throws -> TokenEvent? {
        func tokens(_ column: Int?) throws -> Int {
            guard let column else { return 0 }
            let value = row[column].trimmingCharacters(in: .whitespaces)
            if value.isEmpty { return 0 }
            guard let number = Int(value), number >= 0 else {
                throw LoaderError.message("CSV Cursor: tokens invalidos na linha \(offset + 2)")
            }
            return number
        }
        var input = 0
        for column in columns.input {
            let value = try tokens(column)
            let addition = input.addingReportingOverflow(value)
            guard !addition.overflow else { throw LoaderError.message("CSV Cursor: IN fora do limite") }
            input = addition.partialValue
        }
        let output = try tokens(columns.output)
        guard input <= total, output <= total - input else {
            throw LoaderError.message("CSV Cursor: IN/OUT excedem TOTAL na linha \(offset + 2)")
        }
        guard total > 0 else { return nil }
        let fields = Dictionary(uniqueKeysWithValues: zip(columns.headers, row))
        var metadata = try UsageMetadataCapture.capture(
            usage: fields.filter {
                $0.key.contains("Tokens") || $0.key.contains("Cache")
                    || ["Cost", "Date", "Kind", "Cloud Agent ID", "Automation ID", "Max Mode"].contains($0.key)
            },
            record: fields, model: row[columns.model], dateField: "Date")
        metadata.sourcePath = exportSourcePath
        metadata.cacheReadTokens = try tokens(columns.cache)
        metadata.cost = fields["Cost"]
        return TokenEvent(
            date: date, tool: .cursor, model: row[columns.model], input: input,
            output: output, cache: try tokens(columns.cache), total: total,
            sourceEventID: fields["Request ID"] ?? fields["ID"], metadata: metadata)
    }

    private static func csvRows(_ text: String) throws -> [[String]] {
        var parser = CSVParser()
        for byte in text.utf8 { try parser.consume(byte) }
        return try parser.finish()
    }

    private struct CSVParser {
        var rows: [[String]] = []
        var row: [String] = []
        var field: [UInt8] = []
        var quoted = false
        var afterQuote = false
        var previousCR = false

        mutating func consume(_ byte: UInt8) throws {
            if previousCR && byte == 10 { previousCR = false; return }
            previousCR = false
            if quoted {
                if byte == 34 { quoted = false; afterQuote = true } else { field.append(byte) }
            } else if afterQuote && byte == 34 {
                field.append(34); quoted = true; afterQuote = false
            } else if byte == 44 || byte == 10 || byte == 13 {
                finishField(separator: byte)
            } else if byte == 34 && field.isEmpty && !afterQuote {
                quoted = true
            } else {
                guard !afterQuote && byte != 34 else { throw LoaderError.message("CSV Cursor: aspas invalidas") }
                field.append(byte)
            }
        }

        mutating func finishField(separator: UInt8) {
            row.append(String(bytes: field, encoding: .utf8)!); field.removeAll(keepingCapacity: true)
            afterQuote = false
            if separator != 44 {
                if row != [""] { rows.append(row) }
                row.removeAll(keepingCapacity: true)
                previousCR = separator == 13
            }
        }

        mutating func finish() throws -> [[String]] {
            guard !quoted else { throw LoaderError.message("CSV Cursor: campo entre aspas incompleto") }
            if !field.isEmpty || !row.isEmpty || afterQuote {
                row.append(String(bytes: field, encoding: .utf8)!); rows.append(row)
            }
            return rows
        }
    }
}

private final class FetchBox: @unchecked Sendable {
    var data: Data?
    var response: URLResponse?
    var error: Error?
}
