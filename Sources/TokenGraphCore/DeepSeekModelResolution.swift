import Foundation

enum DeepSeekModelResolution {
    /// 2: alias generico decidido so pela data de corte (sem "nao comprovada").
    /// 3: versao com hifen (`deepseek-v4-1-flash`, rota Devin) vale como `v4.1`.
    static let ruleVersion = 3
    static let documentation = "https://api-docs.deepseek.com/updates/"
    /// Dia em que a API passou a servir V4.1 Flash nos aliases. A publicacao
    /// da o dia, nao a hora: o corte e o inicio do dia em UTC. Historico em
    /// docs/MODELOS.md.
    static let flashV41Cutoff = 1_788_998_400.0 // 2026-09-10T00:00:00Z

    static func resolve(_ event: TokenEvent) -> ModelResolution? {
        let raw = leaf(event.model)
        guard raw.hasPrefix("deepseek-"), raw.contains("flash") || raw.contains("pro") else { return nil }
        let effective = event.metadata?.effectiveModel.map(leaf)
        let qualified = event.qualifiedModel.map(leaf)
        let route = event.provider?.lowercased()
            ?? event.qualifiedModel?.split(separator: "/").first.map(String.init)?.lowercased()
        func resolution(_ model: String, _ basis: String, _ evidence: String) -> ModelResolution {
            ModelResolution(canonicalModel: model, basis: basis, evidence: evidence, ruleVersion: ruleVersion)
        }
        // O fallback effectiveModel=model nao constitui prova de modelo servido.
        if let effective, effective != raw, let name = versioned(effective) {
            return resolution(name, "response-version", "effectiveModel: \(effective)")
        }
        if let qualified, isBuild(qualified), let name = versioned(qualified),
           qualified.contains("flash") == raw.contains("flash"),
           versioned(raw) == nil || versioned(raw) == name {
            return resolution(name, "qualified-build", "qualifiedModel: \(event.qualifiedModel ?? qualified)")
        }
        // Aliases moveis: o generico `deepseek-flash` em qualquer rota e os
        // legados `deepseek-v4-flash*` na API oficial. A versao sai da data do
        // evento contra o corte; o `model` original fica gravado no SQLite.
        let movingFlash = raw == "deepseek-flash"
            || (route == "deepseek" && ["deepseek-v4-flash", "deepseek-v4-flash-vision-exp"].contains(raw))
        if movingFlash {
            let isV41 = event.date.timeIntervalSince1970 >= flashV41Cutoff
            return resolution(isV41 ? "deepseek-v4.1-flash" : "deepseek-v4.0-flash", "official-api-alias",
                              "\(documentation) | \(isV41 ? ">=" : "<") 2026-09-10T00:00:00Z | model: \(event.model)")
        }
        if let name = versioned(raw) {
            return resolution(name, "declared-version", "model: \(event.model)")
        }
        return resolution(displayName(raw), "unresolved-alias",
                          "Sem versao ou rota temporal comprovada; model e metadados originais preservados")
    }

    static func leaf(_ name: String) -> String {
        let normalized = Aggregation.normalizedModel(name)
        return String(normalized.split(separator: "/").last ?? Substring(normalized))
    }

    /// Com `date`, o alias generico `deepseek-flash` vira a versao do dia.
    static func displayName(_ name: String, date: Date? = nil) -> String {
        let raw = leaf(name)
        if let name = versioned(raw) { return name }
        if raw == "deepseek-flash", let date {
            return date.timeIntervalSince1970 >= flashV41Cutoff ? "deepseek-v4.1-flash" : "deepseek-v4.0-flash"
        }
        if raw == "deepseek-flash" || raw == "deepseek-pro" {
            return raw + " (versao nao comprovada)"
        }
        return Aggregation.normalizedModel(name)
    }

    static func versioned(_ name: String) -> String? {
        var parts = name.split(separator: "-").map(String.init)
        // Rotas que trocam o ponto por hifen (Devin: `deepseek-v4-1-flash`) sao a mesma
        // versao `v4.1`: sem juntar, o mesmo modelo aparecia duas vezes nos graficos.
        if parts.count >= 4, parts[1].hasPrefix("v"), !parts[2].isEmpty, parts[2].allSatisfy(\.isNumber),
           ["flash", "pro"].contains(parts[3]) {
            parts[1] += "." + parts[2]
            parts.remove(at: 2)
        }
        guard parts.count >= 3, parts[0] == "deepseek", parts[1].hasPrefix("v"),
              ["flash", "pro"].contains(parts[2]) else { return nil }
        let version = String(parts[1].dropFirst())
        guard !version.isEmpty,
              version.split(separator: ".", omittingEmptySubsequences: false)
                .allSatisfy({ !$0.isEmpty && $0.allSatisfy(\.isNumber) }) else { return nil }
        let number = version.contains(".") ? version : version + ".0"
        var variant = Array(parts.dropFirst(2))
        if isBuild(name) { variant.removeLast() }
        return "deepseek-v\(number)-" + variant.joined(separator: "-")
    }

    static func isBuild(_ name: String) -> Bool {
        name.hasSuffix("-0731") || name.hasSuffix("-0813")
    }
}

extension Aggregation {
    static func normalizedModel(_ event: TokenEvent) -> String {
        DeepSeekModelResolution.resolve(event)?.canonicalModel ?? normalizedModel(event.model)
    }

    static func displayModelName(_ name: String) -> String {
        DeepSeekModelResolution.displayName(name)
    }

    static func resolvedModelSelection(_ names: Set<String>, events: [TokenEvent]) -> Set<String> {
        guard !names.isEmpty else { return [] }
        var resolved = Set(names.map(displayModelName))
        let raw = Set(names.map(normalizedModel).filter { $0.contains("deepseek") })
        guard !raw.isEmpty else { return resolved }
        // Alias com eventos vale pelas versoes que de fato resolveu; sem eventos,
        // fica o nome de exibicao para a preferencia nao sumir.
        var matched: Set<String> = []
        var produced: Set<String> = []
        var porNome: [String: String] = [:]
        for event in events {
            let nome: String
            if let pronto = porNome[event.model] {
                nome = pronto
            } else {
                nome = normalizedModel(event.model)
                porNome[event.model] = nome
            }
            guard raw.contains(nome) else { continue }
            matched.insert(event.model)
            produced.insert(normalizedModel(event))
        }
        resolved.subtract(Set(matched.map(displayModelName)).subtracting(produced))
        return resolved.union(produced)
    }
}
