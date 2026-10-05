import Foundation
import CryptoKit

enum DSHLoader {
    private struct Chave: Hashable {
        let sessao: String
        let registro: String
    }

    static func load(
        roots: [URL] = ToolID.dsh.sessionRoots, calendar: Calendar = .current
    ) throws -> (events: [TokenEvent], detail: String) {
        let ordenados = try arquivosDeUso(roots).sorted { $0.path < $1.path }
        var eventos: [Chave: TokenEvent] = [:]
        var cobertas = Set<Chave>()
        for arquivo in ordenados where ehTranscript(arquivo) {
            try lerTranscript(arquivo, calendar: calendar, eventos: &eventos, cobertas: &cobertas)
        }
        var diarios: [Chave: TokenEvent] = [:]
        for arquivo in ordenados where arquivo.lastPathComponent == "usage-stats-cache.json" {
            try lerCache(arquivo, calendar: calendar, cobertas: cobertas, eventos: &diarios)
        }
        var saida = Array(eventos.values) + Array(diarios.values)
        var semData = 0
        for arquivo in ordenados where !ehTranscript(arquivo)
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
        saida.sort { $0.date < $1.date }
        return (saida, detalhe)
    }

    private static func arquivosDeUso(_ roots: [URL]) throws -> Set<URL> {
        var arquivos = Set<URL>()
        for raiz in roots {
            var pasta: ObjCBool = false
            guard FileManager.default.fileExists(atPath: raiz.path, isDirectory: &pasta) else { continue }
            let candidatos = pasta.boolValue
                ? try FileWalker.filesChecked(
                    in: raiz, extensions: ["json", "jsonl", "zstd"],
                    excludingDirectories: ExtraJSONLLoader.excludedDirectories)
                : [raiz]
            for arquivo in candidatos where ehTranscript(arquivo)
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
            eventos.append(contentsOf: ExtraJSONLLoader.eventsFromValue(objeto, tool: .dsh))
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
        func consumir(_ linha: String) throws {
            guard !linha.isEmpty else { return }
            guard let objeto = JSONValue.object(try JSONSerialization.jsonObject(with: Data(linha.utf8))) else {
                throw LoaderError.message("DSH: registro JSON sem objeto em \(arquivo.lastPathComponent).")
            }
            if JSONValue.string(objeto["type"]) == "session" {
                guard let id = JSONValue.string(objeto["id"]),
                      let versao = JSONValue.int(objeto["version"]), (0...4).contains(versao) else {
                    throw LoaderError.message("DSH: cabecalho de sessao nao suportado em \(arquivo.lastPathComponent).")
                }
                sessao = id
                return
            }
            guard let medicao = try mensagem(objeto, sessao: sessao) else { return }
            let consumo = medicao.evento
            let chave = medicao.chave
            if let anterior = eventos[chave], anterior != consumo {
                throw LoaderError.message("DSH: consumo divergente entre copias da mesma mensagem.")
            }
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
        _ objeto: [String: Any], sessao: String?
    ) throws -> (chave: Chave, evento: TokenEvent)? {
        guard JSONValue.string(objeto["type"]) == "assistant/message",
              let dados = JSONValue.object(objeto["data"]) else { return nil }
        let ultimoUso = {
            (dados["stream"] as? [[String: Any]] ?? []).reversed().lazy.compactMap { item -> [String: Any]? in
                guard let chunk = JSONValue.object(item["chunk"]),
                      JSONValue.string(chunk["type"]) == "usage" else { return nil }
                return JSONValue.object(chunk["usage"])
            }.first
        }
        guard let uso = JSONValue.object(dados["usage"]) ?? ultimoUso() else { return nil }
        guard let sessao, let data = JSONValue.date(objeto["time"]) else {
            throw LoaderError.message("DSH: consumo sem sessao ou data.")
        }
        let mensagem = JSONValue.object(dados["message"]) ?? [:]
        let origem = JSONValue.object(mensagem["source"]) ?? [:]
        let registro = JSONValue.string(mensagem["id"])
            ?? JSONValue.int(objeto["seq"]).map { "seq:\($0)" }
        guard let registro else { throw LoaderError.message("DSH: consumo sem identidade.") }
        let consumo = try evento(uso, data: data, modelo: JSONValue.string(origem["model"]) ?? "",
                                provedor: JSONValue.string(origem["provider"]))
        guard consumo.total > 0 else { return nil }
        return (Chave(sessao: sessao, registro: registro), consumo)
    }

    private static func evento(
        _ uso: [String: Any], data: Date, modelo: String, provedor: String? = nil
    ) throws -> TokenEvent {
        var contadores: [String: Int] = [:]
        let campos = [
            "inputTokens", "outputTokens", "cacheReadTokens", "cacheWriteTokens", "reasoningTokens", "totalTokens"
        ]
        for campo in campos {
            guard let bruto = uso[campo] else { continue }
            guard let numero = bruto as? NSNumber, CFGetTypeID(numero) != CFBooleanGetTypeID(),
                  let valor = JSONValue.int(bruto), valor >= 0, numero.doubleValue == Double(valor) else {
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
              (contadores["reasoningTokens"] ?? 0) <= saida else {
            throw LoaderError.message("DSH: total ou raciocinio incompativel com IN e OUT.")
        }
        return TokenEvent(date: data, tool: .dsh, model: modelo, input: total - saida,
                          output: saida, cache: cache.partialValue, total: total, provider: provedor)
    }

    private static func lerCache(
        _ arquivo: URL, calendar: Calendar, cobertas: Set<Chave>, eventos: inout [Chave: TokenEvent]
    ) throws {
        guard let objeto = JSONValue.object(try JSONSerialization.jsonObject(with: Data(contentsOf: arquivo))),
              JSONValue.int(objeto["version"]) == 5, let sessoes = JSONValue.object(objeto["sessions"]) else {
            throw LoaderError.message("DSH: schema de cache diario nao suportado.")
        }
        for (id, valor) in sessoes {
            guard let sessao = JSONValue.object(valor), let dias = JSONValue.object(sessao["days"]) else { continue }
            for (dia, valor) in dias {
                let data = try dataDoBucket(dia, calendar: calendar)
                guard let diario = JSONValue.object(valor),
                      let modelos = JSONValue.object(diario["models"]) else {
                    throw LoaderError.message("DSH: bucket diario sem data ou modelos.")
                }
                for (modelo, valor) in modelos {
                    guard !cobertas.contains(chaveCobertura(id, data: data, modelo: modelo, calendar: calendar)) else {
                        continue
                    }
                    guard let uso = JSONValue.object(valor) else {
                        throw LoaderError.message("DSH: bucket diario sem contadores.")
                    }
                    let consumo = try evento(uso, data: data, modelo: modelo)
                    guard consumo.total > 0 else { continue }
                    let chave = Chave(sessao: id, registro: "\(dia):\(modelo)")
                    if let anterior = eventos[chave], anterior != consumo {
                        throw LoaderError.message("DSH: caches diarios divergentes para a mesma sessao.")
                    }
                    eventos[chave] = consumo
                }
            }
        }
    }

    private static func chaveCobertura(_ sessao: String, data: Date, modelo: String, calendar: Calendar) -> Chave {
        let nome = modelo.split(separator: "/").last.map(String.init) ?? modelo
        return Chave(sessao: sessao, registro: "\(calendar.startOfDay(for: data).timeIntervalSince1970):\(nome)")
    }

    private static func dataDoBucket(_ dia: String, calendar: Calendar) throws -> Date {
        let partes = dia.split(separator: "-").compactMap { Int($0) }
        guard dia.count == 10, partes.count == 3 else {
            throw LoaderError.message("DSH: data de bucket diario invalida.")
        }
        let componentes = DateComponents(year: partes[0], month: partes[1], day: partes[2])
        guard let data = calendar.date(from: componentes),
              calendar.dateComponents([.year, .month, .day], from: data) == componentes else {
            throw LoaderError.message("DSH: dia de bucket diario inexistente.")
        }
        return calendar.startOfDay(for: data)
    }
}
