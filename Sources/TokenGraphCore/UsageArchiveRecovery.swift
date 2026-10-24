import CryptoKit
import Darwin
import Foundation

extension UsageArchive {
    private struct RecoveryIntent: Codable {
        var version = 1
        var id: String
        var originalHash: String?
        var originalWalHash: String?
        var stageHash: String
    }

    static func recoveryPending(at destination: URL) -> Bool {
        FileManager.default.fileExists(atPath: destination.path + ".recovery.json")
    }

    static func recoveryDigest(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    static func recoveryDigest(handle: FileHandle) throws -> String {
        try handle.seek(toOffset: 0)
        var hash = SHA256()
        // Pool por bloco: sem drenar, o arquivo inteiro lido ficava na memoria ate o fim do hash.
        while try autoreleasepool(invoking: {
            try Task.checkCancellation()
            guard let chunk = try handle.read(upToCount: 512 * 1_024), !chunk.isEmpty else { return false }
            hash.update(data: chunk)
            return true
        }) {}
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }

    static func publishValidatedCopy(
        _ copy: URL, to destination: URL, replacingValid: Bool = false,
        destinationKnownCorrupt: Bool = false,
        afterRemovingAuxiliary: (() throws -> Void)? = nil
    ) throws {
        try FileManager.default.createDirectory(
            at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
        try withCoordination(destination, exclusive: true) {
            var preserve = false
            if FileManager.default.fileExists(atPath: destination.path) {
                if destinationKnownCorrupt {
                    // Guarda de perda ja viu corrupcao; sonda barata nao basta para pagina interna.
                    preserve = true
                } else {
                    do {
                        if replacingValid {
                            // Copia nova ja passou por validate; destino so precisa abrir (sem quick_check).
                            try probeReadable(at: destination)
                        } else {
                            try validate(at: destination, coordinated: false)
                            throw Failure.sqlite("Historico existente e valido; recuperacao nao autorizada")
                        }
                    } catch {
                        guard isCorruption(error) else { throw error }
                        preserve = true
                    }
                }
            }
            try withReplacementLock(destination) { descriptor in
                let id = UUID().uuidString
                // Se a preservacao falhar, o erro sobe e a publicacao nao sobrescreve.
                let (originalHash, originalWalHash) = try readRecoveryEvidence(
                    at: destination, descriptor: descriptor, preserving: preserve, id: id)
                try Task.checkCancellation()
                try stageRecovery(
                    copy, at: destination, id: id, originalHash: originalHash,
                    originalWalHash: originalWalHash)
                try finishRecovery(at: destination, afterRemovingAuxiliary: afterRemovingAuxiliary)
            }
            if preserve {
                AppLog.cache.warning("Arquivo corrompido preservado antes da publicacao de copia validada")
            }
        }
    }

    static func readRecoveryEvidence(
        at destination: URL, descriptor: Int32?, preserving: Bool, id: String
    ) throws -> (String?, String?) {
        var originalHash: String?
        var originalWalHash: String?
        let files =
            [destination] + ["-wal", "-shm"].map { URL(fileURLWithPath: destination.path + $0) }
        for file in files where FileManager.default.fileExists(atPath: file.path) {
            try Task.checkCancellation()
            let contents: Data
            if file == destination, let descriptor {
                // Outro FD do mesmo inode liberaria os locks POSIX.
                let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: false)
                if !preserving {
                    originalHash = try recoveryDigest(handle: handle)
                    continue
                }
                contents = try handle.readToEnd() ?? Data()
                originalHash = recoveryDigest(contents)
            } else {
                contents = try Data(contentsOf: file, options: .mappedIfSafe)
                if file.path == destination.path + "-wal" {
                    originalWalHash = recoveryDigest(contents)
                }
            }
            if preserving {
                let preserved = URL(fileURLWithPath: file.path + ".corrupt-" + id)
                try contents.write(to: preserved, options: .withoutOverwriting)
                try synchronizeRecoveryFile(preserved)
            }
        }
        return (originalHash, originalWalHash)
    }

    static func stageRecovery(
        _ copy: URL, at destination: URL, id: String, originalHash: String?,
        originalWalHash: String?
    ) throws {
        let stage = URL(fileURLWithPath: destination.path + ".recovery-" + id + ".sqlite3")
        let marker = URL(fileURLWithPath: destination.path + ".recovery.json")
        let data = try Data(contentsOf: copy, options: .mappedIfSafe)
        try data.write(to: stage, options: .withoutOverwriting)
        do {
            try synchronizeRecoveryFile(stage)
            let intent = RecoveryIntent(
                id: id, originalHash: originalHash,
                originalWalHash: originalWalHash, stageHash: recoveryDigest(data))
            try JSONEncoder().encode(intent).write(to: marker, options: .atomic)
            try synchronizeRecoveryFile(marker)
            try synchronizeRecoveryFile(destination.deletingLastPathComponent())
        } catch {
            if !recoveryPending(at: destination) {
                do { try FileManager.default.removeItem(at: stage) } catch {
                    AppLog.cache.error(
                        "Falha ao limpar estagio de recuperacao: \(error.localizedDescription, privacy: .public)"
                    )
                }
            }
            throw error
        }
    }

    @discardableResult
    static func resumeRecovery(at destination: URL) throws -> Bool {
        guard recoveryPending(at: destination) else { return false }
        try withCoordination(destination, exclusive: true) {
            let intent = try recoveryIntent(at: destination)
            let stage = URL(fileURLWithPath: destination.path + ".recovery-" + intent.id + ".sqlite3")
            try validate(at: stage)
            guard recoveryDigest(try Data(contentsOf: stage, options: .mappedIfSafe)) == intent.stageHash
            else {
                throw Failure.sqlite("Estagio de recuperacao alterado; arquivos preservados")
            }
            try withReplacementLock(destination) { descriptor in
                let currentHash: String?
                if let descriptor {
                    let handle = FileHandle(fileDescriptor: descriptor, closeOnDealloc: false)
                    currentHash = try recoveryDigest(handle: handle)
                } else {
                    currentHash = nil
                }
                guard currentHash == intent.originalHash || currentHash == intent.stageHash else {
                    throw Failure.sqlite(
                        "Historico alterado durante recuperacao pendente; arquivos preservados")
                }
                let wal = URL(fileURLWithPath: destination.path + "-wal")
                if FileManager.default.fileExists(atPath: wal.path),
                    recoveryDigest(try Data(contentsOf: wal, options: .mappedIfSafe))
                        != intent.originalWalHash {
                    throw Failure.sqlite("WAL alterado durante recuperacao pendente; arquivos preservados")
                }
                try finishRecovery(at: destination)
            }
        }
        AppLog.cache.warning("Recuperacao pendente concluida a partir do estagio validado")
        return true
    }

    static func finishRecovery(at destination: URL, afterRemovingAuxiliary: (() throws -> Void)? = nil) throws {
        let intent = try recoveryIntent(at: destination)
        let stage = URL(fileURLWithPath: destination.path + ".recovery-" + intent.id + ".sqlite3")
        let data = try Data(contentsOf: stage, options: .mappedIfSafe)
        guard recoveryDigest(data) == intent.stageHash else {
            throw Failure.sqlite("Estagio de recuperacao alterado; arquivos preservados")
        }
        try Task.checkCancellation()
        for suffix in ["-wal", "-shm"] {
            let file = URL(fileURLWithPath: destination.path + suffix)
            if FileManager.default.fileExists(atPath: file.path) {
                try FileManager.default.removeItem(at: file)
            }
        }
        try afterRemovingAuxiliary?()
        try data.write(to: destination, options: .atomic)
        try synchronizeRecoveryFile(destination)
        try synchronizeRecoveryFile(destination.deletingLastPathComponent())
        try FileManager.default.removeItem(at: URL(fileURLWithPath: destination.path + ".recovery.json"))
        try synchronizeRecoveryFile(destination.deletingLastPathComponent())
        do { try FileManager.default.removeItem(at: stage) } catch {
            AppLog.cache.error(
                "Recuperacao concluida, mas estagio nao foi removido: \(error.localizedDescription, privacy: .public)"
            )
        }
    }

    private static func recoveryIntent(at destination: URL) throws -> RecoveryIntent {
        let marker = URL(fileURLWithPath: destination.path + ".recovery.json")
        let intent = try JSONDecoder().decode(RecoveryIntent.self, from: Data(contentsOf: marker))
        guard intent.version == 1, let uuid = UUID(uuidString: intent.id), uuid.uuidString == intent.id else {
            throw Failure.sqlite("Registro de recuperacao nao suportado; arquivos preservados")
        }
        return intent
    }

    private static func synchronizeRecoveryFile(_ url: URL) throws {
        let descriptor = open(url.path, O_RDONLY)
        guard descriptor >= 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
        defer { close(descriptor) }
        guard fsync(descriptor) == 0 else { throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO) }
    }
}
