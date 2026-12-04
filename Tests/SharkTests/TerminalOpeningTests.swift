import AppKit
import XCTest
@testable import Shark

final class TerminalOpeningTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: directory)
    }

    @MainActor
    func testExternalTerminalReceivesDirectoryAndExplicitApplication() async throws {
        let application = URL(fileURLWithPath: "/System/Applications/Utilities/Terminal.app")
        var receivedURLs: [URL] = []
        var receivedApplication: URL?
        let opener = TerminalOpener(findApplication: { application }, openURLs: { urls, app in
            receivedURLs = urls
            receivedApplication = app
        })
        try await opener.open(at: directory)
        XCTAssertEqual(receivedURLs, [directory.standardizedFileURL])
        XCTAssertEqual(receivedApplication, application)
    }

    @MainActor
    func testFileOpensItsParentAndMissingTargetsNeverLaunch() async throws {
        let file = directory.appendingPathComponent("note.txt")
        try Data().write(to: file)
        var received: [URL] = []
        let opener = TerminalOpener(findApplication: { URL(fileURLWithPath: "/Terminal.app") }, openURLs: { urls, _ in received = urls })
        try await opener.open(at: file)
        XCTAssertEqual(received, [directory.standardizedFileURL])
        received = []
        do {
            try await opener.open(at: directory.appendingPathComponent("missing"))
            XCTFail("Missing paths must report an error")
        } catch {
            XCTAssertTrue(received.isEmpty)
        }
    }

    @MainActor
    func testEmbeddedTerminalTargetsClickedFolderWithoutNavigatingBrowser() throws {
        let workspace = WorkspaceState(initialURL: URL(fileURLWithPath: "/"))
        let tab = workspace.activeTab
        tab.isSplit = true
        tab.secondaryPane.currentURL = directory
        try workspace.openEmbeddedTerminal(at: directory, from: tab.secondaryPane)
        XCTAssertTrue(workspace.isTerminalVisible)
        XCTAssertEqual(tab.activePane, .secondary)
        XCTAssertEqual(tab.primaryPane.currentURL.path, "/")
        XCTAssertEqual(tab.secondaryPane.currentURL, directory)
        XCTAssertEqual(workspace.embeddedTerminalRequest?.directory, directory.standardizedFileURL)
        let firstRequest = workspace.embeddedTerminalRequest?.id
        try workspace.openEmbeddedTerminal(at: directory, from: tab.secondaryPane)
        XCTAssertNotEqual(workspace.embeddedTerminalRequest?.id, firstRequest)
    }

    @MainActor
    func testEmbeddedDirectoryCommandPreservesLiteralShellCharacters() throws {
        let folder = directory.appendingPathComponent("مجلد folder 'quoted' $HOME `literal`")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", PTYSession.directoryChangeCommand(to: folder) + "pwd -P"]
        let output = Pipe()
        process.standardOutput = output
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        XCTAssertEqual(process.terminationStatus, 0)
        let actual = URL(fileURLWithPath: String(decoding: data, as: UTF8.self).trimmingCharacters(in: .newlines))
        XCTAssertEqual(actual.resolvingSymlinksInPath().path, folder.resolvingSymlinksInPath().path)
    }

    @MainActor
    func testEmbeddedTerminalFileUsesParent() throws {
        let file = directory.appendingPathComponent("note.txt")
        try Data().write(to: file)
        let workspace = WorkspaceState()
        try workspace.openEmbeddedTerminal(at: file, from: workspace.activeNavigationState)
        XCTAssertEqual(workspace.embeddedTerminalRequest?.directory, directory.standardizedFileURL)
    }
    func testSSHCommandLineQuotesEveryArgument() {
        XCTAssertEqual(PTYSession.sshCommandLine(["-t", "--", "a@h", "cd '/x y'; exec $SHELL -l"]),
                       "ssh '-t' '--' 'a@h' 'cd '\\''/x y'\\''; exec $SHELL -l'")
    }

    #if Sparkle
    private let server = SFTPServer(user: "alice", host: "example.com", port: nil)

    /// T-23-19: quotes, spaces, `$` and `;` in a server path reach the remote shell as one literal word.
    func testRemoteShellCommandQuotesHostilePaths() {
        let path = "/srv/it's a $dir; rm -rf ~"
        XCTAssertEqual(SFTPService.remoteShellCommand(for: SFTPLocation(server: server, path: path)),
                       "cd '/srv/it'\\''s a $dir; rm -rf ~'; exec $SHELL -l")
        XCTAssertEqual(SFTPService.remoteShellCommand(for: SFTPLocation(server: server, path: "/srv/it's a $dir")),
                       "cd '/srv/it'\\''s a $dir'; exec $SHELL -l")
    }

    func testRemoteShellCommandForHomeHasNoCd() {
        XCTAssertEqual(SFTPService.remoteShellCommand(for: SFTPLocation(server: server, path: "")), "exec $SHELL -l")
    }

    @MainActor
    func testUseDirectoryOnSFTPURLNeedsNoLocalFile() throws {
        let command = try PTYSession().useDirectory(SFTPLocation(server: server, path: "/var/www").url)
        XCTAssertEqual(command, "cd -- '/var/www'")
    }
    #endif
}
