import Foundation
#if canImport(Darwin)
    import Darwin
#elseif canImport(Glibc)
    import Glibc
#endif

extension SkillUsageLoader {
    struct SourceFile: Codable, Equatable {
        var path: String
        var size: Int64
        var mtime: TimeInterval
        var creation: TimeInterval
        var inode: UInt64
        var changeTime: TimeInterval?
    }

    struct StampEntry: Codable, Equatable {
        var size: Int64
        var mtime: TimeInterval
        /// Gravacao que ainda esta no -wal (sem checkpoint) tem de invalidar o
        /// cache: sem isso o painel de skills congela com a contagem antiga.
        /// Opcional para o cache antigo decodificar.
        var walSize: Int64?
        var walMtime: TimeInterval?
        var files: [SourceFile]?
    }

    struct SkillCache: Codable {
        /// 7: carimbo por arquivo e retencao historica; 6: nome identificador.
        var regra: Int?
        /// Stamps por fonte (id da fonte -> tamanho/mtime do banco). Opcional
        /// para o cache antigo (uma fonte so) decodificar sem quebrar.
        var stamps: [String: StampEntry]?
        var stamp: StampEntry?
        var events: [SkillEvent]
        /// Carimbo por arquivo das fontes em arquivo ("fonte|caminho"): so o
        /// arquivo alterado e relido. Opcional para o cache antigo decodificar.
        var fileStamps: [String: SourceFile]?
        /// Ultima leitura completa pedida em Ajustes.
        var leituraCompleta: SkillDeepScanReport?
    }

    static var cacheURL: URL { AppPaths.skillCacheFile }

    /// `mirror`: historico SQLite com a copia do cache. JSON ausente ou
    /// ilegivel e restaurado dela antes de virar vazio ou erro.
    static func loadCache(from cacheURL: URL, mirror: URL? = nil) throws -> SkillCache {
        do {
            let data = try Data(contentsOf: cacheURL)
            return try JSONDecoder().decode(SkillCache.self, from: data)
        } catch CocoaError.fileReadNoSuchFile {
            return mirroredCache(mirror) ?? SkillCache(stamp: nil, events: [])
        } catch {
            // Cache ilegivel NAO pode virar "sem cache" em silencio: sem o log,
            // uma contagem antiga parecia atual.
            AppLog.loader.error("cache de skills ilegivel: \(error.localizedDescription, privacy: .public)")
            if let restored = mirroredCache(mirror) { return restored }
            throw error
        }
    }

    private static func mirroredCache(_ mirror: URL?) -> SkillCache? {
        guard let mirror else { return nil }
        do {
            guard let data = try UsageArchive.skillMirror(at: mirror) else { return nil }
            let cache = try JSONDecoder().decode(SkillCache.self, from: data)
            AppLog.loader.notice("cache de skills restaurado do historico SQLite")
            return cache
        } catch {
            AppLog.loader.error("copia de skills no SQLite ilegivel: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    static func saveCache(_ cache: SkillCache, to cacheURL: URL, mirror: URL? = nil) throws {
        let data: Data
        do {
            data = try JSONEncoder().encode(cache)
            try data.write(to: cacheURL, options: .atomic)
        } catch {
            AppLog.loader.error("falha ao gravar o cache de skills: \(error.localizedDescription, privacy: .public)")
            throw error
        }
        saveMirror(data, mirror)
    }

    /// Falha na copia nao invalida o JSON ja gravado; fica registrada no log.
    static func saveMirror(_ data: Data, _ mirror: URL?) {
        guard let mirror else { return }
        do {
            try UsageArchive.saveSkillMirror(data, at: mirror)
        } catch {
            AppLog.loader.error("falha ao copiar skills para o SQLite: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Banco com versao no nome: vale o MAIOR numero, nao a maior string
    /// (`state_10` tem de vencer `state_9`, que a ordem lexicografica invertia).
    static func maiorNumerado(em pasta: URL, prefixo: String) -> URL? {
        let arquivos = (try? FileManager.default.contentsOfDirectory(at: pasta, includingPropertiesForKeys: nil)) ?? []
        return
            arquivos
            .filter { $0.lastPathComponent.hasPrefix(prefixo) && $0.pathExtension == "sqlite" }
            .max { lhs, rhs in
                let numero = { (url: URL) -> Int in
                    Int(url.deletingPathExtension().lastPathComponent.dropFirst(prefixo.count)) ?? 0
                }
                return numero(lhs) < numero(rhs)
            }
    }

    /// Uma fonte de skills por banco estruturado. Todas as fontes usam o
    /// proprio indice da ferramenta (nada de varrer rollout gigante nem de
    /// adivinhar leitura de SKILL.md), com o campo do nome da skill e a data
    /// da chamada.
    struct DatabaseSource {
        var id: String
        var tool: String
        /// Uma ferramenta pode ter mais de um banco (Devin CLI e CLI Next):
        /// todos entram na mesma fonte e no mesmo stamp combinado.
        var databases: [URL]
        var query: String
        /// Nomes das skills de uma linha quando o nome nao esta numa coluna: o
        /// Codex e o Cursor so registram a LEITURA do SKILL.md (grep e listagem do
        /// mesmo caminho nao sao uso). Nil usa `skillName(row:)`.
        var extractNames: (([String: String]) -> [String])?
        /// Bancos que entram so no carimbo (nao na consulta): o modelo do Codex
        /// vem do state_N.sqlite, e o carimbo precisa acompanhar esse arquivo.
        var stampExtras: [URL] = []
        /// Modelo por thread quando ele mora em OUTRO banco da ferramenta
        /// (Codex: o item do historico nao guarda modelo, a tabela threads
        /// guarda). A coluna thread_id do item e a chave.
        var modelLookup: (() throws -> [String: String])?
    }

    /// Fontes de invocacao de skill: zcode, Devin (CLI e CLI Next, mesma
    /// colecao), mimocode e opencode. Nova fonte entra aqui; o cache por fonte
    /// guarda o stamp do banco e re-le so o que mudou.
}
