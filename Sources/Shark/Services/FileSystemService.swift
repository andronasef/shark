import Foundation
import UniformTypeIdentifiers

public actor FileSystemService {
    public static let shared = FileSystemService()

    private let fileManager = FileManager.default

    public init() {}

    private nonisolated static let resourceKeys: Set<URLResourceKey> = [
        .nameKey,
        .isDirectoryKey,
        .isPackageKey,
        .isHiddenKey,
        .isSymbolicLinkKey,
        .isAliasFileKey,
        .isExecutableKey,
        .fileSizeKey,
        .contentModificationDateKey,
        .creationDateKey,
        .localizedTypeDescriptionKey
    ]

    /// Reads directory contents with pre-fetched resource keys.
    /// Nonisolated, so listings run in parallel: one slow network folder doesn't stall other panes.
    /// Stops early when the calling task is cancelled (the user navigated away).
    /// `onBatch` gets the items read so far and the total while a large folder is still loading.
    @concurrent public nonisolated func contentsOfDirectory(
        at url: URL, showHidden: Bool = false,
        onBatch: (@Sendable ([FileItem], Int) async -> Void)? = nil
    ) async throws -> [FileItem] {
        let normalizedURL = url.standardizedFileURL.resolvingSymlinksInPath()
        let fileManager = FileManager.default

        let listing = {
            try fileManager.contentsOfDirectory(
                at: normalizedURL,
                includingPropertiesForKeys: Array(Self.resourceKeys),
                options: showHidden ? [] : [.skipsHiddenFiles]
            )
        }
        let contents: [URL]
        #if Sparkle
        do {
            contents = try listing()
        } catch where TrashLocation.isTrash(normalizedURL) && Self.isPermissionDenied(error) {
            // Without Full Disk Access macOS won't list the Trash, but Finder will list it for Shark.
            // Finder is slow with a large Trash, so the last listing shows while it answers.
            // Direct download only: the App Store build may not send Apple Events to Finder.
            let cached = TrashFinderListing.cachedURLs()
            if !cached.isEmpty { await onBatch?(cached.map { Self.makeItem($0) }, cached.count) }
            guard let viaFinder = await TrashFinderListing.itemURLs() else { throw error }
            try Task.checkCancellation()
            contents = viaFinder
        }
        #else
        contents = try listing()
        #endif

        var items: [FileItem] = []
        items.reserveCapacity(contents.count)

        // Batches at 1000, 2000, 4000…: every batch re-sorts and redraws everything read so far,
        // so doubling keeps the total work linear (a batch per 1000 froze a 50k folder for 20 s).
        let checkCloud = Self.mayHoldCloudItems(normalizedURL)
        var nextBatch = 1000
        for (index, fileURL) in contents.enumerated() {
            if index % 1000 == 0 { try Task.checkCancellation() }
            if index == nextBatch {
                nextBatch *= 2
                await onBatch?(items, contents.count)
            }
            items.append(Self.makeItem(fileURL, checkCloud: checkCloud))
        }

        return items
    }

    /// True when macOS refused to read a folder (privacy protection or file permissions).
    nonisolated static func isPermissionDenied(_ error: Error) -> Bool {
        let ns = error as NSError
        let underlying = ns.userInfo[NSUnderlyingErrorKey] as? NSError
        return ns.code == NSFileReadNoPermissionError
            || [ns, underlying].contains { error in
                guard let error else { return false }
                return error.domain == NSPOSIXErrorDomain && [EPERM, EACCES].contains(Int32(error.code))
            }
    }

    /// Whether a folder's children can be iCloud or File Provider items. Asking per file costs about
    /// 56 µs each (a 50k folder spent 2.8 s on it), so a plain local folder skips the question.
    nonisolated static func mayHoldCloudItems(_ folder: URL) -> Bool {
        if (try? folder.resourceValues(forKeys: [.isUbiquitousItemKey]))?.isUbiquitousItem == true { return true }
        let library = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library").path
        let path = folder.path
        return path.hasPrefix(library + "/Mobile Documents") || path.hasPrefix(library + "/CloudStorage")
    }

    /// When the folder's custom icon last changed, nil when it has none. A `.folder-icon.png` inside the
    /// folder wins (it travels with Git and sync, like Windows' desktop.ini); otherwise the icon Finder and
    /// `NSWorkspace.setIcon` keep in the resource fork of an `Icon\r` file, whose rewrite moves its ctime, not its mtime.
    nonisolated static func customIconDate(_ folder: URL) -> Date? {
        for name in [FolderIconService.hiddenIconName, "Icon\r"] {
            var info = stat()
            if lstat(folder.path + "/" + name, &info) == 0 {
                return Date(timeIntervalSince1970: TimeInterval(info.st_ctimespec.tv_sec) + TimeInterval(info.st_ctimespec.tv_nsec) / 1e9)
            }
        }
        return nil
    }

    /// One listing row for `fileURL`; also used for search results.
    nonisolated static func makeItem(_ fileURL: URL, checkCloud: Bool = true) -> FileItem {
        do {
            let resourceValues = try fileURL.resourceValues(forKeys: Self.resourceKeys)
            let isDirectory = resourceValues.isDirectory ?? false
            // One lstat for the mode bits; attributesOfItem built a dictionary and looked up
            // owner and group names per item, which nothing in the listing shows.
            var permissions = 0o644
            var info = stat()
            if lstat(fileURL.path, &info) == 0 { permissions = Int(info.st_mode & 0o7777) }
            let cloud = checkCloud ? CloudState.read(fileURL) : (state: CloudState.notCloud, isShared: false)
            return FileItem(
                url: fileURL,
                name: resourceValues.name ?? fileURL.lastPathComponent,
                isDirectory: isDirectory,
                isPackage: resourceValues.isPackage ?? false,
                isHidden: resourceValues.isHidden ?? false,
                isSymlink: resourceValues.isSymbolicLink ?? false,
                isAlias: resourceValues.isAliasFile ?? false,
                isExecutable: resourceValues.isExecutable ?? false,
                fileSize: Int64(resourceValues.fileSize ?? 0),
                dateModified: resourceValues.contentModificationDate ?? .distantPast,
                dateCreated: resourceValues.creationDate ?? .distantPast,
                kindDescription: resourceValues.localizedTypeDescription ?? (isDirectory ? L10n.text("Folder") : L10n.text("File")),
                posixPermissions: permissions,
                cloudState: cloud.state,
                isCloudShared: cloud.isShared,
                tags: TagStore.read(fileURL),
                customIconDate: isDirectory ? Self.customIconDate(fileURL) : nil
            )
        } catch {
            return FileItem(
                url: fileURL,
                name: fileURL.lastPathComponent,
                isDirectory: (try? fileURL.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            )
        }
    }

    /// Returns standard macOS Places for sidebar navigation.
    public func standardPlaces() -> [SidebarItem] {
        var places: [SidebarItem] = []

        // Home
        let homeURL = fileManager.homeDirectoryForCurrentUser
        places.append(SidebarItem(
            name: L10n.text("Home"),
            url: homeURL,
            iconName: "house",
            section: .places
        ))

        // Desktop
        if let desktopURL = fileManager.urls(for: .desktopDirectory, in: .userDomainMask).first {
            places.append(SidebarItem(
                name: L10n.text("Desktop"),
                url: desktopURL,
                iconName: "macwindow",
                section: .places
            ))
        }

        // Documents
        if let docsURL = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first {
            places.append(SidebarItem(
                name: L10n.text("Documents"),
                url: docsURL,
                iconName: "doc",
                section: .places
            ))
        }

        // Downloads
        if let downURL = fileManager.urls(for: .downloadsDirectory, in: .userDomainMask).first {
            places.append(SidebarItem(
                name: L10n.text("Downloads"),
                url: downURL,
                iconName: "arrow.down.circle",
                section: .places
            ))
        }

        // Applications
        if let appURL = fileManager.urls(for: .applicationDirectory, in: .localDomainMask).first {
            places.append(SidebarItem(
                name: L10n.text("Applications"),
                url: appURL,
                iconName: "app.badge",
                section: .places
            ))
        }

        return places
    }

    /// Returns mounted filesystem volumes.
    public func mountedVolumes() -> [SidebarItem] {
        var volumeItems: [SidebarItem] = []

        let volumeKeys: [URLResourceKey] = [.volumeLocalizedNameKey, .isVolumeKey, .volumeIsRemovableKey, .volumeIsEjectableKey, .volumeIsInternalKey, .volumeIsLocalKey]
        if let volumeURLs = fileManager.mountedVolumeURLs(includingResourceValuesForKeys: volumeKeys, options: [.skipHiddenVolumes]) {
            for vURL in volumeURLs {
                let name = (try? vURL.resourceValues(forKeys: [.volumeLocalizedNameKey]).volumeLocalizedName) ?? vURL.lastPathComponent
                let values = try? vURL.resourceValues(forKeys: Set(volumeKeys))
                let isRemovable = values?.volumeIsRemovable ?? false
                let isEjectable = VolumeEjectService.canEject(vURL, isEjectable: values?.volumeIsEjectable ?? false,
                    isRemovable: isRemovable, isInternal: values?.volumeIsInternal, isLocal: values?.volumeIsLocal)
                let icon = isRemovable ? "externaldrive" : "internaldrive"
                
                volumeItems.append(SidebarItem(
                    id: vURL.path,
                    name: name.isEmpty ? vURL.lastPathComponent : name,
                    url: vURL,
                    iconName: icon,
                    section: .volumes,
                    isRemovable: isRemovable,
                    isEjectable: isEjectable
                ))
            }
        }

        // Fallback root volume if mountedVolumes list was empty
        if volumeItems.isEmpty {
            volumeItems.append(SidebarItem(
                id: "/",
                name: "Macintosh HD",
                url: URL(fileURLWithPath: "/"),
                iconName: "internaldrive",
                section: .volumes
            ))
        }

        return volumeItems
    }

    /// Resolves user input paths (including ~ expansion and absolute paths).
    nonisolated public func resolvePath(_ rawPath: String) -> URL? {
        let trimmed = rawPath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let expanded: String
        if trimmed == "~" {
            expanded = FileManager.default.homeDirectoryForCurrentUser.path
        } else if trimmed.hasPrefix("~/") {
            let home = FileManager.default.homeDirectoryForCurrentUser.path
            expanded = home + String(trimmed.dropFirst())
        } else {
            expanded = trimmed
        }

        let url = URL(fileURLWithPath: expanded).standardizedFileURL
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) {
            return url
        }
        return nil
    }

    /// Returns parent directory if not already root.
    nonisolated public func parentDirectory(of url: URL) -> URL? {
        let standardized = url.standardizedFileURL
        guard standardized.path != "/" else { return nil }
        let parent = standardized.deletingLastPathComponent().standardizedFileURL
        if parent.path == standardized.path || parent.path == "/.." {
            return nil
        }
        return parent
    }
}
