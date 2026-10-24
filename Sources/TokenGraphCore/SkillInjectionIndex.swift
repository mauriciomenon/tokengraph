import Foundation

/// Levantamento das skills instaladas na maquina de quem usa o app: trechos do corpo de cada SKILL.md,
/// para reconhecer a skill quando o texto dela e injetado inteiro no contexto (hook de inicio de
/// sessao, prompt de sistema). Nada de lista de skills no codigo: so os lugares onde procurar.
///
/// Texto e corpo sao normalizados do mesmo jeito (so letras e numeros, minusculas, NFC), entao
/// quebra de linha, aspas, travessao, titulos e escapes nao importam. Do corpo saem janelas de
/// `janela` bytes em posicoes fixas; no texto candidato todas as posicoes sao conferidas. A skill
/// conta quando aparecem pelo menos `minimoDeTrechos` janelas distintas dela: uma frase citada nao basta.
struct SkillInjectionIndex: Sendable {
    static let janela = 32
    static let passo = 40
    static let trechosPorSkill = 12
    static let minimoDeTrechos = 2

    /// Indice pronto. Cada janela (bytes normalizados) guarda as copias de SKILL.md (variantes) de onde
    /// saiu; a regra de "metade dos trechos" vale por copia (versoes de uma skill nao somam trechos).
    private final class Dados: Sendable {
        let chaves: [[UInt8]]
        let variantesDaChave: [[Int]]
        let nomeDaVariante: [String]
        let trechosPorVariante: [Int]
        let porHash: [UInt64: [Int]]
        let pacotes: Set<String>

        init(
            chaves: [[UInt8]], variantesDaChave: [[Int]], nomeDaVariante: [String], pacotes: Set<String>
        ) {
            self.chaves = chaves
            self.variantesDaChave = variantesDaChave
            self.nomeDaVariante = nomeDaVariante
            var trechos = [Int](repeating: 0, count: nomeDaVariante.count)
            for variantes in variantesDaChave { for variante in variantes { trechos[variante] += 1 } }
            trechosPorVariante = trechos
            var porHash: [UInt64: [Int]] = [:]
            for (posicao, chave) in chaves.enumerated() {
                porHash[chave.withUnsafeBufferPointer { SkillInjectionIndex.hash($0, 0) }, default: []].append(posicao)
            }
            self.porHash = porHash
            self.pacotes = pacotes
        }

        static let vazio = Dados(chaves: [], variantesDaChave: [], nomeDaVariante: [], pacotes: [])
    }

    /// Montagem preguicosa: o levantamento (~2 s) so roda quando um arquivo precisa do indice.
    private final class Fonte: @unchecked Sendable {
        private let trava = NSLock()
        private var pronto: Dados?
        private var montar: (@Sendable () -> Dados)?

        init(pronto: Dados) { self.pronto = pronto }
        init(montar: @escaping @Sendable () -> Dados) { self.montar = montar }

        var dados: Dados {
            trava.lock()
            defer { trava.unlock() }
            if let pronto { return pronto }
            let novo = montar?() ?? .vazio
            pronto = novo
            montar = nil
            return novo
        }
    }

    private let fonte: Fonte
    private var dados: Dados { fonte.dados }

    /// Pacotes declarados no pi/omp (`packages` do settings.json): uma secao do prompt de sistema
    /// com esse nome e a injecao do proprio pacote.
    var pacotes: Set<String> { dados.pacotes }

    static let empty = SkillInjectionIndex(fonte: Fonte(pronto: .vazio))

    /// Indice montado so no primeiro uso.
    static func lazy(_ montar: @escaping @Sendable () -> SkillInjectionIndex) -> SkillInjectionIndex {
        SkillInjectionIndex(fonte: Fonte { montar().dados })
    }

    private init(fonte: Fonte) { self.fonte = fonte }

    /// Quantas skills o indice reconhece (alguma copia com trechos suficientes).
    var skillCount: Int {
        let dados = dados
        return Set(dados.nomeDaVariante.indices.filter { dados.trechosPorVariante[$0] >= Self.minimoDeTrechos }
            .map { dados.nomeDaVariante[$0] }).count
    }

    // MARK: - Reconhecimento

    /// Skills cujo corpo aparece no texto: alguma copia da skill com pelo menos `minimoDeTrechos` trechos
    /// distintos e pelo menos metade dos trechos indexados dela. A injecao real traz o corpo do comeco
    /// (todos ou quase todos os trechos); um paragrafo que duas skills compartilham, ou uma frase citada,
    /// casa poucos.
    func skills(in texto: String) -> [String] {
        let dados = dados
        guard !dados.chaves.isEmpty else { return [] }
        let bytes = Self.normalized(texto)
        guard bytes.count >= Self.janela else { return [] }
        var achados: [Int: Set<Int>] = [:]
        bytes.withUnsafeBufferPointer { texto in
            Self.varrer(texto) { inicio, valor in
                guard let candidatos = dados.porHash[valor] else { return }
                for posicao in candidatos {
                    let igual = dados.chaves[posicao].withUnsafeBufferPointer {
                        memcmp($0.baseAddress, texto.baseAddress! + inicio, Self.janela) == 0
                    }
                    guard igual else { continue }
                    for variante in dados.variantesDaChave[posicao] { achados[variante, default: []].insert(posicao) }
                }
            }
        }
        var nomes = Set<String>()
        for (variante, posicoes) in achados
        where posicoes.count >= max(Self.minimoDeTrechos, (dados.trechosPorVariante[variante] + 1) / 2) {
            nomes.insert(dados.nomeDaVariante[variante])
        }
        return nomes.sorted()
    }

    /// Hash polinomial de `janela` bytes a partir de `inicio` (o mesmo que `varrer` rola).
    fileprivate static func hash(_ bytes: UnsafeBufferPointer<UInt8>, _ inicio: Int) -> UInt64 {
        var valor: UInt64 = 0
        for indice in inicio..<(inicio + janela) { valor = valor &* base &+ UInt64(bytes[indice]) }
        return valor
    }

    private static let base: UInt64 = 0x0000_0100_0000_01b3
    /// base^(janela-1), para tirar o byte que sai da janela.
    private static let basePotencia: UInt64 = (1..<janela).reduce(1) { acumulado, _ in acumulado &* base }

    /// Hash de cada janela do texto, rolando um byte por vez (sem refazer os 32 bytes por posicao).
    private static func varrer(_ bytes: UnsafeBufferPointer<UInt8>, _ corpo: (Int, UInt64) -> Void) {
        guard bytes.count >= janela else { return }
        var valor = hash(bytes, 0)
        corpo(0, valor)
        // Texto de exatamente `janela` bytes tem uma janela so (`1...0` encerraria o app).
        guard bytes.count > janela else { return }
        for inicio in 1...(bytes.count - janela) {
            valor = (valor &- UInt64(bytes[inicio - 1]) &* basePotencia) &* base &+ UInt64(bytes[inicio + janela - 1])
            corpo(inicio, valor)
        }
    }

    // MARK: - Construcao

    /// Uma skill lida do disco: nome, frontmatter e comeco do corpo ja normalizados.
    struct Skill {
        var nome: String
        var frontmatter: [UInt8]
        var corpo: [UInt8]
    }

    /// Indice a partir de skills ja lidas (copias identicas, mesmo nome e corpo, entram uma vez). Os nomes
    /// sao unificados por familia antes (`p:x` e `x` sao a mesma skill quando o corpo e igual ao de um so
    /// plugin), para uma injecao nunca contar duas vezes. Janela que tambem e trecho do frontmatter da
    /// propria skill (a descricao repete o comeco do corpo e aparece nos catalogos de skills) fica fora;
    /// janela que aparece em qualquer posicao do corpo de outra skill fica fora.
    static func build(_ lidas: [Skill], pacotes: Set<String>) -> SkillInjectionIndex {
        var vistas = Set<String>()
        let skills = lidas.filter { vistas.insert($0.nome + "|" + String(decoding: $0.corpo, as: UTF8.self)).inserted }
        let canonico = familias(skills)
        // Por janela: ate dois nomes (o segundo ja a torna ambigua) e as copias de onde saiu.
        var nomesDaJanela: [[UInt8]: Set<String>] = [:]
        var variantesDaJanela: [[UInt8]: [Int]] = [:]
        for (variante, (skill, nome)) in zip(skills, canonico).enumerated() {
            let frontmatter = Data(skill.frontmatter)
            var inicio = 0
            var tomadas = 0
            while inicio + janela <= skill.corpo.count, tomadas < trechosPorSkill {
                let chave = Array(skill.corpo[inicio..<(inicio + janela)])
                if frontmatter.range(of: Data(chave)) == nil {
                    if (nomesDaJanela[chave]?.count ?? 0) < 2 { nomesDaJanela[chave, default: []].insert(nome) }
                    variantesDaJanela[chave, default: []].append(variante)
                    tomadas += 1
                }
                inicio += passo
            }
        }
        // Trecho de uma skill que aparece em QUALQUER posicao do corpo de outra (paragrafo comum depois de
        // titulos diferentes) tambem e compartilhado: injetar a outra casaria este trecho.
        let janelas = Array(nomesDaJanela.keys)
        var tabela: [UInt64: [Int]] = [:]
        for (posicao, chave) in janelas.enumerated() {
            tabela[chave.withUnsafeBufferPointer { hash($0, 0) }, default: []].append(posicao)
        }
        for (skill, nome) in zip(skills, canonico) {
            skill.corpo.withUnsafeBufferPointer { corpo in
                varrer(corpo) { inicio, valor in
                    guard let candidatos = tabela[valor] else { return }
                    for posicao in candidatos {
                        let nomes = nomesDaJanela[janelas[posicao]] ?? []
                        guard nomes.count == 1, !nomes.contains(nome) else { continue }
                        let igual = janelas[posicao].withUnsafeBufferPointer {
                            memcmp($0.baseAddress, corpo.baseAddress! + inicio, janela) == 0
                        }
                        if igual { nomesDaJanela[janelas[posicao], default: []].insert(nome) }
                    }
                }
            }
        }
        let validas = janelas.filter { nomesDaJanela[$0]?.count == 1 }.sorted { $0.lexicographicallyPrecedes($1) }
        let dados = Dados(
            chaves: validas, variantesDaChave: validas.map { variantesDaJanela[$0] ?? [] },
            nomeDaVariante: canonico, pacotes: pacotes)
        return SkillInjectionIndex(fonte: Fonte(pronto: dados))
    }

    /// Nome canonico de cada skill levantada: `x` sem prefixo vira `p:x` quando ha um unico plugin `p`
    /// com `x` de MESMO corpo (copia da skill do plugin). Skill propria de mesmo nome e corpo diferente
    /// fica `x`; varios plugins (`a:x`, `b:x`) ficam cada um com o seu.
    /// Um nome por skill, na ordem de `skills` (duas copias soltas de `x` podem ter corpos diferentes).
    static func familias(_ skills: [Skill]) -> [String] {
        func base(_ nome: String) -> String {
            nome.firstIndex(of: ":").map { String(nome[nome.index(after: $0)...]) } ?? nome
        }
        var prefixados: [String: [Skill]] = [:]
        for skill in skills where skill.nome.contains(":") { prefixados[base(skill.nome), default: []].append(skill) }
        return skills.map { skill in
            guard !skill.nome.contains(":") else { return skill.nome }
            let iguais = Set((prefixados[skill.nome] ?? []).filter { $0.corpo == skill.corpo }.map(\.nome))
            return iguais.count == 1 ? (iguais.first ?? skill.nome) : skill.nome
        }
    }

    /// Normaliza para bytes UTF-8 so de letras e numeros, em minusculas e NFC.
    static func normalized(_ texto: String) -> [UInt8] {
        var saida: [UInt8] = []
        saida.reserveCapacity(texto.utf8.count)
        // Caminho rapido para texto so ASCII (quase todo SKILL.md): mesmo resultado do caminho Unicode.
        var soASCII = true
        for byte in texto.utf8 {
            switch byte {
            case 0x30...0x39, 0x61...0x7A: saida.append(byte)
            case 0x41...0x5A: saida.append(byte + 0x20)
            case 0x80...: soASCII = false
            default: break
            }
            if !soASCII { break }
        }
        if soASCII { return saida }
        saida.removeAll(keepingCapacity: true)
        for escalar in texto.precomposedStringWithCanonicalMapping.lowercased().unicodeScalars
        where escalar.properties.isAlphabetic || escalar.properties.numericType != nil {
            saida.append(contentsOf: String(escalar).utf8)
        }
        return saida
    }

    /// SKILL.md em frontmatter e comeco do corpo. O corpo fica inteiro (titulos, listas e codigo
    /// tambem aparecem no texto injetado; tirar algo daqui criaria janelas que nunca casam).
    static func parse(_ texto: String, nome: String) -> Skill {
        var linhas = texto.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")[...]
        var frontmatter: [String] = []
        if linhas.first?.trimmingCharacters(in: .whitespaces) == "---" {
            linhas = linhas.dropFirst()
            while let linha = linhas.first, linha.trimmingCharacters(in: .whitespaces) != "---" {
                frontmatter.append(linha)
                linhas = linhas.dropFirst()
            }
            linhas = linhas.dropFirst()
        }
        // As janelas saem do comeco; o resto (ate 8 KB) serve para achar trecho que outra skill repete.
        let limite = 8 * 1024
        var corpo: [UInt8] = []
        for linha in linhas where corpo.count < limite { corpo += normalized(linha) }
        if corpo.count > limite { corpo.removeLast(corpo.count - limite) }
        return Skill(nome: nome, frontmatter: normalized(frontmatter.joined(separator: "\n")), corpo: corpo)
    }

    // MARK: - Levantamento na maquina

    /// Raizes de cada ferramenta conhecida (`~/.<alias>`, `~/.config/<alias>`, `~/.local/share/<alias>`)
    /// e `~/.agents`, a pasta de skills compartilhada entre agentes.
    static func defaultRoots(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> [URL] {
        var raizes = ToolID.allCases.flatMap(\.discoveryRoots)
        raizes.append(home.appendingPathComponent(".agents"))
        var vistas = Set<String>()
        return raizes.filter { vistas.insert($0.standardizedFileURL.path).inserted }
    }

    /// Indice das skills instaladas e dos pacotes do pi/omp desta maquina.
    static func installed(home: URL = FileManager.default.homeDirectoryForCurrentUser) -> SkillInjectionIndex {
        let pacotes = packageNames(settings: [
            home.appendingPathComponent(".pi/agent/settings.json"),
            home.appendingPathComponent(".omp/agent/settings.json")
        ])
        return build(readSkills(roots: defaultRoots(home: home)), pacotes: pacotes)
    }

    /// Bytes lidos do comeco de cada SKILL.md: frontmatter e o inicio do corpo, que e tudo o que o
    /// indice usa (`trechosPorSkill` janelas a cada `passo`).
    static let bytesLidos = 16 * 1024

    /// Le os SKILL.md das pastas de skills e de plugins das raizes (todas as copias: mesmo nome e tamanho
    /// nao garante o mesmo texto; copias identicas sao unidas no `build`).
    static func readSkills(roots: [URL]) -> [Skill] {
        let pendentes: [(URL, String)] = skillFiles(roots: roots).compactMap { arquivo in
            SkillUsageLoader.skillName(fromSkillFile: arquivo.path).map { (arquivo, $0) }
        }
        // Leitura em paralelo: milhares de arquivos pequenos, o custo e abrir e ler. Cada indice guarda o
        // seu resultado (nil quando o arquivo nao abre), na ordem da lista.
        let saida = ParallelSlices<Skill?>(count: pendentes.count)
        // Pool por arquivo: sem ele o lixo da leitura (URLs, dados, textos) somava ~250 MB ate o fim.
        DispatchQueue.concurrentPerform(iterations: pendentes.count) { indice in
            autoreleasepool {
                saida.store(.success(readSkill(pendentes[indice].0, nome: pendentes[indice].1)), at: indice)
            }
        }
        return ((try? saida.values()) ?? []).compactMap { $0 }
    }

    private static func readSkill(_ arquivo: URL, nome: String) -> Skill? {
        guard let leitor = try? FileHandle(forReadingFrom: arquivo) else { return nil }
        defer { try? leitor.close() }
        guard let dados = (try? leitor.read(upToCount: bytesLidos)) ?? nil else { return nil }
        return parse(String(decoding: dados, as: UTF8.self), nome: nome)
    }

    /// Pastas que guardam skills: nome comecando com `skills` ou `plugins`/`installed-plugins`,
    /// achadas ate 3 niveis abaixo de cada raiz (sem entrar em pasta oculta; link simbolico para pasta
    /// e seguido uma vez). Dentro delas a busca e completa (inclusive `.system`), sem `node_modules` nem
    /// `.git`.
    static func skillFiles(roots: [URL]) -> [URL] {
        let fm = FileManager.default
        let containers = containers(roots: roots)
        var arquivos: [URL] = []
        var vistos = Set<String>()
        var percorridas = Set<String>()
        for container in containers {
            // O enumerador nao entra em link: lista o destino e devolve os caminhos sob o link.
            // ponytail: link para pasta DENTRO de uma pasta de skills nao e seguido (custa ~0,6 s por
            // levantamento conferir cada entrada); seguir se aparecer skill fora de pastas lidas direto.
            let destino = container.resolvingSymlinksInPath()
            guard percorridas.insert(destino.path).inserted,
                let enumerador = fm.enumerator(at: destino, includingPropertiesForKeys: [], options: [])
            else { continue }
            // Pool por entrada: o enumerador devolve URLs do Foundation que so sairiam no fim do levantamento.
            while let url = autoreleasepool(invoking: { enumerador.nextObject() as? URL }) {
                autoreleasepool {
                    let nome = url.lastPathComponent
                    if nome == "node_modules" || nome == ".git" {
                        enumerador.skipDescendants()
                        return
                    }
                    guard nome == "SKILL.md" || nome == "skill.md",
                        vistos.insert(url.resolvingSymlinksInPath().path).inserted
                    else { return }
                    // Caminho sob o link, pelos ultimos `level` componentes (imune a /private/var x /var).
                    arquivos.append(
                        url.pathComponents.suffix(enumerador.level).reduce(container) { $0.appendingPathComponent($1) })
                }
            }
        }
        return arquivos
    }

    /// Marca barata das pastas de skills: data de modificacao das pastas ate 3 niveis dentro de cada uma
    /// (skill, plugin ou versao nova muda a pasta que a contem). Igual a anterior = indice anterior vale.
    static func fingerprint(containers: [URL]) -> [String: Date] {
        let fm = FileManager.default
        var marca: [String: Date] = [:]
        var fila = containers.map { ($0.resolvingSymlinksInPath(), 0) }
        while !fila.isEmpty { autoreleasepool {
            let (pasta, nivel) = fila.removeLast()
            // Pasta oculta conta (`.system` guarda skills e a leitura entra nela).
            guard let valores = try? pasta.resourceValues(forKeys: [.contentModificationDateKey]),
                let data = valores.contentModificationDate, marca.updateValue(data, forKey: pasta.path) == nil,
                nivel < 3,
                let filhos = try? fm.contentsOfDirectory(
                    at: pasta, includingPropertiesForKeys: [.isDirectoryKey], options: [])
            else { return }
            // `.git` muda a cada comando git e `node_modules` nao tem skill: a leitura tambem os pula.
            // Pasta de skill que e link simbolico nao entra na marca (so pelo teto de 6 h), como na leitura.
            for filho in filhos where filho.lastPathComponent != ".git" && filho.lastPathComponent != "node_modules"
                && (try? filho.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true {
                fila.append((filho, nivel + 1))
            }
        } }
        return marca
    }

    /// Pastas que guardam skills: nome comecando com `skills` ou `plugins`/`installed-plugins`,
    /// achadas ate 3 niveis abaixo de cada raiz (sem entrar em pasta oculta; link simbolico para pasta
    /// e seguido).
    static func containers(roots: [URL]) -> [URL] {
        let fm = FileManager.default
        func ehContainer(_ nome: String) -> Bool {
            nome.hasPrefix("skills") || nome == "plugins" || nome == "installed-plugins"
        }
        var visitadas = Set<String>()
        var containers: [URL] = []
        var fila: [(URL, Int)] = roots.map { ($0, 0) }
        while !fila.isEmpty { autoreleasepool {
            let (pasta, nivel) = fila.removeFirst()
            guard visitadas.insert(pasta.resolvingSymlinksInPath().path).inserted else { return }
            if ehContainer(pasta.lastPathComponent) {
                // Fica o caminho como a ferramenta o ve (o link `skills`), nao o destino: o nome da
                // skill depende de `/skills/` no caminho.
                containers.append(pasta)
                return
            }
            guard nivel < 3,
                let filhos = try? fm.contentsOfDirectory(
                    at: pasta, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles])
            else { return }
            for filho in filhos {
                var pastaReal: ObjCBool = false
                guard fm.fileExists(atPath: filho.resolvingSymlinksInPath().path, isDirectory: &pastaReal),
                    pastaReal.boolValue
                else { continue }
                fila.append((filho, nivel + 1))
            }
        } }
        return containers
    }

    /// Nome de cada pacote declarado (`git:github.com/autor/ponytail` -> `ponytail`,
    /// `npm:@escopo/pi-fff` -> `pi-fff`), em minusculas.
    static func packageNames(settings: [URL]) -> Set<String> {
        var nomes = Set<String>()
        for url in settings {
            guard let dados = try? Data(contentsOf: url),
                let objeto = JSONValue.object(try? JSONSerialization.jsonObject(with: dados)),
                let pacotes = objeto["packages"] as? [Any]
            else { continue }
            for pacote in pacotes {
                let texto = JSONValue.string(pacote) ?? JSONValue.object(pacote).flatMap {
                    JSONValue.string($0["source"]) ?? JSONValue.string($0["name"])
                }
                guard var nome = texto?.split(separator: "/").last.map(String.init) else { continue }
                if let doisPontos = nome.lastIndex(of: ":") { nome = String(nome[nome.index(after: doisPontos)...]) }
                if nome.hasSuffix(".git") { nome = String(nome.dropLast(4)) }
                if let arroba = nome.firstIndex(of: "@"), arroba != nome.startIndex { nome = String(nome[..<arroba]) }
                if !nome.isEmpty { nomes.insert(nome.lowercased()) }
            }
        }
        return nomes
    }
}
