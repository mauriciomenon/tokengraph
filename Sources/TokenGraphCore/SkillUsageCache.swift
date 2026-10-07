import Foundation
#if canImport(Darwin)
    import Darwin
#elseif canImport(Glibc)
    import Glibc
#endif

extension SkillUsageLoader {
    static func load(cacheURL: URL, sources: [DatabaseSource], mirror: URL? = nil) throws -> [SkillEvent] {
        var cache = try loadCache(from: cacheURL, mirror: mirror)
        // 7: identidade por arquivo e retencao historica. Migracao invalida os
        // carimbos antigos e conserva invocacoes com identificador valido.
        var changed = false
        if cache.regra != 7 {
            if (cache.regra ?? 0) < 6 { cache.events = [] }
            cache.regra = 7
            cache.stamps = [:]
            cache.stamp = nil
            cache.events.removeAll { !validSkillName($0.skill) }
            changed = true
        }
        if cache.stamps == nil { cache.stamps = [:] }
        for source in sources {
            try Task.checkCancellation()
            let present = source.databases.filter { FileManager.default.fileExists(atPath: $0.path) }
            guard !present.isEmpty else {
                // Ausencia de fonte nao remove o historico ja importado.
                continue
            }
            let imported = try importSource(
                source.id, tool: source.tool, files: present + source.stampExtras,
                cache: &cache
            ) { try read(source, databases: present) }
            changed = imported || changed
        }
        for source in jsonlSources() {
            let presente = source.roots.contains { FileManager.default.fileExists(atPath: $0.path) }
            guard presente else { continue }
            let imported = try importSource(source.id, tool: source.tool, files: source.roots, cache: &cache) {
                try readJSONL(source)
            }
            changed = imported || changed
        }
        // Carimbos de fontes desativadas saem; eventos historicos permanecem.
        let ids = Set(sources.map(\.id))
        for id in (cache.stamps ?? [:]).keys where !ids.contains(id) {
            cache.stamps?[id] = nil
            changed = true
        }
        try Task.checkCancellation()
        if changed {
            try saveCache(cache, to: cacheURL, mirror: mirror)
        } else if let mirror, (try? UsageArchive.skillMirror(at: mirror)) == nil {
            // Primeira abertura com espelho: copia o cache existente uma vez.
            saveMirror(try JSONEncoder().encode(cache), mirror)
        }
        return cache.events.sorted { $0.date < $1.date }
    }

    private static func importSource(
        _ id: String, tool: String, files: [URL], cache: inout SkillCache,
        readEvents: () throws -> [SkillEvent]
    ) throws -> Bool {
        do {
            let stamp = try Self.stamp(for: files)
            if cache.stamps?[id] == stamp { return false }
            let events = try readEvents()
            cache.events = merged(previous: cache.events, incoming: events, tool: tool)
            cache.stamps?[id] = stamp
            return true
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            AppLog.loader.error(
                "skills: fonte \(id, privacy: .public) falhou: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }

    /// Identidade de cada arquivo impede colisoes da antiga soma/maximo.
    static func stamp(for databases: [URL]) throws -> StampEntry {
        var entries: [SourceFile] = []
        for database in Set(databases).sorted(by: { $0.path < $1.path }) {
            let attributes = try FileManager.default.attributesOfItem(atPath: database.path)
            let files: [URL]
            if attributes[.type] as? FileAttributeType == .typeDirectory {
                files = try FileWalker.filesChecked(in: database, extensions: ["jsonl"])
            } else {
                files = [database]
            }
            for file in files {
                entries.append(try sourceFile(file))
                let wal = URL(fileURLWithPath: file.path + "-wal")
                do { entries.append(try sourceFile(wal)) } catch CocoaError.fileReadNoSuchFile {
                    continue
                }
            }
        }
        return StampEntry(
            size: 0, mtime: 0, walSize: nil, walMtime: nil,
            files: entries.sorted { $0.path < $1.path })
    }

    static func sourceFile(_ file: URL) throws -> SourceFile {
        let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
        var metadata = stat()
        guard stat(file.path, &metadata) == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
        #if canImport(Darwin)
            let changed = Double(metadata.st_ctimespec.tv_sec) + Double(metadata.st_ctimespec.tv_nsec) / 1_000_000_000
        #else
            let changed = Double(metadata.st_ctim.tv_sec) + Double(metadata.st_ctim.tv_nsec) / 1_000_000_000
        #endif
        return SourceFile(
            path: file.resolvingSymlinksInPath().path,
            size: (attributes[.size] as? NSNumber)?.int64Value ?? 0,
            mtime: (attributes[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0,
            creation: (attributes[.creationDate] as? Date)?.timeIntervalSince1970 ?? 0,
            inode: (attributes[.systemFileNumber] as? NSNumber)?.uint64Value ?? 0,
            changeTime: changed)
    }

    static func merged(previous: [SkillEvent], incoming: [SkillEvent], tool: String) -> [SkillEvent] {
        var knownModels: [String: String] = [:]
        for event in previous where event.tool == tool && !event.model.isEmpty {
            knownModels["\(event.date.timeIntervalSince1970)|\(event.skill)"] = event.model
        }
        let changed = Set(incoming.map { "\($0.date.timeIntervalSince1970)|\($0.skill)" })
        return previous.filter {
            $0.tool != tool || !changed.contains("\($0.date.timeIntervalSince1970)|\($0.skill)")
        }
            + incoming.map { event in
                var result = event
                if result.model.isEmpty {
                    result.model = knownModels["\(event.date.timeIntervalSince1970)|\(event.skill)"] ?? ""
                }
                return result
            }
    }

    /// Fonte por arquivos JSONL onde a invocacao e a LEITURA do SKILL.md
    /// (Cursor e omp nao tem tabela de skill). Dedupe pelo carimbo da chamada
    /// (skill + horario), porque o mesmo pedido aparece ecoado no historico.
}
