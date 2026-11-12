import Foundation

enum JSONValue {
    static func object(_ value: Any?) -> [String: Any]? {
        value as? [String: Any]
    }

    static func int(_ value: Any?) -> Int? {
        if let number = value as? NSNumber {
            guard CFGetTypeID(number) != CFBooleanGetTypeID() else { return nil }
            return Int(number.stringValue) ?? Int(exactly: number.doubleValue)
        }
        guard let text = value as? String else { return nil }
        let groups = text.split(separator: ",", omittingEmptySubsequences: false)
        if groups.count > 1 {
            let first = groups[0].hasPrefix("-") ? groups[0].dropFirst() : groups[0][...]
            guard (1...3).contains(first.count), first.allSatisfy(\.isNumber),
                groups.dropFirst().allSatisfy({ $0.count == 3 && $0.allSatisfy(\.isNumber) })
            else { return nil }
        }
        return Int(text.replacingOccurrences(of: ",", with: ""))
    }

    static func string(_ value: Any?) -> String? {
        if let text = value as? String {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
        return nil
    }

    /// Somente booleano de verdade: `1` e `0` numericos nao viram flag, para nao
    /// transformar contador em sinal de redirecionamento.
    static func bool(_ value: Any?) -> Bool? {
        guard let number = value as? NSNumber, CFGetTypeID(number) == CFBooleanGetTypeID() else { return nil }
        return number.boolValue
    }

    static func firstBool(_ object: [String: Any], keys: [String]) -> Bool? {
        for key in keys {
            if let flag = bool(object[key]) { return flag }
        }
        return nil
    }

    static func firstString(_ object: [String: Any], keys: [String]) -> String? {
        for key in keys {
            if let text = string(object[key]) { return text }
        }
        return nil
    }

    static func date(_ value: Any?) -> Date? {
        if let date = value as? Date {
            // Anos 0001...9999, limite comum aos calendarios e graficos.
            let seconds = date.timeIntervalSince1970
            return seconds.isFinite && (-62_135_596_800..<253_402_300_800).contains(seconds) ? date : nil
        }
        if let number = value as? NSNumber, !(value is Bool) {
            let raw = number.doubleValue
            guard raw.isFinite else { return nil }
            let interval = raw > 1_000_000_000_000 ? raw / 1000 : raw
            return date(Date(timeIntervalSince1970: interval))
        }
        if let number = value as? Double {
            guard number.isFinite else { return nil }
            let interval = number > 1_000_000_000_000 ? number / 1000 : number
            return date(Date(timeIntervalSince1970: interval))
        }
        if let number = value as? Int {
            let interval = Double(number > 1_000_000_000_000 ? number / 1000 : number)
            return date(Date(timeIntervalSince1970: interval))
        }
        guard let text = string(value) else { return nil }
        return parseDate(text)
    }

    private static func parseDate(_ text: String) -> Date? {
        if let parsed = try? Date(text, strategy: .iso8601) {
            return date(parsed)
        }
        if let parsed = try? Date(
            text, strategy: .iso8601.year().month().day().time(includingFractionalSeconds: true)
        ) {
            return date(parsed)
        }
        if let parsed = try? Date(text, strategy: .iso8601.dateTimeSeparator(.space)) {
            return date(parsed)
        }
        // SQLite datetime('now') usa UTC, sem sufixo de fuso. A estrategia
        // precisa incluir a hora; somente ano/mes/dia ignorava o restante.
        if let parsed = try? Date(
            text,
            strategy: .iso8601.year().month().day()
                .dateTimeSeparator(.space).time(includingFractionalSeconds: false)) {
            return date(parsed)
        }
        if text.count == 10, let parsed = try? Date(text, strategy: .iso8601.year().month().day()) {
            return date(parsed)
        }
        let parts = text.split(separator: "T")
        if parts.count == 1, text.count == 10 {
            let bits = text.split(separator: "-").compactMap { Int($0) }
            if bits.count == 3 {
                return date(Calendar.current.date(from: DateComponents(year: bits[0], month: bits[1], day: bits[2])))
            }
        }
        return nil
    }

    static func firstInt(_ object: [String: Any], keys: [String]) -> Int? {
        for key in keys {
            if let value = int(object[key]) {
                return value
            }
        }
        return nil
    }

    static func parse(_ data: Data) -> Any? {
        try? JSONSerialization.jsonObject(with: data)
    }
}

enum FileWalker {
    static func filesChecked(
        in directory: URL, extensions: Set<String>, excludingDirectories: Set<String> = [],
        readResources: (URL, Set<URLResourceKey>) throws -> URLResourceValues = {
            try $0.resourceValues(forKeys: $1)
        }
    ) throws -> [URL] {
        do {
            _ = try directory.resourceValues(forKeys: [.isDirectoryKey])
        } catch CocoaError.fileReadNoSuchFile {
            return []
        }
        var failure: Error?
        guard
            let enumerator = FileManager.default.enumerator(
                at: directory,
                includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey],
                options: [.skipsHiddenFiles],
                errorHandler: { _, error in
                    if (error as? CocoaError)?.code == .fileReadNoSuchFile { return true }
                    failure = error
                    return false
                }
            )
        else {
            throw LoaderError.message("Nao foi possivel enumerar fontes em \(directory.path).")
        }
        var result: [URL] = []
        while let url = enumerator.nextObject() as? URL {
            try Task.checkCancellation()
            do {
                if excludingDirectories.contains(url.lastPathComponent),
                    try readResources(url, [.isDirectoryKey]).isDirectory == true {
                    enumerator.skipDescendants()
                    continue
                }
                if extensions.contains(url.pathExtension.lowercased()),
                    try readResources(url, [.isRegularFileKey]).isRegularFile == true {
                    result.append(url)
                }
            } catch CocoaError.fileReadNoSuchFile {
                continue
            }
        }
        if let failure { throw failure }
        return result
    }

    enum JSONLError: LocalizedError {
        case invalidLimit
        case lineTooLong(URL, Int, Int)
        case invalidUTF8(URL, Int)

        var errorDescription: String? {
            switch self {
            case .invalidLimit:
                return "Limite de bytes por linha deve ser positivo."
            case let .lineTooLong(file, line, limit):
                return "Linha \(line) excede \(limit) bytes em \(file.path)."
            case let .invalidUTF8(file, line):
                return "UTF-8 invalido na linha \(line) de \(file.path)."
            }
        }
    }

    // Memoria limitada por linha. O filtro pode descartar corpos sem consumo pelo cabecalho.
    // `needles`: a linha passa se tiver qualquer um deles; vazio deixa passar tudo.
    static func forEachJSONL(
        in file: URL, maxBytes: Int = 16 * 1024 * 1024,
        skipping skipRecord: ((Data) -> Bool)? = nil, requiring needles: [Data] = [],
        _ body: (String) throws -> Void
    ) throws {
        try Task.checkCancellation()
        guard maxBytes > 0 else { throw JSONLError.invalidLimit }
        let handle = try FileHandle(forReadingFrom: file)
        defer {
            do { try handle.close() } catch {
                AppLog.loader.error(
                    "falha ao fechar \(file.path, privacy: .public): \(error.localizedDescription, privacy: .public)")
            }
        }
        var reader = JSONLReader(file: file, maxBytes: maxBytes, skipRecord: skipRecord)
        reader.needles = needles
        while try autoreleasepool(invoking: {
            try Task.checkCancellation()
            guard let chunk = try handle.read(upToCount: 256 * 1024), !chunk.isEmpty else {
                return false
            }
            try chunk.withUnsafeBytes { try reader.feed($0, body) }
            return true
        }) {}
        try reader.finish(body)
    }

    /// Divide bytes em linhas JSONL: limite por linha, pulo pelo prefixo do
    /// registro sem montar a linha inteira. Serve arquivo puro e Zstandard.
    struct JSONLReader {
        let file: URL
        let maxBytes: Int
        var skipRecord: ((Data) -> Bool)?
        var leftover = Data()
        var lineNumber = 1
        var skipping = false
        var prefixChecked = false
        /// Linha sem esses bytes e descartada antes de virar `String` (validar UTF-8 e copiar 190 MB
        /// de transcricoes so para ignorar 5 em cada 6 linhas era a maior parte da leitura do Claude).
        /// Basta um dos textos; lista vazia nao filtra.
        var needles: [Data] = []

        init(file: URL, maxBytes: Int, skipRecord: ((Data) -> Bool)? = nil) {
            self.file = file
            self.maxBytes = maxBytes
            self.skipRecord = skipRecord
        }

        mutating func feed(_ bytes: UnsafeRawBufferPointer, _ body: (String) throws -> Void) throws {
            var start = 0
            for index in bytes.indices where bytes[index] == 0x0A {
                try append(bytes, from: start, to: index, skipRecord: skipRecord)
                try emitLine(body)
                start = index + 1
            }
            try append(bytes, from: start, to: bytes.count, skipRecord: skipRecord)
        }

        /// Ultima linha sem quebra: gravacao em andamento ou interrompida (ferramenta encerrada no meio).
        /// JSON incompleto ali fica de fora em vez de derrubar a leitura da ferramenta inteira; se a linha
        /// terminar de ser gravada, o arquivo muda e a proxima leitura a pega completa. Linha invalida no
        /// meio do arquivo continua sendo erro.
        mutating func finish(_ body: (String) throws -> Void) throws {
            guard !leftover.isEmpty else { return }
            do {
                try emitLine(body)
            } catch let error as CocoaError where error.code == .propertyListReadCorrupt {
                let name = file.lastPathComponent
                AppLog.loader.notice("linha final incompleta ignorada em \(name, privacy: .public)")
            }
        }

        mutating func append(
            _ bytes: UnsafeRawBufferPointer, from start: Int, to end: Int, skipRecord: ((Data) -> Bool)?
        ) throws {
            guard !skipping else { return }
            var start = start
            if let skipRecord, !prefixChecked {
                let prefixLimit = min(512, maxBytes)
                let count = min(end - start, prefixLimit - leftover.count)
                leftover.append(contentsOf: bytes[start..<(start + count)])
                start += count
                skipping = skipRecord(leftover)
                prefixChecked = leftover.count >= prefixLimit
                if skipping { leftover.removeAll(keepingCapacity: true); return }
            }
            guard end - start <= maxBytes - leftover.count else {
                throw JSONLError.lineTooLong(file, lineNumber, maxBytes)
            }
            leftover.append(contentsOf: bytes[start..<end])
        }
        mutating func emitLine(_ body: (String) throws -> Void) throws {
            try Task.checkCancellation()
            if !skipping, needles.isEmpty || needles.contains(where: { leftover.range(of: $0) != nil }) {
                guard let line = String(data: leftover, encoding: .utf8) else {
                    throw JSONLError.invalidUTF8(file, lineNumber)
                }
                let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty { try body(trimmed) }
            }
            leftover.removeAll(keepingCapacity: true)
            skipping = false
            prefixChecked = false
            lineNumber += 1
        }
    }

}
