import Foundation

/// The Tree view's rows: the folder's items with the children of every open folder right below it,
/// one level deeper. Pure, so the order can be tested without a file system.
enum TreeRows {
    struct Row: Equatable {
        let item: FileItem
        let depth: Int
    }

    /// `sort` orders one folder's children the way the pane sorts its own items.
    static func flatten(
        _ top: [FileItem],
        children: [URL: [FileItem]],
        expanded: Set<URL>,
        sort: ([FileItem]) -> [FileItem]
    ) -> [Row] {
        var rows: [Row] = []
        var visited: Set<URL> = []
        func add(_ items: [FileItem], depth: Int) {
            for item in items {
                rows.append(Row(item: item, depth: depth))
                // `visited` stops a symlink that points at its own ancestor from looping forever.
                guard expanded.contains(item.url), let kids = children[item.url],
                      visited.insert(item.url.resolvingSymlinksInPath()).inserted else { continue }
                add(sort(kids), depth: depth + 1)
            }
        }
        add(top, depth: 0)
        return rows
    }
}
