# Phase 23: Network Connections: SFTP - Pattern Map

**Mapped:** 2026-12-04
**Files analyzed:** 24 (12 new, 12 modified)
**Analogs found:** 21 / 24 (all analog paths are git-tracked source under `Sources/Shark` and `Tests/SharkTests`)

All new SFTP source goes under `Sources/Shark/Services/SFTP/` and is wrapped whole-file in `#if Sparkle ... #endif` (trait switch, `Package.swift:16-19`). Analog for the guard: `Sources/Shark/Services/UpdateChecker.swift:2-3,141-146`.

## File Classification

| New/Modified File | Role | Data Flow | Closest Analog | Match |
|---|---|---|---|---|
| `Services/SFTP/SFTPLocation.swift` (new) | model/utility | transform | `Services/ServerAddress.swift` | exact |
| `Services/SFTP/SSHConfigHosts.swift` (new) | utility | transform (file parse) | `Services/ServerAddress.swift` (pure parser + Failure) | role-match |
| `Services/SFTP/LsParser.swift` (new) | utility | transform | `Services/ServerAddress.swift` `parse` (pure enum, `Result`) | partial |
| `Services/SFTP/SFTPService.swift` (new) | service (actor) | request-response, process | `Services/ProcessRunner.swift` | role-match |
| `Services/SFTP/SFTPTransfers.swift` (new) | service | batch/streaming | `Services/FileCopier.swift` (`TransferControl`) + `Services/CollisionTransfer.swift` | role-match |
| `Services/SFTP/RemoteEditCache.swift` (new) | service | event-driven | `Services/FSEventsWatcher.swift` | role-match |
| `Services/SFTP/SavedServers.swift` (new) | store | CRUD | `RecentServers` in `Services/ServerAddress.swift:38-57` | exact |
| `Services/SFTP/Askpass/*` (new: classifier, IPC server, helper) | utility/service | request-response (IPC) | none for IPC; classifier = pure fn | no analog (partial) |
| `Services/SFTP/KeychainStore.swift` (new) | service | CRUD | none (no `SecItem` in repo) | no analog |
| `Views/Directory/RemoteConnectionStateView.swift` (new) | component | request-response | `DirectoryErrorStateView` in `Views/Directory/DirectoryStateViews.swift:63-` | exact |
| `Views/Navigation/ConnectToServerView.swift` (mod) | component | request-response | itself | exact |
| `Views/Sidebar/PlacesSidebarView.swift` (mod: Servers section) | component | event-driven | volume row + eject, `PlacesSidebarView.swift:276,411-414,613-619` | exact |
| `Services/FileDragSelection.swift` (mod) | utility | transform | itself, lines 10-22 | exact |
| `Views/Directory/FileDragSource.swift` (mod: NSFilePromiseProvider) | component (AppKit bridge) | event-driven | itself | exact |
| `State/NavigationState.swift` (mod: remote mode + `readDirectory` branch) | state | request-response | `showsAirDrop`/`showsRecents` modes, lines 245-305, 355-382 | exact |
| `State/WorkspaceSnapshot.swift` (mod: remote pane snapshot) | model | CRUD | itself, lines 3-13 and `PaneSnapshot` | exact |
| `Services/ProcessRunner.swift` (mod: env + stdin) | utility | request-response | itself | exact |
| `Services/CollisionTransfer.swift` (mod/parallel remote path) | service | CRUD | itself, lines 20-38, 105-135 | exact |
| `Terminal/TerminalOpener.swift` / `PTYSession.swift` (mod) | service | request-response | `TerminalOpener.directory(for:)` | role-match |
| `SharkApp.swift` (mod: Launcher `@main`, `applicationShouldTerminate`, `open urls`) | config/lifecycle | event-driven | `SharkApp.swift:88-117` | exact |
| `Views/Directory/DirectoryView.swift` (mod: `isRemote` gating, watcher skip) | component | event-driven | itself (not re-read; planner re-open lines 270, 521-806) | exact |
| `Tests/SharkTests/{LsParser,SFTPLocation,SSHConfigHosts,EditConflict,AskpassClassifier}Tests.swift` (new) | test | transform | `Tests/SharkTests/ServerAddressTests.swift` (XCTest) | exact |
| `Tests/SharkTests/SFTPIntegrationTests.swift` + `ThrowawaySSHD` fixture (new) | test | process | `Tests/SharkTests/ProcessRunnerTests.swift` | role-match |
| `Tests/SharkTests/FileDragSelectionTests.swift` (mod) | test | transform | itself (swift-testing) | exact |

Test framework note: both exist. Pure-logic and process tests use XCTest (`ServerAddressTests`, `ProcessRunnerTests`, `NavigationStateTests`); `FileDragSelectionTests` uses swift-testing (`import Testing`, `@Test`, `#expect`). Extend whichever the neighbour uses.

## Pattern Assignments

### `Services/SFTP/SFTPLocation.swift`, `SSHConfigHosts.swift`, `LsParser.swift` (pure parsers)

**Analog:** `Sources/Shark/Services/ServerAddress.swift`

Pure `enum` namespace, `Failure: Error, Equatable` with localized `message`, `Result` return, no I/O (lines 5-35):
```swift
enum ServerAddress {
    static let schemes = ["smb", "afp", "nfs"]
    enum Failure: Error, Equatable {
        case empty, unsupportedScheme, missingHost
        var message: String {
            switch self {
            case .empty: L10n.text("Enter a server address, such as smb://server/share.")
            ...
    static func parse(_ input: String) -> Result<URL, Failure> {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { return .failure(.empty) }
        guard let url = URL(string: text), let scheme = url.scheme?.lowercased(), schemes.contains(scheme) else {
```
Credential strip via `URLComponents` (lines 30-35); reuse it for SFTP (`parts.user`/`parts.password`), and for the "password in address is dropped" rule in UI-SPEC 1:
```swift
static func withoutCredentials(_ url: URL) -> URL {
    guard var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return url }
    parts.user = nil; parts.password = nil
    return parts.url ?? url
}
```
Extend `ServerAddress.schemes`/`parse` (or add `SFTPLocation.parse`) so `sftp://`, `user@host`, bare alias are accepted under `#if Sparkle`; keep smb/afp/nfs result unchanged (ServerAddressTests asserts it). `SFTPLocation` must be a value type (user, host, port, path) with `URLComponents`-built canonical URL; never compare raw URLs (RESEARCH Pitfall 6).

**Test analog:** `Tests/SharkTests/ServerAddressTests.swift:5-14` (one XCTest method asserting `.success`/`.failure(.case)` with `mapError { $0 }`).

---

### `Services/SFTP/SavedServers.swift` (store, CRUD)

**Analog:** `RecentServers`, `Services/ServerAddress.swift:38-57`
```swift
enum RecentServers {
    static let key = "recentServers"
    static let limit = 10
    static var all: [String] { UserDefaults.standard.stringArray(forKey: key) ?? [] }
    static func remember(_ url: URL, in defaults: UserDefaults = .standard) {
        let text = ServerAddress.withoutCredentials(url).absoluteString
        var list = (defaults.stringArray(forKey: key) ?? []).filter { $0 != text }
        list.insert(text, at: 0)
        defaults.set(Array(list.prefix(limit)), forKey: key)
    }
```
Copy: injectable `defaults:` parameter, credential stripping before storing, dedupe-newest-first. Note UI-SPEC says the Servers sidebar shows all saved servers; the `limit = 10` cap should not apply to Servers (planner decision). Test pattern: `ServerAddressTests.testRecentsDropCredentialsDedupeAndCap` (lines 16-25) using `UserDefaults(suiteName: "server-\(UUID().uuidString)")`.

---

### `Services/SFTP/SFTPService.swift` (actor, process runner)

**Analog:** `Sources/Shark/Services/ProcessRunner.swift` (lines 5-41). Extend it with `environment: [String:String]? = nil` and `standardInput: FileHandle?/Pipe` (default nil, as RESEARCH says); do not write a second Process wrapper.
```swift
static func run(_ executable: String, _ arguments: [String],
                standardOutput: FileHandle? = nil, standardError: FileHandle? = nil) async throws -> Int32 {
    try Task.checkCancellation()
    let process = Process()
    process.executableURL = URL(fileURLWithPath: executable)
    process.arguments = arguments
    if let standardOutput { process.standardOutput = standardOutput }
    ...
    let runningPID = OSAllocatedUnfairLock<pid_t>(initialState: 0)
    let status: Int32 = try await withTaskCancellationHandler { ... } onCancel: {
        runningPID.withLock { pid in if pid > 0 { kill(pid, SIGTERM) } }
    }
```
Copy: cancellation kills the child (needed for transfer Cancel and the 5-prompt cap). Capture output by passing a `Pipe().fileHandleForWriting` for `standardOutput` and reading the read end concurrently (avoid pipe-buffer deadlock on large `ls -la`). Test pattern: `Tests/SharkTests/ProcessRunnerTests.swift:5-20` (exit status; cancel kills `sleep 30` in <10 s).

Required child env for every sftp call: `LC_ALL=en_US.UTF-8`. Executables are absolute (`/usr/bin/ssh`, `/usr/bin/sftp`).

---

### `Services/SFTP/SFTPTransfers.swift` (queue 2/server, progress)

**Analogs:** `Services/FileCopier.swift:5-47` (`TransferControl`) and `Services/CollisionTransfer.swift`.

`TransferControl` (progress, cancel, no remote pause) is the object the Transfers popover already renders; build one per remote op and feed `addTotal/addDone/setCurrent`:
```swift
public final class TransferControl: @unchecked Sendable {
    public init(title: String) { self.title = title }
    public func addTotal(_ bytes: Int64) ...   public func addDone(_ bytes: Int64) ...
    public func cancel() ...   public var isCancelled: Bool
```
`CollisionPrompt` / handler to reuse unchanged (`CollisionTransfer.swift:29-38`):
```swift
public struct CollisionPrompt: Identifiable, Sendable {
    public let incoming: FileItem
    public let existing: FileItem
    public let purpose: TransferPurpose
    public let canMerge: Bool
    public let mayRepeat: Bool
}
public typealias CollisionHandler = @Sendable (CollisionPrompt) async -> (choice: CollisionChoice, applyToAll: Bool)
```
Remote transfer entry mirrors `transfer(items:to:mode:name:purpose:resolve:control:) async -> TransferResult` (`CollisionTransfer.swift:112-114`): same signature, result type and `Task.detached(priority: .utility) { control.addTotal(...) }` measure-beside-the-copy trick (line ~123). Remote path: no Trash for Replace (permanent after prompt), and `NavigationState.askCollision`/`answerCollision` (see `NavigationStateTests.swift:12-25`) are the sheet driver. Pause button is absent for remote (UI-SPEC 9), so do not call `setPaused`.

---

### `Services/SFTP/RemoteEditCache.swift` (watcher, conflict decision)

**Analog:** `Services/FSEventsWatcher.swift` (94 lines). Per-file cache **folder** watched; its handler already filters to the folder and direct children (lines 30-39):
```swift
let normalized = (changed as NSString).standardizingPath
if mustRescan || normalized == target.path
    || (normalized as NSString).deletingLastPathComponent == target.path {
    target.onChange()
    return
}
```
Reuse `FSEventsWatcher` as is (do not write a new watcher); debounce ~400 ms in the caller and re-stat the tracked file name (atomic-rename saves). Conflict decision must be a pure `static func` over `(recordedMinuteMTime, recordedSize, currentMinuteMTime, currentSize)` so `EditConflictTests` stays unit-level.

---

### `Views/Directory/RemoteConnectionStateView.swift` (state views)

**Analog:** `DirectoryErrorStateView`, `Views/Directory/DirectoryStateViews.swift:63-` (callbacks as `let` closures, `VStack(spacing: 12)`, symbol + 16 semibold title + body + buttons):
```swift
public struct DirectoryErrorStateView: View {
    let errorMessage: String
    let onRetry: () -> Void
    let onGoHome: () -> Void
    ...
    public var body: some View {
        VStack(spacing: 12) {
            Image(systemName: isPermissionError ? "lock.shield.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 46, weight: .light))
                .foregroundColor(isPermissionError ? .orange : .red.opacity(0.85))
```
UI-SPEC overrides: 44 pt symbol at 0.6 opacity, 15 pt semibold title (matches `DirectoryEmptyStateView`, same file), `.controlSize(.small)` buttons, `.accessibilityElement(children: .combine)`. Use `DirectoryEmptyStateView` unchanged for the Empty state. Do not copy the lowercase-substring `isPermissionError` heuristic; drive state from a typed `RemoteFailure` enum.

---

### `Views/Navigation/ConnectToServerView.swift` (modify)

**Analog:** itself (56 lines). Keep the structure; change width 420 -> 480, list height 110 -> 176, add placeholder switch and "SSH Config Hosts:" section under `#if Sparkle`.
```swift
@State private var address = ""
@State private var error: String?
@State private var recents = RecentServers.all
...
private func connect() {
    switch ServerAddress.parse(address) {
    case .failure(let failure): error = failure.message
    case .success(let url):
        RecentServers.remember(url)
        NSWorkspace.shared.open(url)
        dismiss()
```
Branch in `connect()`: sftp-like addresses go to the workspace (new tab), not `NSWorkspace.shared.open`; smb/afp/nfs path stays as is. All strings via `L10n.text(...)`; row remove button pattern at lines 28-29 (`.labelStyle(.iconOnly).buttonStyle(.plain)`).

---

### `Views/Sidebar/PlacesSidebarView.swift` (Servers section)

**Analog:** volume rows with eject. Row takes `isEjectable: Bool = false` (line 276); context menu eject at 411-414; eject action with error alert at 613-619:
```swift
if isEjectable {
    Divider()
    Button(L10n.format("Eject “%@”", L10n.literal(name)), systemImage: "eject") { ejectVolume(url) }
        .disabled(VolumeEjectService.shared.ejecting.contains(url.standardizedFileURL))
}
...
navigationState.operationError = L10n.format("Could not eject “%@”: %@", L10n.literal(url.lastPathComponent), error.localizedDescription)
```
Section container: `Views/Sidebar/SidebarSectionGroup.swift` (existing header, expansion persisted). Eject state model: `Services/VolumeEjectService.swift:4-9` (`@MainActor @Observable final class`, `static let shared`, `private(set) var ejecting: Set<URL>`); mirror it as `@MainActor @Observable` `SFTPConnections.shared` exposing per-server `disconnected/connecting/connected/failed`. Servers rows accept no drops (like Recents/Network). Re-open `~411/~613/~530-545` before editing (RESEARCH marks them approximate).

---

### `Services/FileDragSelection.swift` (modify, highest-risk seam)

**Analog:** itself, line 12. Current:
```swift
let unique = urls.filter(\.isFileURL).map(\.standardizedFileURL).filter { seen.insert($0).inserted }
let selectedPaths = Set(unique.map(\.path))
```
Change to keep sftp URLs: `filter { $0.isFileURL || $0.scheme == "sftp" }` and map with `standardizedFileURL` only for file URLs (canonical form for sftp from `SFTPLocation`). The descendant-dedup loop uses `.path` and works for sftp paths as is, but must also compare host/user so two servers' `/a` do not dedupe each other: key on `(scheme/host/port, path)`. `changesNothing` (lines 26-33) uses `resolvingSymlinksInPath()` on local files: skip for sftp URLs.
Test additions in `Tests/SharkTests/FileDragSelectionTests.swift` (swift-testing style):
```swift
@Test func externalPayloadDeduplicatesAndDoesNotMoveChildrenTwice() {
    #expect(FileDragSelection.normalized([child, parent, parent, sibling]) == [parent, sibling])
}
```

---

### `State/NavigationState.swift` (remote mode, `readDirectory` seam)

**Analog:** AirDrop/Recents virtual modes (lines 245-305) and the injectable listing (lines 355-382).

Mode flags and title/symbol wiring to copy:
```swift
public private(set) var showsAirDrop = false
public var locationTitle: String? {
    if showsAirDrop { return L10n.text("AirDrop") }
    if showsRecents { return L10n.text("Recents") }
...
public var locationSymbol: String {
    if showsAirDrop { return "dot.radiowaves.left.and.right" }
```
Every mode switch resets the others (`showTag`, `showRecents`, `showAirDrop`, 250-256, 297-304, 518-532). A remote location is different from AirDrop: `currentURL` stays an sftp URL and only listing and capability gates change (`var isRemote: Bool { currentURL.scheme == "sftp" }`), so no new `shows...` flag is needed; do add remote branches wherever `currentURL.path`/`standardizedFileURL` is used (init at 361-365 does `initial.standardizedFileURL`, `pathInputText = currentURL.path`).

Listing seam (production init wraps `fileSystemService`; test init injects):
```swift
@ObservationIgnored private let readDirectory: @Sendable (URL, Bool, @escaping @Sendable ([FileItem], Int) async -> Void) async throws -> [FileItem]
...
self.readDirectory = { url, hidden, onBatch in
    try await fileSystemService.contentsOfDirectory(at: url, showHidden: hidden, onBatch: onBatch)
}
```
Dispatch on `url.scheme == "sftp"` inside this closure to `SFTPService`; unit-test via the second `init(initialURL:readDirectory:)` (line 376).

---

### `State/WorkspaceSnapshot.swift` (session restore)

**Analog/bug site:** lines 3-13 `existingAncestor` (falls back to home for any non-local URL). `PaneSnapshot` (lines 15-45) stores `url: URL` and `bookmarkData`; sftp URLs round-trip through `Codable` URL fine, so add an early return in the restore path (`if url.scheme == "sftp" { return url }` before `existingAncestor`) rather than altering that function's local contract; restore must not connect (UI-SPEC: connect lazily when the tab is first shown). Test analog: `Tests/SharkTests/SessionStoreTests.swift`.

---

### `Terminal/TerminalOpener.swift` / `PTYSession.swift` (Open in Terminal, remote)

**Analog:** `TerminalOpener.directory(for:)` lines 28-35 rejects non-file URLs via `throw CocoaError(.fileReadUnsupportedScheme)`; add a remote branch before it in the caller that starts `PTYSession` with `ssh -t host 'cd <path>; exec $SHELL -l'` and the master's `ControlPath`. Host is an argv element, never via a shell; path through one tested `shellQuote`; reject hosts starting with `-`. Test analog: `Tests/SharkTests/TerminalOpeningTests.swift`.

---

### `SharkApp.swift` (Launcher, quit warning, open URLs)

**Analog:** itself. `@main struct SharkApp: App` at line 116; delegate methods 88-110:
```swift
func applicationWillTerminate(_ notification: Notification) {
    sessionStore?.saveNow(workspace)
    NameIndex.shared.stop()
}
func application(_ application: NSApplication, open urls: [URL]) {
    for url in urls where url.isFileURL { ... }
    let rejected = workspace.reveal(workspace.openExternalFolders(urls))
```
Add `applicationShouldTerminate` (none exists today; grep found none) returning `.terminateCancel`/`.terminateNow` via the Quit-with-unsent-changes alert; clear the edit cache only after the user decides. For the askpass `Launcher`: remove `@main` from `SharkApp` and add `@main enum Launcher { static func main() { if env marker { runAskpass(); exit(...) }; SharkApp.main() } }` (RESEARCH A5: unverified; fallback is a second executable in `Contents/MacOS`). `scripts/package.sh` changes only if a second executable is needed.

---

### `Services/ProcessRunner.swift`: see SFTPService. `Services/CollisionTransfer.swift`: see SFTPTransfers.

## Shared Patterns

### Compile-out guard
**Source:** `Sources/Shark/Services/UpdateChecker.swift:2-3,141-146`
**Apply to:** every new SFTP file, the Servers sidebar section, Connect to Server extras, Launcher branch.
```swift
#if Sparkle
import Sparkle
#endif
...
#if Sparkle
private static let sparkle = SPUStandardUpdaterController(...)
#endif
```
Verification gate: `swift build --disable-default-traits`.

### Localization
**Source:** `ConnectToServerView.swift` (`L10n.text("...")`, `L10n.format("Eject “%@”", L10n.literal(name))`).
**Apply to:** all UI strings; English text is the key; add to all 8 `Localizable.strings` (+ stringsdict for plurals). Test analog: `Tests/SharkTests/LocalizationTests.swift`.

### Observable singletons on the main actor
**Source:** `Services/VolumeEjectService.swift:4-9`
**Apply to:** connection status store, edit-cache pending-upload counter.
```swift
@MainActor
@Observable
final class VolumeEjectService { static let shared = VolumeEjectService() ... }
```

### Credentials never persisted
**Source:** `ServerAddress.withoutCredentials` (`ServerAddress.swift:30-35`), asserted by `ServerAddressTests.testRecentsDropCredentialsDedupeAndCap`.
**Apply to:** SavedServers, session snapshot, logs. Keychain only when the user ticks Remember.

### Error presentation
**Source:** `navigationState.operationError = L10n.format(...)` (`PlacesSidebarView.swift:619`) for transient failures; `DirectoryErrorStateView` for pane-level failure. Transfer failures use the existing operation-error alert with plain reasons, never raw ssh text.

## No Analog Found

| File | Role | Data Flow | Reason |
|---|---|---|---|
| `Services/SFTP/Askpass/AskpassServer.swift` (Unix-socket IPC) | service | request-response IPC | No socket/IPC code in repo; use RESEARCH Pattern 3 and the classifier snippet |
| `Services/SFTP/Askpass/AskpassClassifier.swift` | utility | transform | New, but pure; model after `ServerAddress.parse` and copy RESEARCH "Askpass classifier" code |
| `Services/SFTP/KeychainStore.swift` | service | CRUD | `grep SecItem` finds nothing in `Sources/Shark`; use Security.framework `SecItemAdd/CopyMatching/Delete` (generic password, per-server account) |
| `Tests/.../ThrowawaySSHD` fixture | test support | process | No sshd/process-fixture precedent; use RESEARCH "Throwaway sshd (verified recipe)", skip with `XCTSkip` when `/usr/sbin/sshd` missing, always `-F /dev/null -o IdentitiesOnly=yes -o UserKnownHostsFile=<tmp>` |
| `NSFilePromiseProvider` drag-out | component | event-driven | `Views/Directory/FileDragSource.swift` is file-URL pasteboard based; no promise precedent (RESEARCH A6) |

## Metadata

**Analog search scope:** `Sources/Shark/{Services,State,Views,Terminal}`, `Tests/SharkTests`, `Package.swift`
**Files read for excerpts:** ProcessRunner, FileDragSelection, ServerAddress, ConnectToServerView, VolumeEjectService, WorkspaceSnapshot, FSEventsWatcher, CollisionTransfer, FileCopier, NavigationState (244-305, 340-382), DirectoryStateViews, SharkApp (88-125), PlacesSidebarView (400-420), TerminalOpener, UpdateChecker, ServerAddressTests, ProcessRunnerTests, FileDragSelectionTests, NavigationStateTests
**Not read (planner re-opens before editing):** `DirectoryView.swift` context menu/watcher, `FileDragSource.swift`, `QuickLookCoordinator.swift`, `FileClipboardService.swift`, `PTYSession.swift`, `BreadcrumbBarView.swift`
**Pattern extraction date:** 2026-12-04
