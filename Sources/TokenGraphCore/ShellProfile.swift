import Foundation

/// Pastas de ferramentas declaradas nos arquivos de inicializacao do shell (~/.zshrc e afins). Aberto pelo
/// Finder, o app nao herda esse ambiente; aqui ele le o texto desses arquivos, sem executar nada, e aproveita
/// so uma LISTA PERMITIDA: as pastas das ferramentas (`CODEX_HOME`, `CLAUDE_CONFIG_DIR`, `XDG_DATA_HOME`,
/// `XDG_CONFIG_HOME`) e os diretorios acrescentados ao `PATH` (para achar programas instalados).
///
/// Privacidade: o valor de qualquer outra variavel nunca e lido para nada, guardado, registrado no log nem
/// mostrado; nomes com KEY, TOKEN, SECRET, PASS, AUTH ou CRED sao descartados mesmo que entrem na lista.
/// So caminho absoluto (ou iniciado por ~ ou $HOME) e aceito: valor com outra variavel, comando ou aspas
/// internas e ignorado. O resultado fica so em memoria.
enum ShellProfile {
    struct Result: Equatable, Sendable {
        var variables: [String: String] = [:]
        var pathDirectories: [String] = []
    }

    static let allowedNames: Set<String> = ["CODEX_HOME", "CLAUDE_CONFIG_DIR", "XDG_DATA_HOME", "XDG_CONFIG_HOME"]
    static let secretMarkers = ["KEY", "TOKEN", "SECRET", "PASS", "AUTH", "CRED"]
    static let files = [".zshenv", ".zprofile", ".zshrc", ".bash_profile", ".bashrc", ".profile"]
    /// Arquivo maior que isso nao e um rc comum: fica de fora.
    static let maxBytes = 512 * 1024

    /// Lido uma vez por processo.
    static let current: Result = load(home: FileManager.default.homeDirectoryForCurrentUser)

    static func load(home: URL) -> Result {
        var result = Result()
        for name in files {
            let url = home.appendingPathComponent(name)
            // So arquivo comum (FIFO ou dispositivo travariam a leitura), lido ate `maxBytes`.
            guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                  values.isRegularFile == true, (values.fileSize ?? 0) <= maxBytes,
                  let handle = try? FileHandle(forReadingFrom: url) else { continue }
            let data = (try? handle.read(upToCount: maxBytes)) ?? nil
            try? handle.close()
            guard let data, let text = String(data: data, encoding: .utf8) else { continue }
            let parsed = parse(text, home: home.path)
            // Arquivo lido depois prevalece, como no shell.
            result.variables.merge(parsed.variables) { _, later in later }
            result.pathDirectories += parsed.pathDirectories.filter { !result.pathDirectories.contains($0) }
        }
        // So pastas que existem; a raiz nao e diretorio de programas.
        result.pathDirectories = result.pathDirectories.filter { directory in
            var isDirectory: ObjCBool = false
            return directory != "/" && FileManager.default.fileExists(atPath: directory, isDirectory: &isDirectory)
                && isDirectory.boolValue
        }
        return result
    }

    static func parse(_ text: String, home: String) -> Result {
        var result = Result()
        for raw in text.split(whereSeparator: \.isNewline) {
            var line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("export ") {
                line = String(line.dropFirst("export ".count)).trimmingCharacters(in: .whitespaces)
            }
            guard let equals = line.firstIndex(of: "=") else { continue }
            let name = String(line[..<equals])
            // Nome fora da lista: o valor nem e examinado.
            guard name == "PATH" || allowedNames.contains(name),
                  !secretMarkers.contains(where: { name.uppercased().contains($0) }) else { continue }
            guard let value = plainValue(String(line[line.index(after: equals)...])) else { continue }
            if name == "PATH" {
                for part in value.split(separator: ":").map(String.init)
                where part != "$PATH" && part != "${PATH}" {
                    if let directory = expand(part, home: home), !result.pathDirectories.contains(directory) {
                        result.pathDirectories.append(directory)
                    }
                }
            } else if let directory = expand(value, home: home) {
                result.variables[name] = directory
            }
        }
        return result
    }

    /// Valor sem aspas externas e sem comentario; nil se tiver comando, aspas internas ou, fora de aspas,
    /// espaco.
    private static func plainValue(_ raw: String) -> String? {
        var value = raw.trimmingCharacters(in: .whitespaces)
        var forbidden = ["$(", "`", "\"", "'", ";", "&", "|"]
        if let quote = value.first, quote == "\"" || quote == "'" {
            guard value.count >= 2, value.last == quote else { return nil }
            value = String(value.dropFirst().dropLast())
        } else {
            if let comment = value.range(of: " #") {
                value = String(value[..<comment.lowerBound]).trimmingCharacters(in: .whitespaces)
            }
            forbidden.append(" ")
        }
        guard !value.isEmpty, !forbidden.contains(where: { value.contains($0) }) else { return nil }
        return value
    }

    /// `~`, `$HOME` ou `${HOME}` no inicio viram a pasta do usuario; qualquer outra variavel recusa.
    private static func expand(_ value: String, home: String) -> String? {
        var path = value
        for prefix in ["${HOME}", "$HOME", "~"] where path == prefix || path.hasPrefix(prefix + "/") {
            path = home + path.dropFirst(prefix.count)
            break
        }
        guard path.hasPrefix("/"), !path.contains("$") else { return nil }
        return URL(fileURLWithPath: path).standardizedFileURL.path
    }
}
