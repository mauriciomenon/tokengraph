import Foundation
import Testing
@testable import TokenGraphCore

struct ShellProfileTests {
    /// So nomes da lista permitida e diretorios do PATH; segredos e valores com comando nunca entram.
    @Test func leSoPastasPermitidasENuncaSegredos() {
        let rc = """
            export OPENAI_API_KEY="sk-falso-123456"
            export ANTHROPIC_AUTH_TOKEN=tok-falso-999
            export CODEX_HOME="$HOME/.codex-trabalho"
            CLAUDE_CONFIG_DIR=$(pensa-um-caminho)
            export CODEX_TOKEN=/caminho/que/parece/pasta
            export PATH="$HOME/bin:/opt/ferramentas/bin:$PATH"
            export PATH=$PATH:~/.local/outras  # comentario
            export EDITOR=vim
            alias ll='ls -la'
            """
        let result = ShellProfile.parse(rc, home: "/Users/alguem")
        #expect(result.variables == ["CODEX_HOME": "/Users/alguem/.codex-trabalho"])
        #expect(result.pathDirectories == ["/Users/alguem/bin", "/opt/ferramentas/bin", "/Users/alguem/.local/outras"])
        let tudo = "\(result)"
        for segredo in ["sk-falso", "tok-falso", "pensa-um-caminho", "/caminho/que/parece", "vim"] {
            #expect(!tudo.contains(segredo))
        }
    }

    /// XDG do shell vale para leitores, carimbos, deteccao e skills (mesma raiz); sem ele, ou com pasta
    /// pessoal falsa (testes), fica o caminho padrao.
    @Test func xdgDoShellMudaAsRaizesDeDadosEConfiguracao() {
        let rc = """
            export XDG_DATA_HOME="$HOME/dados"
            export XDG_CONFIG_HOME=/opt/config
            """
        let real = FileManager.default.homeDirectoryForCurrentUser
        let env = ShellProfile.parse(rc, home: real.path).variables
        #expect(env == ["XDG_DATA_HOME": real.path + "/dados", "XDG_CONFIG_HOME": "/opt/config"])
        #expect(ToolID.dataHome(home: real, environment: env).path == real.path + "/dados")
        #expect(ToolID.configHome(home: real, environment: env).path == "/opt/config")
        #expect(ToolID.dataHome(home: real, environment: [:]).path == real.path + "/.local/share")
        #expect(ToolID.dataHome(home: real, environment: ["XDG_DATA_HOME": "relativo/x"]).path
            == real.path + "/.local/share")
        let falsa = URL(fileURLWithPath: "/tmp/casa-falsa")
        #expect(ToolID.dataHome(home: falsa, environment: env).path == "/tmp/casa-falsa/.local/share")
        #expect(ToolID.configHome(home: falsa, environment: env).path == "/tmp/casa-falsa/.config")
    }

    /// Caminho com espaco so entre aspas; aspas sem fechar e variavel desconhecida sao recusadas.
    @Test func valoresAmbiguosSaoRecusados() {
        let rc = """
            export CLAUDE_CONFIG_DIR="/Users/alguem/Library/Application Support/claude"
            export CODEX_HOME="/sem/fechar
            export PATH=$OUTRA/bin:/ok/bin
            """
        let result = ShellProfile.parse(rc, home: "/Users/alguem")
        #expect(result.variables == ["CLAUDE_CONFIG_DIR": "/Users/alguem/Library/Application Support/claude"])
        #expect(result.pathDirectories == ["/ok/bin"])
    }

    /// Sonda opt-in (TG_SHELL_PROBE=1): o que os arquivos do shell reais entregam (so a lista permitida).
    @Test(.enabled(if: ProcessInfo.processInfo.environment["TG_SHELL_PROBE"] == "1"))
    func sondaShellReal() {
        let result = ShellProfile.current
        for (name, value) in result.variables.sorted(by: { $0.key < $1.key }) { print("SHELL|var|\(name)|\(value)") }
        for directory in result.pathDirectories { print("SHELL|path|\(directory)") }
    }

    /// Arquivos lidos da home: o ultimo prevalece, como no shell; arquivo ausente nao falha.
    @Test func arquivosDaHomeEmOrdem() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("tg-shell-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: home) }
        try "export CODEX_HOME=/primeiro".write(
            to: home.appendingPathComponent(".zprofile"), atomically: true, encoding: .utf8)
        try "export CODEX_HOME=/depois\nexport SECRET_KEY=nao".write(
            to: home.appendingPathComponent(".zshrc"), atomically: true, encoding: .utf8)
        let result = ShellProfile.load(home: home)
        #expect(result.variables == ["CODEX_HOME": "/depois"])
    }
}
