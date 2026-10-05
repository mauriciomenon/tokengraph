import Foundation
import SQLite3
import Testing
@testable import TokenGraphCore

/// Cobertura de fixture para os caminhos que ja causaram defeito real:
/// eleicao do cache entre as duas copias, `sizeOnDisk` sem dobrar, raizes
/// sobrepostas, raiz-arquivo pela extensao, falha isolada por ferramenta no
/// passe de stamps, piso semanal ancorado na segunda e a grade do mapa de calor
/// (celula fora do periodo nao vira uso).
struct CaminhosDetectadosTests {
    private static func pastaTemporaria(_ nome: String) throws -> URL {
        let base = FileManager.default.temporaryDirectory
            .appendingPathComponent("tg-\(nome)-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base
    }

    static var calendarioFixo: Calendar {
        var calendario = Calendar(identifier: .gregorian)
        calendario.timeZone = TimeZone(secondsFromGMT: 0)!
        // firstWeekday = 1 (domingo) de proposito: e o padrao que fazia o piso
        // por calendario jogar segunda a sabado para a semana anterior.
        calendario.firstWeekday = 1
        return calendario
    }

    static func data(_ ano: Int, _ mes: Int, _ dia: Int, hora: Int = 0) -> Date {
        calendarioFixo.date(from: DateComponents(year: ano, month: mes, day: dia, hour: hora))!
    }

    static func evento(_ data: Date, tokens: Int, tool: ToolID = .claude) -> TokenEvent {
        TokenEvent(date: data, tool: tool, model: "m", input: tokens, output: 0, total: tokens)
    }

    // MARK: - Cache

    /// Entre as duas copias (suporte e portatil) vale a MAIS NOVA por `savedAt`,
    /// nao a primeira que decodifica. Antes a copia principal velha vencia a
    /// portatil fresca e o app varria tudo de novo.
    @Test func cacheEleitoOMaisNovo() throws {
        let pasta = try Self.pastaTemporaria("cache-eleicao")
        defer { try? FileManager.default.removeItem(at: pasta) }

        let velho = pasta.appendingPathComponent("a-velho.plist")
        let novo = pasta.appendingPathComponent("b-novo.plist")
        let antigo = UsageSnapshot(
            savedAt: Date(timeIntervalSince1970: 1_000), stamps: [:],
            events: [Self.evento(Self.data(2026, 3, 4), tokens: 1)])
        let recente = UsageSnapshot(
            savedAt: Date(timeIntervalSince1970: 2_000), stamps: [:],
            events: [Self.evento(Self.data(2026, 3, 4), tokens: 7)])
        let codificador = JSONEncoder()
        try codificador.encode(antigo).write(to: velho)
        try codificador.encode(recente).write(to: novo)

        // O velho vem PRIMEIRO: se a eleicao pegasse o primeiro decodificavel,
        // o resultado seria o de 1 token.
        let eleito = UsageCache.load(sources: [velho, novo])
        #expect(eleito?.events.first?.total == 7, "cache elegeu a copia errada")
        #expect(eleito?.savedAt == recente.savedAt)
    }

    /// Arquivo de versao nao suportada (abaixo do minimo) e ignorado em silencio
    /// e nao derruba a leitura da outra copia.
    @Test func cacheDeVersaoAntigaNaoVenceNemDerruba() throws {
        let pasta = try Self.pastaTemporaria("cache-versao")
        defer { try? FileManager.default.removeItem(at: pasta) }

        let antigo = pasta.appendingPathComponent("a-antigo.plist")
        let valido = pasta.appendingPathComponent("b-valido.plist")
        var legado = UsageSnapshot(
            savedAt: Date(timeIntervalSince1970: 9_000), stamps: [:],
            events: [Self.evento(Self.data(2026, 3, 4), tokens: 99)])
        legado.version = 3
        let atual = UsageSnapshot(
            savedAt: Date(timeIntervalSince1970: 1_000), stamps: [:],
            events: [Self.evento(Self.data(2026, 3, 4), tokens: 5)])
        let codificador = JSONEncoder()
        try codificador.encode(legado).write(to: antigo)
        try codificador.encode(atual).write(to: valido)

        let eleito = UsageCache.load(sources: [antigo, valido])
        #expect(eleito?.events.first?.total == 5, "versao antiga venceu so por ser mais nova")
        #expect(eleito?.version == UsageSnapshot.currentVersion)
    }

    /// O indicador de espaco conta UMA copia (o maior arquivo), nunca a soma das
    /// duas: somar inflava para cerca do dobro.
    @Test func sizeOnDiskContaUmaCopiaSo() throws {
        let pasta = try Self.pastaTemporaria("cache-tamanho")
        defer { try? FileManager.default.removeItem(at: pasta) }

        let arquivoMaior = pasta.appendingPathComponent("a.plist")
        let arquivoMenor = pasta.appendingPathComponent("b.plist")
        try Data(repeating: 0x41, count: 4_096).write(to: arquivoMaior)
        try Data(repeating: 0x42, count: 1_024).write(to: arquivoMenor)

        let tamanho = UsageCache.sizeOnDisk(paths: [arquivoMaior, arquivoMenor])
        #expect(tamanho == 4_096, "sizeOnDisk somou as copias em vez de pegar a maior")
    }

    // MARK: - Origens

    /// Origem customizada repetida, filha da canonica, ou PAI de uma canonica
    /// nao entra duas vezes: a varredura somava o mesmo arquivo e dobrava o
    /// total da ferramenta.
    @Test func origemCustomAninhadaNaoDuplicaRaizes() throws {
        let canonica = try #require(ToolID.claude.sessionRoots.first)
        let repetida = canonica
        let filha = canonica.appendingPathComponent("sessoes")
        let pai = canonica.deletingLastPathComponent()
        let solta = FileManager.default.temporaryDirectory
            .appendingPathComponent("tg-origem-solta-\(UUID().uuidString)")

        let raizes = UsageSources.stampRoots(for: .claude, custom: [repetida, filha, pai, solta])
        let chaves = raizes.map { $0.resolvingSymlinksInPath().path }

        #expect(chaves.filter { $0 == canonica.resolvingSymlinksInPath().path }.count == 1)
        #expect(!chaves.contains(filha.resolvingSymlinksInPath().path), "origem filha entrou")
        // Origem que CONTEM a canonica e mantida: o conteudo fora dela precisa
        // ser lido (a subarvore canonica e pulada por `coveredSubroots`).
        #expect(chaves.contains(pai.resolvingSymlinksInPath().path), "origem pai foi descartada")
        #expect(chaves.contains(solta.resolvingSymlinksInPath().path), "origem solta foi descartada")
        #expect(Set(chaves).count == chaves.count, "raizes repetidas na saida")
        #expect(UsageSources.coveredSubroots(for: .claude, custom: [pai])
            .map { $0.resolvingSymlinksInPath().path } == [canonica.resolvingSymlinksInPath().path])
    }

    /// O complemento lido pelos carregadores dedicados usa o MESMO dedupe do
    /// carimbo: origem igual, dentro ou ACIMA de uma raiz canonica nunca entra
    /// (a varredura e recursiva e o mesmo arquivo seria contado duas vezes).
    @Test func complementoLeSoAsExtras() throws {
        let canonica = try #require(ToolID.claude.sessionRoots.first)
        let filha = canonica.appendingPathComponent("projetos")
        let pai = canonica.deletingLastPathComponent()
        let solta = FileManager.default.temporaryDirectory
            .appendingPathComponent("tg-extra-solta-\(UUID().uuidString)")

        let extras = UsageSources.extraRoots(for: .claude, custom: [canonica, filha, pai, solta])
        let chaves = Set(extras.map { $0.resolvingSymlinksInPath().path })
        #expect(!chaves.contains(canonica.resolvingSymlinksInPath().path), "raiz canonica voltou para as extras")
        #expect(!chaves.contains(filha.resolvingSymlinksInPath().path), "origem dentro da canonica entrou")
        // A origem acima da canonica entra na LEITURA (e a canonica fica marcada
        // como coberta, para o arquivo nao ser contado duas vezes).
        #expect(chaves.contains(pai.resolvingSymlinksInPath().path), "origem acima da canonica sumiu")
        #expect(
            chaves.contains(solta.resolvingSymlinksInPath().path)
                || !FileManager.default.fileExists(atPath: solta.path))
        #expect(Set(chaves).count == chaves.count)

        // A propriedade que evita a contagem dupla, para qualquer ferramenta.
        for tool in ToolID.allCases {
            let canonicas = Set(tool.sessionRoots.map { $0.resolvingSymlinksInPath().path })
            let extrasDaFerramenta = UsageSources.extraRoots(for: tool, custom: tool.sessionRoots + [pai])
            for raiz in extrasDaFerramenta {
                #expect(!canonicas.contains(raiz.resolvingSymlinksInPath().path))
            }
        }
    }

    /// Origem declarada que CONTEM uma raiz canonica (ex.: `~/.omp` para a
    /// canonica `~/.omp/agent/sessions`): a pasta e lida, pulando a subarvore
    /// canonica, porque os mesmos arquivos ja vieram pelo carregador dedicado.
    /// Antes a origem era descartada inteira e o conteudo fora da canonica ficava
    /// invisivel; ler tudo contaria o mesmo consumo duas vezes.
    @Test func origemAcimaDaCanonicaLeASubarvoreNaoCoberta() throws {
        let canonica = try #require(ToolID.claude.sessionRoots.first)
        let pai = canonica.deletingLastPathComponent()
        let caminhoPai = pai.resolvingSymlinksInPath().path
        let caminhoCanonica = canonica.resolvingSymlinksInPath().path

        #expect(UsageSources.extraRoots(for: .claude, custom: [pai])
            .map { $0.resolvingSymlinksInPath().path } == [caminhoPai],
            "origem acima da canonica foi descartada")
        #expect(UsageSources.coveredSubroots(for: .claude, custom: [pai])
            .map { $0.resolvingSymlinksInPath().path } == [caminhoCanonica],
            "subarvore canonica nao foi marcada como coberta")
        // Origem DENTRO da canonica continua fora da leitura (ja coberta).
        let filha = canonica.appendingPathComponent("sessoes")
        #expect(UsageSources.extraRoots(for: .claude, custom: [filha]).isEmpty)

        // E o filtro de leitura pula mesmo o que esta coberto.
        let pasta = try Self.pastaTemporaria("skip-inside")
        defer { try? FileManager.default.removeItem(at: pasta) }
        let coberta = pasta.appendingPathComponent("canonica")
        try FileManager.default.createDirectory(at: coberta, withIntermediateDirectories: true)
        let linha = #"{"input_tokens":7,"output_tokens":3,"timestamp":1789481219}"#
        try linha.write(
            to: pasta.appendingPathComponent("fora.jsonl"), atomically: true, encoding: .utf8)
        try linha.write(
            to: coberta.appendingPathComponent("dentro.jsonl"), atomically: true, encoding: .utf8)

        let semPulo = try ExtraJSONLLoader.loadWithCoverage(.omp, roots: [pasta])
        let comPulo = try ExtraJSONLLoader.loadWithCoverage(.omp, roots: [pasta], skipInside: [coberta])
        #expect(semPulo.events.count == 2)
        #expect(comPulo.events.count == 1, "subarvore coberta foi lida de novo")
        let tudoPulado = try ExtraJSONLLoader.loadWithCoverage(.omp, roots: [pasta], skipInside: [pasta])
        #expect(tudoPulado.events.isEmpty)
    }

    /// Raiz-arquivo entra pela EXTENSAO, sem depender do catalogo de `accepts` da
    /// ferramenta: foi um banco fora do catalogo que congelou o Devin. Um arquivo
    /// de extensao desconhecida nao entra.
    @Test func raizArquivoEntraPelaExtensao() throws {
        let pasta = try Self.pastaTemporaria("raiz-arquivo")
        defer { try? FileManager.default.removeItem(at: pasta) }

        let banco = pasta.appendingPathComponent("historico.db")
        let texto = pasta.appendingPathComponent("notas.toml")
        try Data("x".utf8).write(to: banco)
        try Data("x".utf8).write(to: texto)

        // .claude nao declara "db" no catalogo; ainda assim o arquivo e stampavel.
        let stamps = try UsageCache.currentStamps(roots: { tool in
            tool == .claude ? [banco, texto] : []
        })
        #expect(stamps[banco.path] != nil, "raiz-arquivo fora do catalogo nao foi stampada")
        #expect(stamps[texto.path] == nil, "arquivo de extensao desconhecida entrou")
    }

    /// Falha de leitura de UMA ferramenta nao derruba o passe inteiro: ela entra
    /// em `failedTools` e as demais seguem carimbadas.
    @Test func scanStampsIsolaFalhaPorFerramenta() throws {
        let pasta = try Self.pastaTemporaria("stamps-falha")
        defer { try? FileManager.default.removeItem(at: pasta) }

        let bom = pasta.appendingPathComponent("bom.jsonl")
        let ruim = pasta.appendingPathComponent("ruim.jsonl")
        try Data("x".utf8).write(to: bom)
        try Data("x".utf8).write(to: ruim)

        struct FalhaDeLeitura: Error {}
        let passe = UsageCache.scanStamps(
            roots: { tool in
                switch tool {
                case .claude: return [ruim]
                case .codex: return [bom]
                default: return []
                }
            },
            readStamp: { url in
                if url.lastPathComponent == "ruim.jsonl" { throw FalhaDeLeitura() }
                return FileStamp(path: url.path, size: 1, mtime: 0)
            })

        #expect(passe.failedTools == [.claude], "a falha nao ficou restrita a ferramenta")
        #expect(passe.stamps[bom.path] != nil, "a outra ferramenta deveria seguir stampada")
        #expect(passe.stamps[ruim.path] == nil)
    }

    // MARK: - SQLite

    /// Ler o banco de OUTRA ferramenta nao pode alterar o arquivo: abrir em
    /// leitura-escrita como ultima conexao checkpointa o `-wal` dentro do banco e
    /// apaga os auxiliares. O estado "dono fechado" e simulado com um banco em
    /// WAL cujo `-wal` ficou quente e sem `-shm`.
    @Test func leituraNaoAlteraBancoDeTerceiro() throws {
        let pasta = try Self.pastaTemporaria("sqlite-leitura")
        defer { try? FileManager.default.removeItem(at: pasta) }
        let origem = pasta.appendingPathComponent("origem")
        let leitura = pasta.appendingPathComponent("leitura")
        try FileManager.default.createDirectory(at: origem, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: leitura, withIntermediateDirectories: true)

        let banco = origem.appendingPathComponent("estado.db")
        var conexao: OpaquePointer?
        #expect(sqlite3_open(banco.path, &conexao) == SQLITE_OK)
        #expect(sqlite3_exec(conexao,
            "PRAGMA journal_mode=WAL; CREATE TABLE t(x INTEGER); INSERT INTO t VALUES (1),(2);", nil, nil,
            nil) == SQLITE_OK)
        // Copia com a conexao ABERTA: o `-wal` esta quente e ainda nao foi
        // checkpointado; o `-shm` fica para tras (dono fechado).
        let copiaBanco = leitura.appendingPathComponent("estado.db")
        let copiaWal = leitura.appendingPathComponent("estado.db-wal")
        try FileManager.default.copyItem(at: banco, to: copiaBanco)
        try FileManager.default.copyItem(at: origem.appendingPathComponent("estado.db-wal"), to: copiaWal)
        sqlite3_close(conexao)
        #expect(FileManager.default.fileExists(atPath: copiaWal.path))

        let antesBanco = try FileManager.default.attributesOfItem(atPath: copiaBanco.path)
        let antesWal = try FileManager.default.attributesOfItem(atPath: copiaWal.path)
        let linhas = try SQLite.query(copiaBanco, sql: "SELECT count(*) AS n FROM t")
        #expect(linhas.first?["n"] == "2")

        let depoisBanco = try FileManager.default.attributesOfItem(atPath: copiaBanco.path)
        let depoisWal = try FileManager.default.attributesOfItem(atPath: copiaWal.path)
        #expect(FileManager.default.fileExists(atPath: copiaWal.path), "a leitura checkpointou e apagou o wal do dono")
        #expect((depoisBanco[.size] as? Int64) == (antesBanco[.size] as? Int64), "a leitura alterou o banco do dono")
        #expect((depoisWal[.size] as? Int64) == (antesWal[.size] as? Int64), "a leitura alterou o wal do dono")
    }
}
