import Foundation
import CryptoKit

enum DSHLoader {
    static let readerVersion = 2
    struct Chave: Hashable {
        let sessao: String
        let registro: String
    }

    static func load(
        roots: [URL] = ToolID.dsh.sessionRoots, calendar: Calendar = .current, historicalEvents: [TokenEvent] = []
    ) throws -> (events: [TokenEvent], detail: String) {
        let ordenados = try arquivosDeUso(roots).sorted { $0.path < $1.path }
        var eventos: [Chave: TokenEvent] = [:]
        var cobertas = Set<Chave>()
        for arquivo in ordenados where ehTranscript(arquivo) {
            try lerTranscript(arquivo, calendar: calendar, eventos: &eventos, cobertas: &cobertas)
        }
        var diarios: [Chave: TokenEvent] = [:]
        var avisos: [String] = []
        for arquivo in ordenados where arquivo.lastPathComponent == "usage-stats-cache.json" {
            try lerCache(
                arquivo, context: CacheContext(calendar: calendar, historicalEvents: historicalEvents),
                transcripts: &eventos, eventos: &diarios, avisos: &avisos)
        }
        var saida = Array(eventos.values) + Array(diarios.values)
        var semData = 0
        for arquivo in ordenados
        where !ehTranscript(arquivo)
            && !["usage-stats-cache.json", "usage-ledger.json"].contains(arquivo.lastPathComponent) {
            try ExtraJSONLLoader.collect(file: arquivo, tool: .dsh, into: &saida, onUndated: { semData += 1 })
        }
        var detalhe = "Consumo DSH por mensagem; cache e raciocinio sem dupla contagem."
        if !diarios.isEmpty { detalhe += " \(diarios.count) registro(s) diario(s) de sessoes sem mensagens medidas." }
        if semData > 0 { detalhe += " \(semData) registro(s) generico(s) sem data ignorados." }
        let ledgers = ordenados.filter { $0.lastPathComponent == "usage-ledger.json" }
        if saida.isEmpty {
            saida = try lerLedgers(ledgers)
            detalhe = "Consumo DSH do ledger legado, sem fonte por sessao disponivel."
        } else if !ledgers.isEmpty {
            detalhe += " Ledger agregado sem identidade nao somado as sessoes."
        }
        if saida.isEmpty { detalhe = "Uso DSH nao medido na fonte local; nao equivale a consumo zero." }
        if !avisos.isEmpty { detalhe += " Avisos: " + Set(avisos).sorted().joined(separator: " ") }
        saida.sort { $0.date < $1.date }
        return (saida, detalhe)
    }

    private static func arquivosDeUso(_ roots: [URL]) throws -> Set<URL> {
        var arquivos = Set<URL>()
        for raiz in roots {
            var pasta: ObjCBool = false
            guard FileManager.default.fileExists(atPath: raiz.path, isDirectory: &pasta) else { continue }
            let candidatos =
                pasta.boolValue
                ? try FileWalker.filesChecked(
                    in: raiz, extensions: ["json", "jsonl", "zstd"],
                    excludingDirectories: ExtraJSONLLoader.excludedDirectories)
                : [raiz]
            for arquivo in candidatos
            where ehTranscript(arquivo)
                || (["json", "jsonl"].contains(arquivo.pathExtension)
                    && ExtraJSONLLoader.isUsageFile(arquivo, in: raiz)) {
                arquivos.insert(arquivo.resolvingSymlinksInPath())
            }
        }
        return arquivos
    }

    private static func lerLedgers(_ arquivos: [URL]) throws -> [TokenEvent] {
        var lidos = Set<SHA256.Digest>()
        var eventos: [TokenEvent] = []
        for arquivo in arquivos {
            let dados = try Data(contentsOf: arquivo)
            guard lidos.insert(SHA256.hash(data: dados)).inserted else { continue }
            let objeto = try JSONSerialization.jsonObject(with: dados)
            eventos.append(contentsOf: try ExtraJSONLLoader.checkedEventsFromValue(objeto, tool: .dsh))
        }
        return eventos
    }

    private static func ehTranscript(_ arquivo: URL) -> Bool {
        let nome = arquivo.lastPathComponent
        return (nome == "session.jsonl" || nome == "session.jsonl.zstd")
            || (nome.hasPrefix("session.v") && (nome.hasSuffix(".jsonl") || nome.hasSuffix(".jsonl.zstd")))
    }

    private static func lerTranscript(
        _ arquivo: URL, calendar: Calendar, eventos: inout [Chave: TokenEvent], cobertas: inout Set<Chave>
    ) throws {
        var sessao: String?
        var requisicao = MetadadosDaRequisicao()
        func consumir(_ linha: String) throws {
            guard !linha.isEmpty else { return }
            guard let objeto = JSONValue.object(try JSONSerialization.jsonObject(with: Data(linha.utf8))) else {
                throw LoaderError.message("DSH: registro JSON sem objeto em \(arquivo.lastPathComponent).")
            }
            if JSONValue.string(objeto["type"]) == "session" {
                guard let id = JSONValue.string(objeto["id"]),
                    let versao = JSONValue.int(objeto["version"]), (0...4).contains(versao)
                else {
                    throw LoaderError.message("DSH: cabecalho de sessao nao suportado em \(arquivo.lastPathComponent).")
                }
                sessao = id
                requisicao = MetadadosDaRequisicao()
                return
            }
            if try requisicao.consumir(objeto) { return }
            guard let medicao = try mensagem(objeto, sessao: sessao, requisicao: requisicao) else { return }
            var consumo = medicao.evento
            let chave = medicao.chave
            if let anterior = eventos[chave],
                (anterior.input, anterior.output, anterior.cache, anterior.total, anterior.model) != (
                    consumo.input, consumo.output, consumo.cache, consumo.total, consumo.model
                ) {
                throw LoaderError.message("DSH: consumo divergente entre copias da mesma mensagem.")
            }
            consumo.metadata?.sourcePath = arquivo.path
            consumo.metadata = try UsageMetadataCapture.preservingMetadata(eventos[chave]?.metadata,
                                                                          current: consumo.metadata)
            eventos[chave] = consumo
            let cobertura = chaveCobertura(chave.sessao, data: consumo.date, modelo: consumo.model, calendar: calendar)
            cobertas.insert(cobertura)
        }
        do {
            if arquivo.pathExtension == "zstd" {
                try ZstdJSONL.forEachLine(in: arquivo, consumir)
            } else {
                try FileWalker.forEachJSONL(in: arquivo, consumir)
            }
        } catch {
            if error is CancellationError { throw error }
            throw LoaderError.message("DSH: falha em \(arquivo.lastPathComponent): \(error.localizedDescription)")
        }
    }

    private static func mensagem(
        _ objeto: [String: Any], sessao: String?, requisicao: MetadadosDaRequisicao
    ) throws -> (chave: Chave, evento: TokenEvent)? {
        guard JSONValue.string(objeto["type"]) == "assistant/message",
            let dados = JSONValue.object(objeto["data"])
        else { return nil }
        let ultimoUso = {
            (dados["stream"] as? [[String: Any]] ?? []).reversed().lazy.compactMap { item -> [String: Any]? in
                guard let chunk = JSONValue.object(item["chunk"]),
                    JSONValue.string(chunk["type"]) == "usage"
                else { return nil }
                return JSONValue.object(chunk["usage"])
            }.first
        }
        guard let uso = JSONValue.object(dados["usage"]) ?? ultimoUso() else { return nil }
        guard let sessao, let data = JSONValue.date(objeto["time"]) else {
            throw LoaderError.message("DSH: consumo sem sessao ou data.")
        }
        let mensagem = JSONValue.object(dados["message"]) ?? [:]
        let origem = JSONValue.object(mensagem["source"]) ?? [:]
        let registro =
            JSONValue.string(mensagem["id"])
            ?? JSONValue.int(objeto["seq"]).map { "seq:\($0)" }
        guard let registro else { throw LoaderError.message("DSH: consumo sem identidade.") }
        var consumo = try evento(
            uso, data: data, modelo: JSONValue.string(origem["model"]) ?? "",
            provedor: JSONValue.string(origem["provider"]),
            record: requisicao.detalhes(objeto, dados: dados, mensagem: mensagem, origem: origem), origin: "selected")
        consumo.sourceEventID = "\(sessao):\(registro)"
        consumo.metadata?.sessionID = sessao
        consumo.metadata?.requestID = registro
        guard consumo.total > 0 else { return nil }
        return (Chave(sessao: sessao, registro: registro), consumo)
    }

    static func evento(
        _ uso: [String: Any], data: Date, modelo: String, provedor: String? = nil,
        record: [String: Any] = [:], origin: String = "selected"
    ) throws -> TokenEvent {
        var contadores: [String: Int] = [:]
        let campos = [
            "inputTokens", "outputTokens", "cacheReadTokens", "cacheWriteTokens", "reasoningTokens", "totalTokens"
        ]
        for campo in campos {
            guard let bruto = uso[campo] else { continue }
            guard let numero = bruto as? NSNumber, CFGetTypeID(numero) != CFBooleanGetTypeID(),
                let valor = JSONValue.int(bruto), valor >= 0, numero.doubleValue == Double(valor)
            else {
                throw LoaderError.message("DSH: contador invalido \(campo).")
            }
            contadores[campo] = valor
        }
        guard let entrada = contadores["inputTokens"], let saida = contadores["outputTokens"] else {
            throw LoaderError.message("DSH: consumo sem IN ou OUT.")
        }
        let cache = (contadores["cacheReadTokens"] ?? 0).addingReportingOverflow(contadores["cacheWriteTokens"] ?? 0)
        let prompt = entrada.addingReportingOverflow(cache.partialValue)
        let soma = prompt.partialValue.addingReportingOverflow(saida)
        guard !cache.overflow, !prompt.overflow, !soma.overflow else {
            throw LoaderError.message("DSH: soma de tokens fora do limite.")
        }
        let total = contadores["totalTokens"] ?? soma.partialValue
        guard total >= soma.partialValue, total >= saida,
            (contadores["reasoningTokens"] ?? 0) <= saida
        else {
            throw LoaderError.message("DSH: total ou raciocinio incompativel com IN e OUT.")
        }
        return TokenEvent(
            date: data, tool: .dsh, model: modelo, input: total - saida,
            output: saida, cache: cache.partialValue, total: total, provider: provedor,
            metadata: try UsageMetadataCapture.capture(usage: uso, record: record, model: modelo,
                                                       origin: origin, dateField: record["time"] == nil ? nil : "time"))
    }

    static func chaveCobertura(_ sessao: String, data: Date, modelo: String, calendar: Calendar) -> Chave {
        let nome = modelo.split(separator: "/").last.map(String.init) ?? modelo
        return Chave(sessao: sessao, registro: "\(calendar.startOfDay(for: data).timeIntervalSince1970):\(nome)")
    }

    static func dataDoBucket(_ dia: String, calendar: Calendar) throws -> Date {
        let partes = dia.split(separator: "-").compactMap { Int($0) }
        guard dia.count == 10, partes.count == 3 else {
            throw LoaderError.message("DSH: data de bucket diario invalida.")
        }
        let componentes = DateComponents(year: partes[0], month: partes[1], day: partes[2])
        guard let data = calendar.date(from: componentes),
            calendar.dateComponents([.year, .month, .day], from: data) == componentes
        else {
            throw LoaderError.message("DSH: dia de bucket diario inexistente.")
        }
        return calendar.startOfDay(for: data)
    }
}
