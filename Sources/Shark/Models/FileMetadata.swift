import Foundation
import UniformTypeIdentifiers

public struct FileMetadata: Sendable, Identifiable {
    public var id: URL { url }
    public let url: URL
    public let name: String
    public let fileSize: Int64
    public let formattedSize: String
    public let isDirectory: Bool
    public let kindDescription: String
    public let contentTypeIdentifier: String
    public let dateCreated: Date?
    public let dateModified: Date?
    public let dateAccessed: Date?
    public let posixPermissions: mode_t
    public let symbolicPermissions: String
    public let octalPermissions: String
    public let ownerName: String
    public let groupName: String
    public let imageDimensions: CGSize?
    public var sha256Hash: String?

    public init(
        url: URL,
        name: String,
        fileSize: Int64,
        formattedSize: String,
        isDirectory: Bool,
        kindDescription: String,
        contentTypeIdentifier: String,
        dateCreated: Date?,
        dateModified: Date?,
        dateAccessed: Date?,
        posixPermissions: mode_t,
        symbolicPermissions: String,
        octalPermissions: String,
        ownerName: String,
        groupName: String,
        imageDimensions: CGSize?,
        sha256Hash: String? = nil
    ) {
        self.url = url
        self.name = name
        self.fileSize = fileSize
        self.formattedSize = formattedSize
        self.isDirectory = isDirectory
        self.kindDescription = kindDescription
        self.contentTypeIdentifier = contentTypeIdentifier
        self.dateCreated = dateCreated
        self.dateModified = dateModified
        self.dateAccessed = dateAccessed
        self.posixPermissions = posixPermissions
        self.symbolicPermissions = symbolicPermissions
        self.octalPermissions = octalPermissions
        self.ownerName = ownerName
        self.groupName = groupName
        self.imageDimensions = imageDimensions
        self.sha256Hash = sha256Hash
    }

    /// What the Inspector shows for an item listed from a server: only what the listing carries, with no
    /// file system access. Creation and access times are not listed, so they stay nil.
    public init(remote item: FileItem) {
        let mode = mode_t(item.posixPermissions & 0o7777)
        let utType = UTType(filenameExtension: (item.name as NSString).pathExtension)
        self.init(
            url: item.url,
            name: item.name,
            fileSize: item.isDirectory ? 0 : item.fileSize,
            formattedSize: ByteCountFormatter.string(fromByteCount: item.isDirectory ? 0 : item.fileSize, countStyle: .file),
            isDirectory: item.isDirectory,
            kindDescription: item.isDirectory ? "Folder" : (utType?.localizedDescription ?? "Document"),
            contentTypeIdentifier: item.isDirectory ? UTType.folder.identifier : (utType?.identifier ?? UTType.data.identifier),
            dateCreated: nil,
            dateModified: item.dateModified,
            dateAccessed: nil,
            posixPermissions: mode,
            symbolicPermissions: MetadataExtractor.symbolicPermissions(mode: mode, isDir: item.isDirectory),
            octalPermissions: String(format: "%04o", mode & 0o777),
            ownerName: item.ownerName,
            groupName: item.groupName,
            imageDimensions: nil
        )
    }
}
