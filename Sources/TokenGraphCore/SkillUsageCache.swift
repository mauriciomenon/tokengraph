import Foundation
#if canImport(Darwin)
    import Darwin
#elseif canImport(Glibc)
    import Glibc
#endif

extension SkillUsageLoader {
    static func load(
        cacheURL: URL, sources: [DatabaseSource], fileSources: [FileSkillSource] = [], mirror: URL? = nil
    ) throws -> [SkillEvent] {
        var cache = try loadCache(from: cacheURL, mirror: mirror)
        let migrou = cache.regra != currentRule
        let reler = migrate(&cache)
        var changed = migrou
        if cache.stamps == nil { cache.stamps = [:] }
        if cache.fileStamps == nil { cache.fileStamps = [:] }
        for source in sources {
            try Task.checkCancellation()
            let present = source.databases.filter { FileManager.default.fileExists(atPath: $0.path) }
            guard !present.isEmpty else {
                // Ausencia de fonte nao remove o historico ja importado.
                continue
            }
            let imported = try importSource(
                source.id, tool: source.tool, files: present + source.stampExtras,
                cache: &cache, replaceAll: reler.contains(source.tool)
            ) { try read(source, databases: present) }
            changed = imported || changed
        }
        for source in fileSources {
            changed = try importFiles(source, cache: &cache) || changed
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
        } else if let mirror, (try? UsageArchive.hasSkillMirror(at: mirror)) != true {
            // Primeira abertura com espelho: copia o cache existente uma vez.
            saveMirror(try JSONEncoder().encode(cache), mirror)
        }
        return cache.events.sorted { $0.date < $1.date }
    }

    /// Versao da regra de leitura gravada no cache.
    static let currentRule = 10

    /// 10: skill injetada reconhecida pelo levantamento das skills instaladas (`SkillInjectionIndex`), sem
    /// lista fixa; os arquivos sao relidos uma vez com o indice. Os eventos ja gravados ficam (a releitura
    /// so acrescenta ou troca o mesmo par data e skill); as fontes pesadas (Zcode, Cursor) so na leitura
    /// completa.
    /// 9: skill injetada inteira por hook de inicio de sessao (Claude, CC
    /// Mirror, Qoder) e pelo prompt de sistema (pi, omp); os arquivos sao relidos.
    /// 8: leitores novos (arquivos de Claude, Copilot, Grok, DSH, MiniMax,
    /// Antigravity, pi, omp e Cursor) e regras corrigidas de Codex, Devin,
    /// Hermes, OpenCode e Mimo. A migracao invalida os carimbos e devolve as
    /// ferramentas cujos eventos antigos a releitura substitui (so quando a
    /// fonte existe e e lida sem erro, ver `importSource`).
    private static func migrate(_ cache: inout SkillCache) -> Set<String> {
        guard cache.regra != currentRule else { return [] }
        let anterior = cache.regra ?? 0
        if anterior < 6 { cache.events = [] }
        cache.regra = currentRule
        cache.stamps = [:]
        cache.stamp = nil
        cache.fileStamps = [:]
        cache.events.removeAll { !validSkillName($0.skill) }
        return anterior < 8 ? rereadOnRule8 : []
    }

    /// Ferramentas cuja regra mudou na 8: a contagem antiga tinha leitura
    /// repetida (Codex), data da sessao em vez da chamada (Devin) ou chamadas
    /// faltando (Hermes, OpenCode, Mimo), entao a releitura substitui tudo.
    static let rereadOnRule8: Set<String> = ["codex", "devin", "hermes", "opencode", "mimocode"]

    /// Fonte em arquivos: relê so os arquivos novos ou alterados. Arquivo que
    /// sumiu NAO apaga os eventos ja importados (o usuario apaga as fontes).
    static func importFiles(_ source: FileSkillSource, cache: inout SkillCache) throws -> Bool {
        let pendentes = try files(of: source).compactMap { arquivo -> PendingFile? in
            let chave = "\(source.id)|\(arquivo.path)"
            guard let carimbo = try? sourceFile(arquivo), cache.fileStamps?[chave] != carimbo else { return nil }
            return PendingFile(url: arquivo, key: chave, stamp: carimbo)
        }
        let resultados = try parseInParallel(pendentes, source: source)
        var novos: [SkillEvent] = []
        var mudou = false
        for (indice, pendente) in pendentes.enumerated() {
            // Falhou na leitura paralela: uma segunda tentativa (arquivo em
            // gravacao pode ter a ultima linha cortada); o resto vai ao log.
            let lidos: [SkillEvent]
            do {
                lidos = try resultados.value(at: indice)
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                guard let segunda = try? source.parse(pendente.url, source) else {
                    let arquivo = pendente.url.lastPathComponent
                    let motivo = error.localizedDescription
                    AppLog.loader.error("skills: \(arquivo, privacy: .public) ilegivel: \(motivo, privacy: .public)")
                    continue
                }
                lidos = segunda
            }
            novos += lidos
            cache.fileStamps?[pendente.key] = pendente.stamp
            mudou = true
        }
        if mudou { cache.events = merged(previous: cache.events, incoming: novos, tool: source.tool) }
        return mudou
    }

    struct PendingFile {
        var url: URL
        var key: String
        var stamp: SourceFile
    }

    /// Arquivos da fonte: listados pela propria fonte e pela varredura das raizes.
    private static func files(of source: FileSkillSource) throws -> [URL] {
        var arquivos: [URL] = source.listFiles?() ?? []
        for root in source.roots where FileManager.default.fileExists(atPath: root.path) {
            do {
                arquivos += try FileWalker.filesChecked(in: root, extensions: source.extensions)
                    .filter(source.accepts)
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                let motivo = error.localizedDescription
                AppLog.loader.error("skills: fonte \(source.id, privacy: .public) falhou: \(motivo, privacy: .public)")
            }
        }
        return arquivos
    }

    /// Leitura em paralelo, em lotes, maiores primeiro (como no leitor de tokens do Claude).
    private static func parseInParallel(
        _ pendentes: [PendingFile], source: FileSkillSource
    ) throws -> ParallelSlices<[SkillEvent]> {
        let resultados = ParallelSlices<[SkillEvent]>(count: pendentes.count)
        let ordem = pendentes.indices.sorted { pendentes[$0].stamp.size > pendentes[$1].stamp.size }
        let caminhos = pendentes.map(\.url)
        var inicio = 0
        while inicio < ordem.count {
            try Task.checkCancellation()
            let base = inicio
            let fim = min(base + 32, ordem.count)
            DispatchQueue.concurrentPerform(iterations: fim - base) { deslocamento in
                let indice = ordem[base + deslocamento]
                resultados.store(Result { try source.parse(caminhos[indice], source) }, at: indice)
            }
            inicio = fim
        }
        return resultados
    }

    private static func importSource(
        _ id: String, tool: String, files: [URL], cache: inout SkillCache, replaceAll: Bool = false,
        readEvents: () throws -> [SkillEvent]
    ) throws -> Bool {
        do {
            let stamp = try Self.stamp(for: files)
            if cache.stamps?[id] == stamp { return false }
            let events = try readEvents()
            if replaceAll, let inicio = events.map(\.date).min() {
                // So o trecho que a fonte ainda cobre: historico mais antigo (fonte
                // apagada pelo usuario) continua no cache.
                cache.events.removeAll { $0.tool == tool && $0.date >= inicio }
            }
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
