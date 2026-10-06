import Foundation

extension DSHLoader {
    struct MetadadosDaRequisicao {
        private var requisicao: [String: Any] = [:]
        private var contexto: [String: Any] = [:]

        mutating func consumir(_ objeto: [String: Any]) throws -> Bool {
            switch JSONValue.string(objeto["type"]) {
            case "request/header":
                let dados = JSONValue.object(objeto["data"]) ?? [:]
                let header = JSONValue.object(dados["header"]) ?? [:]
                let config = JSONValue.object(header["config"]) ?? [:]
                requisicao = config.filter { ["provider", "model"].contains($0.key) }
                if let limite = config["maxTokens"] {
                    requisicao["maxTokens"] = try limite is NSNull ? limite : DatabaseUsage.count(limite)
                }
                if let valor = config["reasoningEffort"] {
                    guard valor is NSNull || valor is String else {
                        throw LoaderError.message("DSH: reasoningEffort da requisicao nao e texto.")
                    }
                    requisicao["reasoningEffort"] = valor
                }
                if let defaults = JSONValue.object(header["adapterDefaults"]) {
                    requisicao["adapterDefaults"] = defaults.filter {
                        ["maxTokens", "reasoningEffort"].contains($0.key) && $0.value is Bool
                    }
                }
                requisicao["request_header_time"] = objeto["time"]
                requisicao["request_header_seq"] = objeto["seq"]
                contexto = [:]
            case "request/context":
                let dados = JSONValue.object(objeto["data"]) ?? [:]
                contexto = dados.filter { ["provider", "model"].contains($0.key) }
                if let limite = dados["contextWindow"] {
                    contexto["contextWindow"] = try limite is NSNull ? limite : DatabaseUsage.count(limite)
                }
                contexto["request_context_time"] = objeto["time"]
                contexto["request_context_seq"] = objeto["seq"]
            default:
                return false
            }
            return true
        }

        func detalhes(_ objeto: [String: Any], dados: [String: Any], mensagem: [String: Any], origem: [String: Any])
            -> [String: Any] {
            var detalhes = origem
            // Header e contexto persistem entre passos, ate a proxima alteracao ou sessao.
            for parametros in [requisicao, contexto]
            where JSONValue.string(parametros["model"]) == JSONValue.string(origem["model"])
                && JSONValue.string(parametros["provider"]) == JSONValue.string(origem["provider"])
                && JSONValue.string(parametros["model"]) != nil && JSONValue.string(parametros["provider"]) != nil {
                detalhes.merge(parametros) { _, novo in novo }
            }
            detalhes["time"] = objeto["time"]
            detalhes["turn"] = dados["turn"]
            detalhes["step"] = dados["step"]
            detalhes["message_id"] = mensagem["id"]
            return detalhes
        }
    }
}
