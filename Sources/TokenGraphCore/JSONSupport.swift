import Foundation

enum JSONValue {
    static func object(_ value: Any?) -> [String: Any]? {
        value as? [String: Any]
    }

    static func int(_ value: Any?) -> Int? {
        switch value {
        case let number as Int:
            return number
        case let number as Double:
            return Int(exactly: number.rounded(.towardZero))
        case let number as NSNumber:
            return Int(exactly: number.doubleValue.rounded(.towardZero))
        case let text as String:
            return Int(text.replacingOccurrences(of: ",", with: ""))
        default:
            return nil
        }
    }

    static func string(_ value: Any?) -> String? {
        if let text = value as? String {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
        return nil
    }

    static func date(_ value: Any?) -> Date? {
        if let date = value as? Date {
            return date
        }
        if let number = value as? NSNumber, !(value is Bool) {
            let raw = number.doubleValue
            guard raw.isFinite else { return nil }
            let interval = raw > 1_000_000_000_000 ? raw / 1000 : raw
            return Date(timeIntervalSince1970: interval)
        }
        if let number = value as? Double {
            guard number.isFinite else { return nil }
            let interval = number > 1_000_000_000_000 ? number / 1000 : number
            return Date(timeIntervalSince1970: interval)
        }
        if let number = value as? Int {
            let interval = Double(number > 1_000_000_000_000 ? number / 1000 : number)
            return Date(timeIntervalSince1970: interval)
        }
        guard let text = string(value) else {
            return nil
        }
        if let parsed = try? Date(text, strategy: .iso8601) {
            return parsed
        }
        if let parsed = try? Date(text, strategy: .iso8601.year().month().day().time(includingFractionalSeconds: true)) {
            return parsed
        }
        if let parsed = try? Date(text, strategy: .iso8601.year().month().day().dateTimeSeparator(.space)) {
            return parsed
        }
        let parts = text.split(separator: "T")
        if parts.count == 1, text.count == 10 {
            let bits = text.split(separator: "-").compactMap { Int($0) }
            if bits.count == 3 {
                return Calendar.current.date(from: DateComponents(year: bits[0], month: bits[1], day: bits[2]))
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

    static func firstDate(_ object: [String: Any], keys: [String]) -> Date? {
        for key in keys {
            if let value = date(object[key]) {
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
    static func files(in directory: URL, extensions: Set<String>) -> [URL] {
        guard FileManager.default.fileExists(atPath: directory.path) else {
            return []
        }
        let enumerator = FileManager.default.enumerator(
            at: directory,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        )
        var result: [URL] = []
        while let url = enumerator?.nextObject() as? URL {
            if extensions.contains(url.pathExtension.lowercased()) {
                result.append(url)
            }
        }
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

    // Memoria de leitura limitada a uma linha e um bloco de 256 KiB.
    static func forEachJSONL(
        in file: URL, maxBytes: Int = 16 * 1024 * 1024, _ body: (String) throws -> Void
    ) throws {
        guard maxBytes > 0 else { throw JSONLError.invalidLimit }
        let handle = try FileHandle(forReadingFrom: file)
        defer {
            do { try handle.close() }
            catch { NSLog("Falha ao fechar %@: %@", file.path, error.localizedDescription) }
        }
        var leftover = Data()
        var lineNumber = 1
        func emitLine() throws {
            guard let line = String(data: leftover, encoding: .utf8) else {
                throw JSONLError.invalidUTF8(file, lineNumber)
            }
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { try body(trimmed) }
            leftover.removeAll(keepingCapacity: true)
            lineNumber += 1
        }
        while try autoreleasepool(invoking: {
            guard let chunk = try handle.read(upToCount: 256 * 1024), !chunk.isEmpty else {
                return false
            }
            try chunk.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
                var start = 0
                for index in bytes.indices where bytes[index] == 0x0A {
                    guard index - start <= maxBytes - leftover.count else {
                        throw JSONLError.lineTooLong(file, lineNumber, maxBytes)
                    }
                    leftover.append(contentsOf: bytes[start..<index])
                    try emitLine()
                    start = index + 1
                }
                guard bytes.count - start <= maxBytes - leftover.count else {
                    throw JSONLError.lineTooLong(file, lineNumber, maxBytes)
                }
                leftover.append(contentsOf: bytes[start..<bytes.count])
            }
            return true
        }) {}
        if !leftover.isEmpty { try emitLine() }
    }
}
