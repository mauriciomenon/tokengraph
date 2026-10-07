import Foundation

extension UsageCache {
    struct LegacyHeader: Decodable {
        var version: Int
        var savedAt: Date
    }
    struct LegacyCandidate {
        let url: URL
        let stamp: FileStamp
        let header: LegacyHeader
    }

    static func importLegacyCaches(at archiveURL: URL, sources: [URL]) throws -> Bool {
        var changed = try UsageArchive.repairLegacyCoverage(at: archiveURL)
        for pending in try UsageArchive.legacyAnonymousScopeRepairs(at: archiveURL) {
            try Task.checkCancellation()
            let content = try UsageArchive.legacyContent(at: archiveURL, source: pending.url, stamp: pending.stamp)
            let header: LegacyHeader
            do {
                header = try content.starts(with: Data("bplist00".utf8))
                    ? PropertyListDecoder().decode(LegacyHeader.self, from: content)
                    : JSONDecoder().decode(LegacyHeader.self, from: content)
            } catch {
                try recordLegacyReadFailure(
                    error, source: pending.url, archive: archiveURL,
                    stamp: pending.stamp, content: content, replay: true)
                continue
            }
            let candidate = LegacyCandidate(url: pending.url, stamp: pending.stamp, header: header)
            if try importLegacyCandidate(candidate, at: archiveURL, content: content, replay: true) { changed = true }
        }
        for candidate in try legacyCandidates(at: archiveURL, sources: sources) {
            try Task.checkCancellation()
            if try importLegacyCandidate(candidate, at: archiveURL) { changed = true }
        }
        return changed
    }

    static func legacyCandidates(at archiveURL: URL, sources: [URL]) throws -> [LegacyCandidate] {
        let imported = try UsageArchive.legacyImports(at: archiveURL)
        var pending: [LegacyCandidate] = []
        for source in Set(sources).sorted(by: { $0.path < $1.path }) {
            try Task.checkCancellation()
            var sourceStamp: FileStamp?
            var sourceData: Data?
            do {
                let stamp = try checkedStamp(for: source)
                if imported[source.path] == stamp { continue }
                let data = try Data(contentsOf: source)
                guard try checkedStamp(for: source) == stamp else {
                    throw LoaderError.message("Cache legado mudou durante a leitura: \(source.lastPathComponent)")
                }
                sourceStamp = stamp
                sourceData = data
                let header =
                    try data.starts(with: Data("bplist00".utf8))
                    ? PropertyListDecoder().decode(LegacyHeader.self, from: data)
                    : JSONDecoder().decode(LegacyHeader.self, from: data)
                guard (4...UsageSnapshot.currentVersion).contains(header.version) else {
                    throw UsageArchive.Failure.schema(Int32(clamping: header.version))
                }
                pending.append(LegacyCandidate(url: source, stamp: stamp, header: header))
            } catch CocoaError.fileReadNoSuchFile {
                continue
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                try recordLegacyReadFailure(
                    error, source: source, archive: archiveURL,
                    stamp: sourceStamp, content: sourceData)
            }
        }
        // Formatos com modelo corrigido entram antes dos anteriores a v8.
        pending.sort {
            $0.header.version == $1.header.version
                ? $0.header.savedAt > $1.header.savedAt : $0.header.version > $1.header.version
        }
        return pending
    }

    static func readLegacyCandidate(
        _ candidate: LegacyCandidate, at archiveURL: URL, content: Data? = nil, replay: Bool = false
    ) throws -> (snapshot: UsageSnapshot, content: Data)? {
        let (source, stamp) = (candidate.url, candidate.stamp)
        let original: UsageSnapshot
        let originalData: Data
        do {
            originalData = try content ?? Data(contentsOf: source)
            if content == nil, try checkedStamp(for: source) != stamp {
                throw LoaderError.message("Cache legado mudou durante a leitura: \(source.lastPathComponent)")
            }
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            try recordLegacyReadFailure(error, source: source, archive: archiveURL)
            return nil
        }
        do {
            original =
                try originalData.starts(with: Data("bplist00".utf8))
                ? PropertyListDecoder().decode(UsageSnapshot.self, from: originalData)
                : JSONDecoder().decode(UsageSnapshot.self, from: originalData)
            guard (4...UsageSnapshot.currentVersion).contains(original.version) else {
                throw UsageArchive.Failure.schema(Int32(clamping: original.version))
            }
            guard
                original.events.allSatisfy({ event in
                    event.input >= 0 && event.output >= 0 && event.cache >= 0 && event.total >= 0
                        && event.date.timeIntervalSince1970.isFinite
                        && event.date >= Date.distantPast && event.date <= Date.distantFuture
                })
            else { throw UsageArchive.Failure.invalidEvent }
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            try recordLegacyReadFailure(
                error, source: source, archive: archiveURL,
                stamp: stamp, content: originalData, replay: replay)
            return nil
        }
        return (original, originalData)
    }

    /// Cache anterior ao snapshot 16 conta o Devin por copias de no. Sem
    /// respostas Devin proprias no historico nao ha com o que comparar: as
    /// linhas anonimas ficam preservadas fora dos totais (no banco migrado em
    /// ordem, essas mesmas linhas foram aposentadas por sobreposicao).
    static func devinNodeCopies(_ snapshot: UsageSnapshot, version: Int, archiveURL: URL) throws -> Set<String> {
        guard version < 16, try !UsageArchive.hasCurrentEvents(at: archiveURL, tool: .devin) else { return [] }
        return Set(try snapshot.events.filter { $0.tool == .devin && $0.sourceEventID == nil }
            .map { try UsageIdentity.fingerprint($0) })
    }

    static func importLegacyCandidate(
        _ candidate: LegacyCandidate, at archiveURL: URL, content: Data? = nil, replay: Bool = false
    ) throws -> Bool {
        guard var input = try readLegacyCandidate(candidate, at: archiveURL, content: content, replay: replay)
        else { return false }
        let original = LegacyMigrationInput(input.snapshot)
        normalizeLegacySnapshot(&input.snapshot)
        var reference = LegacyMigrationReference(archiveURL: archiveURL)
        try reference.identifyAnonymous(in: &input.snapshot)
        var coverage = LegacyMigrationReference.RolloutCoverage()
        if original.version < 8 {
            do {
                coverage = try reference.reconcileRollouts(in: &input.snapshot)
            } catch UsageArchive.Failure.invalidEvent {
                try recordLegacyReadFailure(
                    UsageArchive.Failure.invalidEvent, source: candidate.url,
                    archive: archiveURL, stamp: candidate.stamp, content: input.content, replay: replay)
                return false
            }
        }
        // A v13 corrigiu a contabilizacao; revisoes do leitor nao mudam esse limite.
        let overlaps = (original.version < 13
            ? try reference.uncertainOverlaps(original: original, migrated: input.snapshot) : [])
            .union(try devinNodeCopies(input.snapshot, version: original.version, archiveURL: archiveURL))
        let warning =
            coverage.unverified.isEmpty && overlaps.isEmpty
            ? nil
            : """
            Representacao legada sem identidade ou cobertura demonstrada: registros preservados \
            fora dos totais; consumo adicional nao confirmado.
            """
        do {
            try UsageArchive.save(
                input.snapshot, at: archiveURL,
                legacyImport: (candidate.url.path, candidate.stamp), retiredLegacyScopes: coverage.covered,
                unverifiedLegacyScopes: coverage.unverified, legacyWarning: warning,
                unverifiedLegacyFingerprints: overlaps, legacyContent: input.content, legacyReplay: replay)
        } catch let error as UsageArchive.Failure {
            switch error {
            case .invalidEvent, .duplicateIdentity:
                try recordLegacyReadFailure(
                    error, source: candidate.url, archive: archiveURL,
                    stamp: candidate.stamp, content: input.content, replay: replay)
                return false
            default: throw error
            }
        } catch let error as EncodingError {
            try recordLegacyReadFailure(
                error, source: candidate.url, archive: archiveURL,
                stamp: candidate.stamp, content: input.content, replay: replay)
            return false
        }
        if let warning { AppLog.cache.warning("\(warning, privacy: .public)") }
        return true
    }
}
