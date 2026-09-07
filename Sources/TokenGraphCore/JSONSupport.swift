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
            return Int(number)
        case let number as NSNumber:
            return number.intValue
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
            let interval = raw > 1_000_000_000_000 ? raw / 1000 : raw
            return Date(timeIntervalSince1970: interval)
        }
        if let number = value as? Double {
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

    static func forEachJSONL(in file: URL, maxBytes: Int = 2_000_000, _ body: (String) -> Void) {
        guard let handle = try? FileHandle(forReadingFrom: file) else {
            return
        }
        defer { try? handle.close() }
        var leftover = Data()
        while autoreleasepool(invoking: {
            let chunk = handle.readData(ofLength: 1024 * 256)
            if chunk.isEmpty {
                return false
            }
            leftover.append(chunk)
            while let range = leftover.range(of: Data([0x0A])) {
                let lineData = leftover.subdata(in: leftover.startIndex..<range.lowerBound)
                leftover.removeSubrange(leftover.startIndex...range.lowerBound)
                if lineData.count <= maxBytes, let line = String(data: lineData, encoding: .utf8) {
                    let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty {
                        body(trimmed)
                    }
                }
            }
            return true
        }) {}
        if leftover.count <= maxBytes, let line = String(data: leftover, encoding: .utf8) {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                body(trimmed)
            }
        }
    }
}
