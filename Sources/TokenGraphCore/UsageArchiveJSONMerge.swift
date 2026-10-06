import Foundation
import SQLite3

extension UsageArchive {
    static func registerRawUsageMerge(_ database: OpaquePointer) throws {
        let status = sqlite3_create_function_v2(
            database, "tg_raw_usage_merge", 2, SQLITE_UTF8 | SQLITE_DETERMINISTIC, nil,
            { context, count, arguments in
                guard let context else { return }
                autoreleasepool {
                    do {
                        guard count == 2, let arguments else { throw UsageArchive.Failure.invalidEvent }
                        var objects: [[String: Any]] = []
                        for index in 0..<2 {
                            guard let value = arguments[index], sqlite3_value_type(value) == SQLITE_TEXT,
                                  let bytes = sqlite3_value_text(value) else { throw UsageArchive.Failure.invalidEvent }
                            let data = Data(bytes: bytes, count: Int(sqlite3_value_bytes(value)))
                            guard let object = JSONValue.object(try JSONSerialization.jsonObject(with: data)) else {
                                throw UsageArchive.Failure.invalidEvent
                            }
                            objects.append(object)
                        }
                        let merged = UsageMetadataCapture.mergingRaw(objects[0], objects[1])
                        let data = try JSONSerialization.data(withJSONObject: merged, options: [.sortedKeys])
                        data.withUnsafeBytes { bytes in
                            sqlite3_result_text64(
                                context, bytes.baseAddress?.assumingMemoryBound(to: CChar.self), UInt64(bytes.count),
                                UsageArchive.transient, UInt8(SQLITE_UTF8))
                        }
                    } catch {
                        sqlite3_result_error(context, "Falha ao fundir metadados de uso JSON.", -1)
                    }
                }
            }, nil, nil, nil)
        guard status == SQLITE_OK else { throw databaseError(database) }
        try registerRequestedModel(database)
    }

    private static func registerRequestedModel(_ database: OpaquePointer) throws {
        let requestedStatus = sqlite3_create_function_v2(
            database, "tg_requested_model", 2, SQLITE_UTF8 | SQLITE_DETERMINISTIC, nil,
            { context, count, arguments in
                guard let context else { return }
                autoreleasepool {
                    do {
                        guard count == 2, let arguments,
                              let oldValue = arguments[0], let currentValue = arguments[1],
                              let oldBytes = sqlite3_value_text(oldValue),
                              let currentBytes = sqlite3_value_text(currentValue) else {
                            throw UsageArchive.Failure.invalidEvent
                        }
                        let decoder = JSONDecoder()
                        let old = try decoder.decode(UsageMetadata.self,
                            from: Data(bytes: oldBytes, count: Int(sqlite3_value_bytes(oldValue))))
                        let current = try decoder.decode(UsageMetadata.self,
                            from: Data(bytes: currentBytes, count: Int(sqlite3_value_bytes(currentValue))))
                        if let requested = UsageMetadataCapture.preservedRequestedModel(old, current: current) {
                            sqlite3_result_text(context, requested, Int32(requested.utf8.count), UsageArchive.transient)
                        } else {
                            sqlite3_result_null(context)
                        }
                    } catch {
                        sqlite3_result_error(context, "Falha ao preservar modelo solicitado do historico.", -1)
                    }
                }
            }, nil, nil, nil)
        guard requestedStatus == SQLITE_OK else { throw databaseError(database) }
    }
}
