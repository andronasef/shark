import Foundation
import Testing
@testable import Shark

struct FileDragSelectionTests {
    @Test func selectedDragCarriesWholeSelectionInVisibleOrder() {
        let a = URL(fileURLWithPath: "/tmp/صورة 'one'.jpg")
        let b = URL(fileURLWithPath: "/tmp/two.jpg")
        #expect(FileDragSelection.urls(dragged: a, selected: [a, b], ordered: [b, a]) == [b, a])
        #expect(FileDragSelection.urls(dragged: b, selected: [a], ordered: [a, b]) == [b])
    }

    @Test func externalPayloadDeduplicatesAndDoesNotMoveChildrenTwice() {
        let parent = URL(fileURLWithPath: "/tmp/album")
        let child = parent.appendingPathComponent("one.jpg")
        let sibling = URL(fileURLWithPath: "/tmp/album-other")
        #expect(FileDragSelection.normalized([child, parent, parent, sibling]) == [parent, sibling])
    }
    @Test func rootSuppressesDescendantsWithoutConfusingSiblingPrefixes() {
        let urls = ["/tmp/a", "/", "/tmp/ab"].map { URL(fileURLWithPath: $0) }
        #expect(FileDragSelection.normalized(urls) == [URL(fileURLWithPath: "/")])
    }

    @Test func largeFlatSelectionPreservesInputOrder() {
        let urls = (0..<10_000).reversed().map { URL(fileURLWithPath: "/tmp/selection/file-\($0)") }
        #expect(FileDragSelection.normalized(urls) == urls)
    }

    @Test func dropBackIntoItsOwnFolderChangesNothingUnlessCopying() {
        let folder = URL(fileURLWithPath: "/tmp/Folder")
        let file = folder.appendingPathComponent("a.txt")
        let other = URL(fileURLWithPath: "/tmp/Other")
        #expect(FileDragSelection.changesNothing([file], into: folder, copying: false))
        #expect(!FileDragSelection.changesNothing([file], into: folder, copying: true), "Option duplicates in place")
        #expect(FileDragSelection.changesNothing([other], into: other, copying: true), "A folder onto itself")
        #expect(!FileDragSelection.changesNothing([file, other.appendingPathComponent("b")], into: folder, copying: false))
        #expect(!FileDragSelection.changesNothing([file], into: other, copying: false))
        #expect(!FileDragSelection.changesNothing([], into: folder, copying: false))
    }

    // MARK: Drop mode

    @Test func macDropsMoveWithinAVolumeAndCopyAcrossVolumes() {
        let a = [URL(fileURLWithPath: "/tmp/a.txt")], dir = URL(fileURLWithPath: "/tmp/dir")
        #expect(FileDragSelection.dropMode(a, into: dir, option: false, command: false, sameVolume: { _, _ in true }) == .move)
        #expect(FileDragSelection.dropMode(a, into: dir, option: false, command: false, sameVolume: { _, _ in false }) == .copy)
        #expect(FileDragSelection.dropMode(a, into: dir, option: true, command: false, sameVolume: { _, _ in true }) == .copy)
        #expect(FileDragSelection.dropMode(a, into: dir, option: false, command: true, sameVolume: { _, _ in false }) == .move)
    }

#if Sparkle
    private func remote(_ path: String, host: String = "h") -> URL {
        SFTPLocation(server: SFTPServer(user: "u", host: host, port: nil), path: path).url
    }
    private let mac = URL(fileURLWithPath: "/tmp/a.txt")
    private let neverAsked: (URL, URL) -> Bool = { _, _ in
        Issue.record("sameVolume was asked about a server URL")
        return true
    }

    @Test func serverURLsAreKeptCanonicalisedAndDeduplicated() {
        let a = remote("/a")
        let child = remote("/a/x")
        let spelled = URL(string: "sftp://u@h:22/a/")!
        #expect(FileDragSelection.normalized([child, a, spelled]) == [a])
        #expect(FileDragSelection.normalized([remote("/a"), remote("/a", host: "other")]).count == 2)
        // The same path on another server is not a child of this one.
        #expect(FileDragSelection.normalized([remote("/a"), remote("/a/x", host: "other")]).count == 2)
        #expect(FileDragSelection.normalized([mac, remote("/a")]).count == 2)
        #expect(FileDragSelection.normalized([URL(string: "https://example.com/a")!]).isEmpty)
    }

    @Test func serverDropsCopyBetweenMacAndServerAndMoveInsideOne() {
        let dir = remote("/dir")
        #expect(FileDragSelection.dropMode([mac], into: dir, option: false, command: false, sameVolume: neverAsked) == .copy)
        #expect(FileDragSelection.dropMode([remote("/a")], into: URL(fileURLWithPath: "/tmp"), option: false, command: false, sameVolume: neverAsked) == .copy)
        #expect(FileDragSelection.dropMode([mac], into: dir, option: false, command: true, sameVolume: neverAsked) == .move)
        #expect(FileDragSelection.dropMode([remote("/a")], into: URL(fileURLWithPath: "/tmp"), option: false, command: true, sameVolume: neverAsked) == .move)
        #expect(FileDragSelection.dropMode([remote("/a")], into: dir, option: false, command: false, sameVolume: neverAsked) == .move)
        #expect(FileDragSelection.dropMode([remote("/a")], into: dir, option: true, command: false, sameVolume: neverAsked) == .copy)
        #expect(FileDragSelection.dropMode([remote("/a")], into: remote("/dir", host: "other"), option: false, command: false, sameVolume: neverAsked) == .copy)
        #expect(FileDragSelection.dropMode([remote("/a")], into: remote("/dir", host: "other"), option: false, command: true, sameVolume: neverAsked) == .move)
    }

    @Test func serverDropBackIntoItsFolderChangesNothingWithoutResolvingSymlinks() {
        let folder = remote("/a")
        #expect(FileDragSelection.changesNothing([remote("/a/x")], into: folder, copying: false))
        #expect(!FileDragSelection.changesNothing([remote("/a/x")], into: folder, copying: true))
        #expect(FileDragSelection.changesNothing([folder], into: folder, copying: true))
        #expect(!FileDragSelection.changesNothing([remote("/a/x")], into: remote("/a", host: "other"), copying: false))
        #expect(!FileDragSelection.changesNothing([remote("/b/x")], into: folder, copying: false))
        #expect(!FileDragSelection.changesNothing([mac], into: folder, copying: false))
        #expect(!FileDragSelection.changesNothing([remote("/tmp/a.txt")], into: URL(fileURLWithPath: "/tmp"), copying: false))
    }

    @Test func aServerFolderCannotBeDroppedIntoItself() {
        #expect(FileDragSelection.dropsIntoItself([remote("/a")], into: remote("/a/b")))
        #expect(FileDragSelection.dropsIntoItself([remote("/a")], into: remote("/a")))
        #expect(!FileDragSelection.dropsIntoItself([remote("/a")], into: remote("/ab")))
        #expect(!FileDragSelection.dropsIntoItself([remote("/a")], into: remote("/a/b", host: "other")))
        #expect(!FileDragSelection.dropsIntoItself([mac], into: remote("/a/b")))
    }
#endif
}
