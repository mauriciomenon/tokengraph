import Foundation
import Testing
@testable import TokenGraphCore

struct ToolDetectionTests {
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
}
