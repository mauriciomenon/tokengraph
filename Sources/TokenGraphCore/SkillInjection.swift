import Foundation

/// Skill injetada inteira no contexto, sem chamada da ferramenta de skill: hook
/// de inicio de sessao (Claude, CC Mirror, Qoder) e prompt de sistema (pi). A
/// skill fica ativa a sessao toda, entao cada abertura conta como um uso.
extension SkillUsageLoader {
    // ponytail: tabela fixa; plugin novo que injete a skill sem nomea-la precisa de uma linha aqui.
    /// Marcas de skill que o hook injeta sem citar o nome: o ponytail abre o
    /// texto da skill com o modo ativo.
    static let injectionMarkers = ["PONYTAIL MODE ACTIVE": "ponytail"]

    /// Skills cujo texto inteiro foi posto no contexto: "full content of your
    /// 'superpowers:using-superpowers' skill" (superpowers e repo-hygiene) ou uma
    /// marca de `injectionMarkers`. Lista de skills disponiveis nao casa.
    static func injectedSkills(in texto: String) -> [String] {
        var nomes = texto.matches(of: /full content of (?:your |the )?'([^']+)' skill/).map { String($0.1) }
        nomes += injectionMarkers.filter { texto.contains($0.key) }.map(\.value).sorted()
        var vistos = Set<String>()
        return nomes.filter { validSkillName($0) && vistos.insert($0).inserted }
    }

    /// Hook de inicio de sessao que injeta a skill inteira (superpowers,
    /// repo-hygiene, ponytail). Conta uma vez por abertura (startup, resume,
    /// clear, fork); a reinjecao apos compactar nao conta, como `invoked_skills`.
    /// Claude grava `hook_success` (stdout); o Qoder, `hook_output` (output).
    static func hookInjection(_ record: [String: Any]) -> (id: String?, skills: [String])? {
        guard JSONValue.string(record["type"]) == "attachment",
            let anexo = JSONValue.object(record["attachment"]),
            ["hook_success", "hook_output"].contains(JSONValue.string(anexo["type"]) ?? ""),
            let evento = ["hookName", "hookEvent", "hookEventName"].lazy
                .compactMap({ JSONValue.string(anexo[$0]) }).first,
            evento.hasPrefix("SessionStart"), evento != "SessionStart:compact"
        else { return nil }
        let texto = ["stdout", "output", "content"].lazy
            .compactMap { JSONValue.string(anexo[$0]) }.first { !$0.isEmpty } ?? ""
        let skills = injectedSkills(in: texto)
        return skills.isEmpty ? nil : (JSONValue.string(anexo["toolUseID"]), skills)
    }

    /// Skills do prompt de sistema do pi: o texto fica em `content` e em
    /// `sections` (o ponytail fica so em `sections`).
    static func systemInjections(_ message: [String: Any]) -> [String] {
        let secoes = (JSONValue.object(message["sections"]) ?? [:]).values.compactMap { $0 as? String }
        let texto = ([JSONValue.string(message["content"]) ?? ""] + secoes).joined(separator: "\n")
        return injectedSkills(in: texto)
    }

    private struct FimDaBusca: Error {}

    /// O registro do hook nao tem modelo: vale o da primeira resposta depois
    /// dele. Segunda passada so pelas respostas, encerrada assim que todas as
    /// injecoes tem modelo (o hook fica no inicio da sessao). Injecao sem
    /// resposta depois (sessao fechada sem pedido, ou so mensagem sintetica de
    /// erro) sai: nenhum modelo trabalhou com a skill.
    static func fillModels(of events: inout [SkillEvent], at indices: [Int], file: URL) throws {
        var fila = indices.sorted { events[$0].date < events[$1].date }[...]
        guard !fila.isEmpty else { return }
        do {
            try FileWalker.forEachJSONL(in: file, requiring: [Data("\"type\":\"assistant\"".utf8)]) { line in
                guard let record = object(line), JSONValue.string(record["type"]) == "assistant",
                    let message = JSONValue.object(record["message"]),
                    let nome = JSONValue.string(message["model"]), !nome.hasPrefix("<"),
                    let date = JSONValue.date(record["timestamp"])
                else { return }
                while let indice = fila.first, events[indice].date <= date {
                    events[indice].model = Aggregation.normalizedModel(nome)
                    fila.removeFirst()
                }
                if fila.isEmpty { throw FimDaBusca() }
            }
        } catch is FimDaBusca {}
        let semResposta = Set(fila)
        guard !semResposta.isEmpty else { return }
        events = events.indices.filter { !semResposta.contains($0) }.map { events[$0] }
    }
}
