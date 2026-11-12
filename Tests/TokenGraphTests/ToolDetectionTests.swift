import Foundation
import Testing
@testable import TokenGraphCore

struct ToolDetectionTests {
    @Test @MainActor func desktopApplicationsKeepDistinctToolIdentity() async {
        let directory = URL(fileURLWithPath: "/fixture/Applications")
        let applications: [ToolID: String] = [
            .opencode: "OpenCode.app", .devin: "Devin.app", .minimax: "MiniMax Code.app"
        ]
        let existing = Set(applications.values.map {
            directory.appendingPathComponent($0 + "/Contents/Info.plist").path
        })
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        await store.refreshToolDetection {
            ToolDetection.scan(
                roots: [:], executableDirectories: [], applicationDirectories: [directory],
                exists: { existing.contains($0) }, executable: { _ in false }
            )
        }
        #expect(Set(store.toolGroups(range: store.range).installed) == Set(applications.keys))
        #expect(!store.isToolInstalled(.windsurf))
        for (tool, name) in applications {
            #expect(store.toolDetections.first { $0.tool == tool }?.programPaths
                    == [directory.appendingPathComponent(name).path])
        }
    }

    @Test(arguments: ["/Applications", "/fixture/Applications"])
    @MainActor func zcodeApplicationBelongsToInstalledGroup(directory: String) async throws {
        let application = directory + "/ZCode.app"
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.events = [TokenEvent(date: store.range.lowerBound, tool: .zcode, input: 12, output: 7, total: 19)]
        await store.refreshToolDetection {
            ToolDetection.scan(
                roots: [:], executableDirectories: [],
                applicationDirectories: [URL(fileURLWithPath: directory)],
                exists: { $0 == application + "/Contents/Info.plist" }, executable: { _ in false }
            )
        }
        let detection = try #require(store.toolDetections.first { $0.tool == .zcode })
        #expect(detection.programPaths == [application])
        #expect(detection.dataPaths.isEmpty)
        #expect(store.isToolInstalled(.zcode))
        #expect(store.isToolEnabled(.zcode))
        #expect(store.toolGroups(range: store.range).installed == [.zcode])
        #expect(!store.toolGroups(range: store.range).other.contains(.zcode))
        #expect(store.periodInventoryByTool[.zcode]?.total == 19)
        store.events = []
        #expect(store.isToolInstalled(.zcode))
        #expect(store.toolGroups(range: store.range).installed == [.zcode])
        #expect(!store.isToolEnabled(.zcode))
    }

    @Test @MainActor func zcodeHistoryWithoutApplicationRemainsAvailable() async {
        let root = "/fixture/.zcode/cli/agents"
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.events = [TokenEvent(date: store.range.lowerBound, tool: .zcode, input: 12, output: 7, total: 19)]
        await store.refreshToolDetection {
            ToolDetection.scan(
                roots: [.zcode: [URL(fileURLWithPath: root)]], executableDirectories: [],
                applicationDirectories: [URL(fileURLWithPath: "/fixture/Applications")],
                exists: { $0 == root }, executable: { _ in false }
            )
        }
        #expect(!store.isToolInstalled(.zcode))
        #expect(store.isToolEnabled(.zcode))
        #expect(store.toolGroups(range: store.range).installed.isEmpty)
        #expect(store.toolGroups(range: store.range).other.contains(.zcode))
        #expect(store.periodInventoryByTool[.zcode]?.total == 19)
    }

    @Test func dataDoesNotImplyInstalledProgram() throws {
        let path = "/fixture/.codex/sessions"
        let results = ToolDetection.scan(
            roots: [.codex: [URL(fileURLWithPath: path)]],
            executableDirectories: [], applicationDirectories: [],
            exists: { $0 == path }, executable: { _ in false }
        )
        let codex = try #require(results.first { $0.tool == .codex })
        #expect(codex.dataPaths == [path])
        #expect(codex.programPaths.isEmpty)
        #expect(results.count == ToolID.allCases.count)
    }

    @Test func fullPathsAndAliasesAreDetectedWithoutDuplicates() throws {
        let directory = URL(fileURLWithPath: "/fixture/long directory/bin")
        let path = directory.appendingPathComponent("cursor-agent").path
        let results = ToolDetection.scan(
            roots: [:], executableDirectories: [directory, directory], applicationDirectories: [],
            exists: { _ in false }, executable: { $0 == path }
        )
        let agent = try #require(results.first { $0.tool == .cursorAgent })
        #expect(agent.programPaths == [path])
        #expect(agent.dataPaths.isEmpty)
        #expect(results.first { $0.tool == .cursor }?.programPaths.isEmpty == true)
    }

    @Test func existingNonExecutableCandidateIsNotProgram() throws {
        let results = ToolDetection.scan(
            roots: [:], executableDirectories: [URL(fileURLWithPath: "/fixture/bin")],
            applicationDirectories: [], exists: { _ in true }, executable: { _ in false }
        )
        #expect(results.allSatisfy { $0.programPaths.isEmpty })
    }

    @Test func cursorApplicationAndDatabaseRemainSeparate() throws {
        let database = "/fixture/Library/Application Support/Cursor/User/globalStorage/state.vscdb"
        let application = "/fixture/Applications/Cursor.app"
        let existing = Set([database, application + "/Contents/Info.plist"])
        let results = ToolDetection.scan(
            roots: [.cursor: [URL(fileURLWithPath: database)]], executableDirectories: [],
            applicationDirectories: [URL(fileURLWithPath: "/fixture/Applications")],
            exists: { existing.contains($0) }, executable: { _ in false }
        )
        let cursor = try #require(results.first { $0.tool == .cursor })
        #expect(cursor.dataPaths == [database])
        #expect(cursor.programPaths == [application])
    }

    @Test func defaultRootsDetectamMaisQueLembramSemSairDoHome() {
        let roots = ToolDetection.dataRoots
        for tool in ToolID.allCases where tool != .cursor {
            #expect(roots[tool] == tool.discoveryRoots)
            let canonical = Set(tool.sessionRoots.map(\.path))
            #expect(canonical.isSubset(of: Set(tool.discoveryRoots.map(\.path))))
        }
        #expect(roots[.cursor]?.first?.path == FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Cursor/User/globalStorage/state.vscdb").path)
    }

    @Test func devinNextAplicativoEhReconhecidoComoPrograma() throws {
        let application = "/fixture/Applications/Devin - Next.app"
        let results = ToolDetection.scan(
            roots: [:], executableDirectories: [],
            applicationDirectories: [URL(fileURLWithPath: "/fixture/Applications")],
            exists: { $0 == application + "/Contents/Info.plist" }, executable: { _ in false }
        )
        let devin = try #require(results.first { $0.tool == .devin })
        #expect(devin.programPaths == [application])
    }

    @Test func devinRootsApontamParaOsDadosReaisDeUso() {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let paths = ToolID.devin.sessionRoots.map(\.path)
        #expect(paths.contains("\(ToolID.dataHome().path)/devin/cli/sessions.db"))
        #expect(paths.contains("\(home)/Library/Application Support/Devin/User/globalStorage/state.vscdb"))
        #expect(paths.contains("\(home)/Library/Application Support/Devin - Next/User/globalStorage/state.vscdb"))
        #expect(!paths.contains("\(home)/.devin"))
    }

    @Test func ferramentasNovasApontamParaProgramasECaminhosReais() {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        #expect(ToolID.dsh.commandNames == ["dsh"])
        #expect(ToolID.dsh.applicationNames.contains("DSH Desktop.app"))
        #expect(ToolID.dsh.applicationNames.contains("Open DeepSeek Harness Desktop.app"))
        #expect(ToolID.dsh.sessionRoots.map(\.path).contains("\(home)/.dsh/dsh-usage"))
        #expect(ToolID.dsh.discoveryRoots.map(\.path).contains("\(home)/.dsh"))
        #expect(ToolID.antigravity.sessionRoots.map(\.path)
            .contains("\(home)/.gemini/antigravity/conversations"))
        #expect(ToolID.antigravity.discoveryRoots.map(\.path).contains("\(home)/.gemini/antigravity"))
        #expect(ToolID.qcoder.directoryAliases.contains("qoder"))
        #expect(ToolID.qcoder.commandNames.contains("qoder"))
        #expect(ToolID.qcoder.sessionRoots.map(\.path).contains("\(home)/.qoder/projects"))
        #expect(ToolID.qcoder.applicationNames.contains("Qoder.app"))
        #expect(ToolID.qcoder.applicationNames.contains("Qoder IDE.app"))
        #expect(ToolID.mimo.applicationNames.contains("Xiaomi MiMo AI.app"))
        #expect(ToolID.codeamp.sessionRoots.map(\.path).contains("\(home)/.codeamp"))
        #expect(ToolID.freeamp.sessionRoots.map(\.path).contains("\(home)/.freeamp"))
    }

    @Test func registryNaoReclamaComandoOuAplicativoParaDuasFerramentas() {
        var commands: Set<String> = []
        var applications: Set<String> = []
        for tool in ToolID.allCases {
            for command in tool.commandNames {
                #expect(commands.insert(command).inserted, "\(command) repetido em \(tool.rawValue)")
            }
            for application in tool.applicationNames {
                #expect(applications.insert(application).inserted, "\(application) repetido em \(tool.rawValue)")
            }
            #expect(!tool.commandNames.isEmpty || !tool.applicationNames.isEmpty || !tool.sessionRoots.isEmpty)
        }
    }

    @Test func discoveryRootsIncluemVariantesXDGSemDuplicar() {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let devin = ToolID.devin.discoveryRoots.map(\.path)
        #expect(devin.contains("\(ToolID.dataHome().path)/devin"))
        #expect(devin.contains("\(ToolID.configHome().path)/devin"))
        #expect(devin.contains("\(home)/.devin"))
        let ccswitch = ToolID.ccswitch.discoveryRoots.map(\.path)
        #expect(ccswitch.contains("\(ToolID.dataHome().path)/cc-switch"))
        #expect(devin.count == Set(devin).count)
        #expect(ccswitch.count == Set(ccswitch).count)
    }

    @Test func agentesSemIntegracaoFiltramComandosJaConhecidos() {
        let directory = URL(fileURLWithPath: "/fixture/bin")
        let found = ToolDetection.scanUnsupportedAgents(
            names: ["crush", "goose", "devin"],
            executableDirectories: [directory],
            executable: { $0 == directory.appendingPathComponent("crush").path
                || $0 == directory.appendingPathComponent("devin").path }
        )
        #expect(found == ["crush"])
    }

    @Test @MainActor func refreshDeDiscoAtualizaDeteccaoEAgentesSemIntegracao() async {
        let store = UsageStore(settings: AppSettings(), installedTools: [])
        store.refreshIO = UsageRefreshIO(
            loadCache: { nil }, stamps: { _ in .empty }, save: { _ in }, size: { 0 },
            load: { _, _, _, _, _ in
                UsageLoadResult(events: [], status: ToolStatus(tool: .devin, available: true, eventCount: 0))
            }
        )
        store.detectionScan = { [] }
        store.unsupportedScan = { ["crush", "goose"] }
        await store.refreshFromDisk(force: true)
        #expect(store.toolDetections.isEmpty)
        #expect(store.unsupportedAgents == ["crush", "goose"])
        store.detectionScan = {
            [ToolDetection(tool: .devin, dataPaths: ["/fixture/sessions.db"], programPaths: ["/fixture/bin/devin"])]
        }
        store.unsupportedScan = { [] }
        await store.refreshFromDisk(force: true)
        #expect(store.isToolInstalled(.devin))
        #expect(store.unsupportedAgents.isEmpty)
    }

    /// O Bito herdava os aliases do OpenCodex: com OpenCodex instalado, o Bito
    /// aparecia como instalado sem existir nenhum arquivo dele.
    @Test func bitoNaoCompartilhaDiretorioComOpenCodex() {
        #expect(ToolID.bito.directoryAliases == ["bitowingman"])
        #expect(!ToolID.bito.directoryAliases.contains("opencodex"))
        #expect(ToolID.opencodex.directoryAliases == ["opencodex"])
    }

    @Test func pastaSoComSkillsNaoProvaFerramentaInstalada() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("tg-skills-\(UUID())")
        let soSkills = root.appendingPathComponent(".kiro")
        let comDados = root.appendingPathComponent(".kimi")
        try FileManager.default.createDirectory(
            at: soSkills.appendingPathComponent("skills/playwright"), withIntermediateDirectories: true)
        try Data().write(to: soSkills.appendingPathComponent(".DS_Store"))
        try FileManager.default.createDirectory(
            at: comDados.appendingPathComponent("sessions"), withIntermediateDirectories: true)
        try FileManager.default.createDirectory(
            at: comDados.appendingPathComponent("skills"), withIntermediateDirectories: true)
        defer { do { try FileManager.default.removeItem(at: root) } catch { Issue.record(error) } }
        #expect(!ToolID.hasToolContent(atPath: soSkills.path))
        #expect(ToolID.hasToolContent(atPath: comDados.path))
        #expect(!ToolID.hasToolContent(atPath: root.appendingPathComponent(".ausente").path))
        let banco = root.appendingPathComponent("state.db")
        try Data([1]).write(to: banco)
        #expect(ToolID.hasToolContent(atPath: banco.path))
    }

    /// CLI instalado por `npm i -g` sob nvm/fnm fica fora do PATH do app aberto pelo Finder.
    @Test func gestoresDeNodeEntramNosDiretoriosDeProgramas() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: home) }
        let nvm = home.appendingPathComponent(".nvm/versions/node/v22.11.0/bin")
        let fnm = home.appendingPathComponent(".local/share/fnm/node-versions/v20.18.0/installation/bin")
        let fnmLegado = home.appendingPathComponent(".fnm/node-versions/v18.20.0/installation/bin")
        let nvmXDG = home.appendingPathComponent(".config/nvm/versions/node/v24.0.0/bin")
        for folder in [nvm, fnm, fnmLegado, nvmXDG] {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        let gemini = nvm.appendingPathComponent("gemini")
        try Data().write(to: gemini)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: gemini.path)

        let directories = ToolDetection.managerDirectories(home: home, environment: [:])
        #expect(directories.contains(nvm.path))
        #expect(directories.contains(fnm.path))
        #expect(directories.contains(fnmLegado.path))
        #expect(directories.contains(nvmXDG.path))
        for fixo in [".volta/bin", "Library/pnpm", "Library/pnpm/bin", ".local/share/pnpm", ".local/share/mise/shims"] {
            #expect(directories.contains(home.appendingPathComponent(fixo).path), "\(fixo)")
        }

        let found = ToolDetection.scan(
            roots: [:], executableDirectories: directories.map { URL(fileURLWithPath: $0) },
            applicationDirectories: [], exists: { _ in false }
        )
        #expect(found.first { $0.tool == .gemini }?.programPaths == [gemini.path])
    }
}
