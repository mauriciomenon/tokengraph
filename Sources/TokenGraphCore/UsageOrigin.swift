import Foundation

/// Por onde o consumo passou: uso direto, automacao (execucao sem a pessoa na
/// tela), proxy local (o pedido atravessou outro programa) ou as duas coisas.
/// Gravado em `UsageMetadata.usageOrigin` como `"<proxy>|<automacao>"`; uso
/// direto nao grava nada. A ferramenta do evento nunca muda: a automacao do
/// Cursor continua sendo Cursor.
public struct UsageOrigin: Hashable, Sendable {
    public enum Kind: String, CaseIterable, Codable, Sendable, Identifiable {
        case direct, automation, proxy, proxyAutomation

        public var id: String { rawValue }

        public var title: String {
            switch self {
            case .direct: "Uso direto"
            case .automation: "Automação"
            case .proxy: "Proxy"
            case .proxyAutomation: "Proxy + automação"
            }
        }

        public var help: String {
            switch self {
            case .direct: "Consumo feito na própria ferramenta, sem automação nem proxy."
            case .automation:
                "Execuções sem você na tela: Cursor Automation e Cloud Agent, Claude SDK e background, Codex exec, "
                    + "Grok headless, Hermes oneshot, Copilot autopilot e Copilot via Hermes."
            case .proxy: "Pedidos que passaram por um proxy local (OpenCodex, claude-tap, VibeProxy, CCR, ProxyPal)."
            case .proxyAutomation: "Automação que também passou por um proxy local."
            }
        }

    }

    /// Proxy local por onde o pedido passou (OpenCodex, claude-tap, VibeProxy...).
    public var proxy: String?
    /// Tipo de automacao (Cursor Automation, Claude SDK, Codex exec, Grok headless...).
    public var automation: String?

    public init(proxy: String? = nil, automation: String? = nil) {
        self.proxy = proxy?.isEmpty == true ? nil : proxy
        self.automation = automation?.isEmpty == true ? nil : automation
    }

    public static let direct = UsageOrigin()

    public var kind: Kind {
        switch (proxy != nil, automation != nil) {
        case (false, false): .direct
        case (false, true): .automation
        case (true, false): .proxy
        case (true, true): .proxyAutomation
        }
    }

    /// Rotulo do preset detalhado, curto: "Automação Cursor", "Proxy OpenCodex". A automacao
    /// aparece pela ferramenta (primeira palavra do valor gravado: "Cursor Automation" e
    /// "Cursor Cloud Agent" somam em "Automação Cursor"); o detalhe completo fica no banco.
    public var detailTitle: String {
        let tool = automation?.split(separator: " ").first.map(String.init) ?? ""
        switch kind {
        case .direct: return Kind.direct.title
        case .automation: return "Automação \(tool)"
        case .proxy: return "Proxy \(proxy ?? "")"
        case .proxyAutomation: return "Proxy \(proxy ?? "") + Automação \(tool)"
        }
    }

    /// Classe de um rotulo de serie (simples ou detalhado), para ordenar a legenda.
    public static func kind(ofSeries name: String) -> Kind {
        if name == Kind.direct.title { return .direct }
        if name.hasPrefix("Proxy"), name.lowercased().contains("automação") { return .proxyAutomation }
        if name.hasPrefix("Proxy") { return .proxy }
        return .automation
    }

    /// Forma gravada; `nil` para uso direto.
    public var stored: String? {
        kind == .direct ? nil : "\(proxy ?? "")|\(automation ?? "")"
    }

    public init(stored: String?) {
        guard let stored, let bar = stored.firstIndex(of: "|") else { self.init(); return }
        self.init(proxy: String(stored[..<bar]), automation: String(stored[stored.index(after: bar)...]))
    }
}

extension UsageOrigin {
    /// Regra atual. Mudou a regra: a anotacao do historico refaz todas as linhas.
    /// 2: Hermes oneshot, Copilot autopilot e Copilot acionado pelo Hermes, Claude em segundo plano.
    static let ruleVersion = 2

    /// Programas de proxy local conhecidos, pelo trecho que aparece na rota
    /// gravada pela ferramenta cliente.
    static let localProxies: [(match: String, name: String)] = [
        ("opencodex", "OpenCodex"),
        ("claude-tap", "claude-tap"),
        ("vibeproxy", "VibeProxy"),
        ("cli-proxy", "VibeProxy"),
        ("cliproxy", "VibeProxy"),
        ("claude-code-router", "Claude Code Router"),
        ("ccr", "Claude Code Router"),
        ("proxypal", "ProxyPal")
    ]

    static func proxyName(route: String?) -> String? {
        guard let route = route?.lowercased(), !route.isEmpty else { return nil }
        return localProxies.first { candidate in
            candidate.match == "ccr" ? route == "ccr" || route.hasPrefix("ccr-") : route.contains(candidate.match)
        }?.name
    }

    /// Origem pela evidencia gravada com o consumo. Usa a metadata completa
    /// (o JSON bruto): so roda na leitura das fontes e na anotacao do banco.
    public static func classify(_ event: TokenEvent) -> UsageOrigin {
        let raw = event.metadata?.rawUsageJSON ?? ""
        var proxy = proxyName(route: event.provider)
        if proxy == nil, event.tool == .opencodex { proxy = "OpenCodex" }
        if proxy == nil, event.tool == .codex,
           let provider = rawString(raw, key: "model_provider"), provider.lowercased() != "openai" {
            proxy = proxyName(route: provider) ?? provider
        }
        return UsageOrigin(proxy: proxy, automation: automation(event.tool, raw: raw))
    }

    private static func automation(_ tool: ToolID, raw: String) -> String? {
        switch tool {
        case .cursor:
            guard raw.contains("Automation ID") || raw.contains("Cloud Agent ID"),
                  let object = JSONValue.parse(Data(raw.utf8)).flatMap(JSONValue.object) else { return nil }
            if JSONValue.string(object["Automation ID"])?.isEmpty == false { return "Cursor Automation" }
            if JSONValue.string(object["Cloud Agent ID"])?.isEmpty == false { return "Cursor Cloud Agent" }
            return nil
        case .claude:
            if rawString(raw, key: "entrypoint")?.hasPrefix("sdk-") == true { return "Claude SDK" }
            return rawString(raw, key: "sessionKind") == "bg" ? "Claude background" : nil
        case .codex:
            return rawString(raw, key: "originator") == "codex_exec" ? "Codex exec" : nil
        case .grok:
            return rawString(raw, key: "session_kind") == "headless" ? "Grok headless" : nil
        case .hermes, .copilot:
            return sessionAutomation(tool, raw: raw)
        default:
            return nil
        }
    }

    /// Automacao marcada pela sessao: Hermes `oneshot`; Copilot aberto pelo
    /// autopilot ou pelo Hermes (`client_name` do workspace.yaml).
    private static func sessionAutomation(_ tool: ToolID, raw: String) -> String? {
        if tool == .hermes {
            return rawString(raw, key: "session_source") == "oneshot" ? "Hermes oneshot" : nil
        }
        let clientes = ["github/autopilot": "Copilot autopilot", "hermes-agent": "Copilot via Hermes"]
        return rawString(raw, key: "client_name").flatMap { clientes[$0] }
    }

    /// Grava a origem nos eventos recem-lidos, com o JSON bruto ainda em memoria;
    /// o banco anota o resto do historico (`UsageArchive.annotateUsageOrigins`).
    static func annotate(_ events: inout [TokenEvent]) {
        for index in events.indices {
            guard let stored = classify(events[index]).stored, var metadata = events[index].metadata else { continue }
            metadata.usageOrigin = stored
            events[index].metadata = metadata
        }
    }

    /// Valor de texto de uma chave no JSON bruto (sem montar o objeto): o
    /// bruto do Codex tem centenas de milhares de linhas e so este campo importa.
    static func rawString(_ raw: String, key: String) -> String? {
        guard let start = raw.range(of: "\"\(key)\":\"") else { return nil }
        guard let end = raw[start.upperBound...].firstIndex(of: "\"") else { return nil }
        return String(raw[start.upperBound..<end])
    }
}

extension TokenEvent {
    /// Origem do evento: a gravada nos metadados (ou na forma de tela).
    public var usageOrigin: UsageOrigin { UsageOrigin(stored: storedUsageOrigin) }
}
