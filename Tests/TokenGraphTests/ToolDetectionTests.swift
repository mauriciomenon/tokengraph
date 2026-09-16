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

    @Test func defaultRootsMatchLoaderCriteriaWithoutReadingSettings() {
        let roots = ToolDetection.dataRoots
        for tool in ToolID.allCases where tool != .cursor {
            #expect(roots[tool] == tool.sessionRoots)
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
        #expect(paths.contains("\(home)/.local/share/devin/cli/sessions.db"))
        #expect(paths.contains("\(home)/Library/Application Support/Devin/User/globalStorage/state.vscdb"))
        #expect(paths.contains("\(home)/Library/Application Support/Devin - Next/User/globalStorage/state.vscdb"))
        #expect(!paths.contains("\(home)/.devin"))
    }
}
