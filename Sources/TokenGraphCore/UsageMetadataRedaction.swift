import Foundation

/// Credenciais que os historicos podem trazer dentro de metadados tecnicos: usuario e senha em URL
/// (`https://usuario:senha@host/repo.git`), parametros de token na query, `Bearer ...`, chaves com
/// formato conhecido e campos com nome de credencial (`X-API-Key`). O metadado continua gravado; so o
/// segredo sai, trocado por `[removido]`. Os contadores de uso (`input_tokens`...) nunca casam.
enum UsageMetadataRedaction {
    static let marker = "[removido]"

    /// Trechos do nome normalizado (minusculas, so letras e numeros) que marcam credencial.
    private static let sensitiveFragments = [
        "apikey", "secret", "password", "passwd", "authorization", "credential", "cookie", "bearer",
        "accesstoken", "refreshtoken", "sessiontoken", "idtoken", "authtoken", "privatekey", "clientsecret"
    ]

    static func isCredentialName(_ normalized: String) -> Bool {
        sensitiveFragments.contains { normalized.contains($0) }
    }

    private static let patterns: [(NSRegularExpression, String)] = [
        // usuario[:senha]@ logo depois do esquema
        (#"(?i)\b([a-z][a-z0-9+.\-]*://)[^\s/@"'<>]+@"#, "$1\(marker)@"),
        // parametro de query com nome de credencial
        (#"(?i)([?&](?:access_?token|refresh_?token|id_?token|token|api_?key|key|secret|password|passwd|sig|signature|auth)=)[^&#\s"']+"#,
         "$1\(marker)"),
        // Cabecalho Authorization explicito, em qualquer caixa: a credencial sai inteira, curta ou longa.
        (#"(?i)\b(authorization["']?\s*[:=]\s*["']?(?:bearer|basic))\s+[^\s"',;]+"#, "$1 \(marker)"),
        // Fora do cabecalho, so a grafia usual e com cara de credencial ("bearer implementation/test" fica).
        (#"\b(Bearer)\s+(?=[A-Za-z0-9._~+/\-]*[0-9+/])[A-Za-z0-9._~+/\-]{12,}=*"#, "$1 \(marker)"),
        (#"\b(Basic)\s+(?=[A-Za-z0-9+/]*[0-9+/=])[A-Za-z0-9+/]{12,}={0,2}(?![A-Za-z0-9+/])"#, "$1 \(marker)"),
        // formatos conhecidos: OpenAI/Anthropic, GitHub, Slack, AWS, JWT
        (#"\b(?:sk-(?:ant-|proj-)?[A-Za-z0-9_\-]{32,}|gh[pousr]_[A-Za-z0-9]{20,}|xox[abprs]-[A-Za-z0-9\-]{10,}|AKIA[0-9A-Z]{16}|eyJ[A-Za-z0-9_\-]{8,}\.[A-Za-z0-9_\-]{8,}\.[A-Za-z0-9_\-]{8,})"#,
         marker)
    ].map { pattern, template in
        // Padroes fixos acima: compilam sempre.
        (try! NSRegularExpression(pattern: pattern), template)  // swiftlint:disable:this force_try
    }

    /// Texto sem as credenciais. Sem nenhum dos sinais baratos, volta igual (o caminho comum).
    static func redact(_ text: String) -> String {
        guard text.contains("@") || text.contains("=") || text.contains("Bearer") || text.contains("Basic")
            || text.range(of: "authorization", options: .caseInsensitive) != nil
            || text.contains("sk-") || text.contains("_") || text.contains("xox") || text.contains("AKIA")
            || text.contains("eyJ")
        else { return text }
        var result = text
        for (regex, template) in patterns {
            let range = NSRange(result.startIndex..., in: result)
            result = regex.stringByReplacingMatches(in: result, range: range, withTemplate: template)
        }
        return result
    }
}
