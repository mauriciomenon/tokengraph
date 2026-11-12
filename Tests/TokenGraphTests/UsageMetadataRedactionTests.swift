import Foundation
import Testing
@testable import TokenGraphCore

/// Credenciais dentro de metadados tecnicos saem antes de gravar; o resto do metadado fica.
struct UsageMetadataRedactionTests {
    @Test func credenciaisEmTextoSaem() {
        let segredo = "SEGREDO_SINTETICO_123456789"
        let casos = [
            "https://usuario:\(segredo)@example.invalid/projeto.git",
            "https://\(segredo)@example.invalid/projeto.git",
            "falha de autorizacao: Bearer \(segredo)",
            "authorization: bearer \(segredo)",
            "AUTHORIZATION: BEARER \(segredo)",
            "Authorization: Basic dXN1YXJpbzpzZW5oYTEyMw==",
            "https://api.example.invalid/v1?model=x&access_token=\(segredo)&n=1",
            "chave sk-ant-\(segredo)abc no erro",
        ]
        for caso in casos {
            let limpo = UsageMetadataRedaction.redact(caso)
            #expect(!limpo.contains(segredo), "\(limpo)")
            #expect(limpo.contains(UsageMetadataRedaction.marker))
        }
        // No cabecalho explicito sai qualquer credencial, mesmo curta ou so com letras.
        #expect(UsageMetadataRedaction.redact("Authorization: basic dXNlcjpwYXNz")
            == "Authorization: basic [removido]")
        #expect(UsageMetadataRedaction.redact("\"authorization\": \"bearer abcdefghijklmnop\"")
            == "\"authorization\": \"bearer [removido]\"")
        let github = "ghp_AbCdEfGhIjKlMnOpQrStUvWxYz0123456789"
        #expect(UsageMetadataRedaction.redact("token \(github)") == "token [removido]")
        #expect(UsageMetadataRedaction.redact("https://usuario:x@example.invalid/projeto.git")
            == "https://[removido]@example.invalid/projeto.git")
    }

    @Test func textoComumENomesDeUsoFicam() {
        for texto in ["https://github.com/autor/projeto.git", "deepseek-v4.1-flash", "claude-opus-5-5", "/Users/x/proj",
                      "Basic authentication falhou", "Bearer authentication required", "branch sk-refatora-tela-de-uso",
                      "mailto:pessoa@example.invalid", "bearer implementation/test failed",
                      "basic authentication/authorization failed", "authorization required"] {
            #expect(UsageMetadataRedaction.redact(texto) == texto)
        }
        for nome in ["inputtokens", "cachereadinputtokens", "outputtokens", "totaltokens", "model"] {
            #expect(!UsageMetadataRedaction.isCredentialName(nome))
        }
        for nome in ["xapikey", "anthropicapikey", "clientsecret", "setcookie", "proxyauthorization"] {
            #expect(UsageMetadataRedaction.isCredentialName(nome))
        }
    }
}
