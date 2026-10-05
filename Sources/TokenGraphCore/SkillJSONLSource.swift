import Foundation

extension SkillUsageLoader {
    struct JSONLSource {
        var id: String
        var tool: String
        var roots: [URL]
    }

    /// Fontes JSONL desligadas: na medicao de 2026-09-28 o Cursor casou 0
    /// chamadas (os transcripts apontam para ~/.cursor/skills-cursor, fora do
    /// padrao /skills/<nome>/SKILL.md) e o omp casou 453 contra ~104 validadas
    /// por dedupe, ou seja contava leitura repetida no historico. Regra so volta
    /// registrada depois de validada contra amostra conhecida.
    /// DESLIGADO de proposito: nenhum fonte JSONL passa pela validacao hoje.
    /// E o slot reservado para Cursor/omp, que exigem regra de leitura validada
    /// (o omp casou 453 contra ~104 reais por dedupe). Enquanto devolve vazio,
    /// `readJSONL` e o loop dele NAO executam — nao e caminho de producao.
    static func jsonlSources() -> [JSONLSource] { [] }

    static func readJSONL(_ source: JSONLSource) throws -> [SkillEvent] {
        var events: [SkillEvent] = []
        var vistos = Set<String>()
        for root in source.roots {
            let files = try FileWalker.filesChecked(in: root, extensions: ["jsonl"])
            for file in files {
                try FileWalker.forEachJSONL(in: file) { line in
                    guard line.contains("SKILL.md"), line.contains("skills/") else { return }
                    guard let name = skillPath(line), !name.isEmpty,
                        validSkillName(name)
                    else { return }
                    guard let stamp = jsonlStamp(line) else { return }
                    let chave = "\(source.id)|\(name)|\(stamp)"
                    guard vistos.insert(chave).inserted else { return }
                    let date = jsonlDate(line) ?? Date()
                    let model = jsonlModel(line)
                    events.append(
                        SkillEvent(skill: name, model: model, date: date, tool: source.tool))
                }
            }
        }
        return events
    }

    /// Carimbo da chamada: id do tool call quando existe, senao o horario.
    static func jsonlStamp(_ line: String) -> String? {
        guard
            let object = JSONValue.object(
                (try? JSONSerialization.jsonObject(with: Data(line.utf8))) ?? nil)
        else { return nil }
        for chave in ["toolCallId", "id", "callID"] {
            if let valor = JSONValue.string(object[chave]), !valor.isEmpty { return valor }
        }
        if let data = object["timestamp"] { return String(describing: data) }
        if let data = object["time"] { return String(describing: data) }
        return nil
    }

    static func jsonlDate(_ line: String) -> Date? {
        guard
            let object = JSONValue.object(
                (try? JSONSerialization.jsonObject(with: Data(line.utf8))) ?? nil)
        else { return nil }
        for chave in ["timestamp", "time", "created_at", "date"] {
            if let date = JSONValue.date(object[chave]) { return date }
        }
        return nil
    }

    static func jsonlModel(_ line: String) -> String {
        guard
            let object = JSONValue.object(
                (try? JSONSerialization.jsonObject(with: Data(line.utf8))) ?? nil)
        else { return "" }
        if let model = JSONValue.string(object["model"]) { return Aggregation.normalizedModel(model) }
        if let model = JSONValue.object(object["model"]),
            let nome = JSONValue.string(model["modelID"]) {
            return Aggregation.normalizedModel(nome)
        }
        return ""
    }

}
