import Foundation

enum DeepSeekModelResolution {
    static let ruleVersion = 1
    static let documentation = "https://api-docs.deepseek.com/updates/"
    // A publicacao informa o dia da troca, sem comprovar a hora do roteamento.
    static let transitionStart = 1_788_998_400.0 // 2026-09-10 UTC
    static let transitionEnd = 1_789_084_800.0 // 2026-09-11 UTC
    static let verifiedUntil = 1_791_331_200.0 // 2026-10-07 UTC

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
        let native = route == "deepseek"
        let legacyFlash = ["deepseek-v4-flash", "deepseek-v4-flash-vision-exp"]
        let time = event.date.timeIntervalSince1970
        if native, legacyFlash.contains(raw), time >= transitionStart, !event.hasIndividualTimestamp {
            return resolution("deepseek-flash (versao nao comprovada)", "alias-time-unknown",
                              "\(documentation) | Alias movel sem horario individual comprovado")
        }
        if native, raw == "deepseek-flash" || legacyFlash.contains(raw),
           !isBuild(raw), event.hasIndividualTimestamp {
            if time >= transitionEnd, time < verifiedUntil {
                return resolution("deepseek-v4.1-flash", "official-api-alias",
                                  "\(documentation) | deepseek | 2026-09-11 <= UTC < 2026-10-07")
            }
            if legacyFlash.contains(raw), time >= transitionStart, time < transitionEnd {
                return resolution("deepseek-flash (transicao 4.0/4.1)", "transition-unknown",
                                  "\(documentation) | 2026-09-10: hora da troca nao comprovada")
            }
            if raw == "deepseek-flash", time >= transitionStart, time < verifiedUntil {
                return resolution("deepseek-v4.1-flash", "official-api-alias",
                                  "\(documentation) | deepseek-flash introduzido como V4.1 em 2026-09-10")
            }
            if legacyFlash.contains(raw), time >= verifiedUntil {
                return resolution("deepseek-flash (versao nao comprovada)", "alias-outside-evidence",
                                  "Regra verificada ate 2026-10-06; alias original preservado")
            }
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

    static func displayName(_ name: String) -> String {
        let raw = leaf(name)
        if let name = versioned(raw) { return name }
        if raw == "deepseek-flash" || raw == "deepseek-pro" {
            return raw + " (versao nao comprovada)"
        }
        return Aggregation.normalizedModel(name)
    }

    static func versioned(_ name: String) -> String? {
        let parts = name.split(separator: "-").map(String.init)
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
        for event in events where raw.contains(normalizedModel(event.model)) {
            if ["deepseek-flash", "deepseek-pro"].contains(DeepSeekModelResolution.leaf(event.model)) {
                resolved.remove(displayModelName(event.model))
            }
            resolved.insert(normalizedModel(event))
        }
        return resolved
    }
}
