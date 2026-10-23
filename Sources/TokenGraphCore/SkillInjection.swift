import Foundation

/// Skill injetada inteira no contexto, sem chamada da ferramenta de skill: hook
/// de inicio de sessao (Claude, CC Mirror, Qoder) e prompt de sistema (pi). A
/// skill fica ativa a sessao toda, entao cada abertura conta como um uso.
extension SkillUsageLoader {
    /// Skills cujo texto inteiro foi posto no contexto: o hook que escreve "full content of your
    /// 'superpowers:using-superpowers' skill" ou o corpo de uma skill instalada reconhecido pelo
    /// levantamento da maquina (`SkillInjectionIndex`). Lista de skills disponiveis nao casa.
    /// Texto que e JSON (stdout do hook com `hookSpecificOutput`) e aberto antes.
    static func injectedSkills(in texto: String, index: SkillInjectionIndex) -> [String] {
        let textos = stringValues(inJSONText: texto)
        let pelaFrase = textos.flatMap {
            $0.matches(of: /full content of (?:your |the )?'([^']+)' skill/).map { String($0.1) }
        }
        // A mesma injecao nomeada pela frase (`plug:x`) e achada pelo corpo (`x`, so a copia solta
        // instalada) conta uma vez, com o prefixo. `x` e `p:x` achados ambos pelo corpo sao skills
        // diferentes (o indice ja une copias de corpo igual).
        let peloCorpo = index.skills(in: textos.joined(separator: "\n")).filter { nome in
            !pelaFrase.contains { $0.hasSuffix(":" + nome) }
        }
        var vistos = Set<String>()
        return (pelaFrase + peloCorpo).filter { validSkillName($0) && vistos.insert($0).inserted }
    }

    /// Texto que e JSON vira suas strings (recursivamente); outro texto fica como esta.
    static func stringValues(inJSONText texto: String) -> [String] {
        let limpo = texto.trimmingCharacters(in: .whitespacesAndNewlines)
        guard limpo.hasPrefix("{") || limpo.hasPrefix("["),
            let valor = try? JSONSerialization.jsonObject(with: Data(limpo.utf8))
        else { return [texto] }
        var saida: [String] = []
        func coletar(_ valor: Any) {
            if let texto = valor as? String {
                saida += stringValues(inJSONText: texto)
            } else if let objeto = valor as? [String: Any] {
                objeto.keys.sorted().forEach { coletar(objeto[$0] as Any) }
            } else if let lista = valor as? [Any] {
                lista.forEach(coletar)
            }
        }
        coletar(valor)
        return saida
    }

    /// Hook de inicio de sessao que injeta a skill inteira (superpowers,
    /// repo-hygiene, ponytail). Conta uma vez por abertura (startup, resume,
    /// clear, fork); a reinjecao apos compactar nao conta, como `invoked_skills`.
    /// Claude grava `hook_success` (stdout); o Qoder, `hook_output` (output).
    static func hookInjection(_ record: [String: Any], index: SkillInjectionIndex) -> (id: String?, skills: [String])? {
        guard JSONValue.string(record["type"]) == "attachment",
            let anexo = JSONValue.object(record["attachment"]),
            ["hook_success", "hook_output"].contains(JSONValue.string(anexo["type"]) ?? ""),
            let evento = ["hookName", "hookEvent", "hookEventName"].lazy
                .compactMap({ JSONValue.string(anexo[$0]) }).first,
            evento.hasPrefix("SessionStart"), evento != "SessionStart:compact"
        else { return nil }
        let texto = ["stdout", "output", "content"].lazy
            .compactMap { JSONValue.string(anexo[$0]) }.first { !$0.isEmpty } ?? ""
        let skills = injectedSkills(in: texto, index: index)
        return skills.isEmpty ? nil : (JSONValue.string(anexo["toolUseID"]), skills)
    }

    /// Skills do prompt de sistema do pi/omp: o texto fica em `content` e em `sections`. Pacote
    /// declarado no settings.json do pi que injeta a propria secao (texto resumido, que nao existe
    /// em SKILL.md nenhum) e reconhecido pela chave da secao: nome do pacote, com o nome citado no
    /// texto e texto de verdade (> 200 caracteres). Secoes do proprio pi nao sao pacotes.
    static func systemInjections(_ message: [String: Any], index: SkillInjectionIndex) -> [String] {
        let secoes = JSONValue.object(message["sections"]) ?? [:]
        let textos = secoes.keys.sorted().compactMap { secoes[$0] as? String }
        let texto = ([JSONValue.string(message["content"]) ?? ""] + textos).joined(separator: "\n")
        var nomes = injectedSkills(in: texto, index: index)
        for chave in secoes.keys.sorted() {
            let base = chave.lowercased()
            guard let valor = secoes[chave] as? String, valor.count > 200,
                index.pacotes.contains(base), validSkillName(base),
                valor.range(of: chave, options: .caseInsensitive) != nil,
                // Mesma injecao ja achada pelo corpo (`chave`, `p:chave` ou uma skill do pacote `chave:`).
                !nomes.contains(where: {
                    let nome = $0.lowercased()
                    return nome == base || nome.hasSuffix(":" + base) || nome.hasPrefix(base + ":")
                })
            else { continue }
            nomes.append(base)
        }
        return nomes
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
