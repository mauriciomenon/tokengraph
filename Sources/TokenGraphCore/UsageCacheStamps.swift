import Darwin
import Foundation

extension UsageCache {
    static func stamp(for url: URL) -> FileStamp? {
        try? checkedStamp(for: url)
    }

    static func checkedStamp(for url: URL) throws -> FileStamp {
        let url = URL(fileURLWithPath: url.path)
        let values = try url.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey])
        var info = stat()
        guard lstat(url.path, &info) == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        let wal = URL(fileURLWithPath: url.path + "-wal")
        let walValues =
            ["db", "sqlite", "vscdb"].contains(url.pathExtension.lowercased())
            ? try? wal.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey]) : nil
        var walInfo = stat()
        let hasWAL = walValues != nil && lstat(wal.path, &walInfo) == 0
        return FileStamp(
            path: url.path,
            size: Int64(values.fileSize ?? 0),
            mtime: values.contentModificationDate?.timeIntervalSince1970 ?? 0,
            walSize: walValues?.fileSize.map(Int64.init),
            walMtime: walValues?.contentModificationDate?.timeIntervalSince1970,
            changeTime: Double(info.st_ctimespec.tv_sec) + Double(info.st_ctimespec.tv_nsec) / 1_000_000_000,
            fileIdentity: UInt64(info.st_ino),
            walChangeTime: hasWAL
                ? Double(walInfo.st_ctimespec.tv_sec) + Double(walInfo.st_ctimespec.tv_nsec) / 1_000_000_000
                : nil,
            walFileIdentity: hasWAL ? UInt64(walInfo.st_ino) : nil
        )
    }

    /// Resultado do passe de stamps: o que foi lido e quais ferramentas
    /// falharam. Falha de uma origem (pasta ilegivel, volume sumindo) e
    /// registrada por FERRAMENTA para a recarga preservar os eventos dela, em
    /// vez de derrubar o snapshot inteiro.
    struct StampScan: Sendable {
        var stamps: [String: FileStamp]
        var failedTools: Set<ToolID>

        static let empty = StampScan(stamps: [:], failedTools: [])
    }

    /// Passe tolerante: cada ferramenta e enumerada e carimbada dentro do
    /// proprio try; quem falha entra em `failedTools` e as demais seguem.
    static func scanStamps(
        roots: (ToolID) -> [URL],
        readStamp: (URL) throws -> FileStamp = { try checkedStamp(for: $0) }
    ) -> StampScan {
        var stamps: [String: FileStamp] = [:]
        var failed: Set<ToolID> = []
        for tool in ToolID.allCases {
            do {
                let parciais = try currentStamps(
                    roots: { $0 == tool ? roots(tool) : [] }, readStamp: readStamp)
                stamps.merge(parciais) { atual, _ in atual }
            } catch {
                failed.insert(tool)
                AppLog.cache.error(
                    """
                    ferramenta \(tool.rawValue, privacy: .public) falhou no passe de stamps: \
                    \(error.localizedDescription, privacy: .public)
                    """
                )
            }
        }
        return StampScan(stamps: stamps, failedTools: failed)
    }

    static func currentStamps(
        roots: (ToolID) -> [URL] = { tool in
            tool == .cursor
                ? [
                    FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
                        "Library/Application Support/Cursor/User/globalStorage/state.vscdb")
                ]
                : tool.sessionRoots
        },
        readStamp: (URL) throws -> FileStamp = { try checkedStamp(for: $0) }
    ) throws -> [String: FileStamp] {
        var stamps: [String: FileStamp] = [:]
        // Raiz-arquivo e fonte canonica declarada: stampavel pela extensao,
        // sem depender do catalogo de accepts da ferramenta. Foi exatamente um
        // arquivo de banco fora do catalogo que congelou o Devin em 0.30-0.35.
        let stampableExtensions: Set<String> = ["json", "jsonl", "db", "sqlite", "vscdb", "zstd", "zst"]
        for tool in ToolID.allCases {
            for root in roots(tool) where FileManager.default.fileExists(atPath: root.path) {
                var isDir: ObjCBool = false
                FileManager.default.fileExists(atPath: root.path, isDirectory: &isDir)
                let files =
                    isDir.boolValue
                    ? try FileWalker.filesChecked(
                        in: root, extensions: stampableExtensions,
                        excludingDirectories: UsageSources.excludedDirectories(for: tool)
                    )
                    : [root]
                for file in files {
                    let stampable =
                        !isDir.boolValue
                        ? stampableExtensions.contains(file.pathExtension.lowercased())
                            || UsageSources.accepts(file, tool: tool, in: root)
                        : UsageSources.accepts(file, tool: tool, in: root)
                            || UsageSources.isStampedEvidence(file, tool: tool)
                    guard stampable else { continue }
                    do {
                        stamps[file.path] = try readStamp(file)
                    } catch CocoaError.fileReadNoSuchFile {
                        // A fonte pode desaparecer depois da enumeracao.
                        continue
                    }
                }
            }
        }
        return stamps
    }
}
