import SwiftUI

/// Compress…: name, format, compression level, an optional password, and what to leave out.
/// Format, level and the leave-out choice are remembered for next time; the password never is.
struct CompressSheet: View {
    let urls: [URL]
    let onCompress: (CompressionOptions) -> Void
    @Environment(\.dismiss) private var dismiss

    @AppStorage("compressFormat") private var format: ArchiveFormat = .zip
    @AppStorage("compressLevel") private var level: CompressionLevel = .normal
    @AppStorage("compressExcludeMacFiles") private var excludeMacFiles = true
    @State private var name: String
    @State private var password = ""
    @State private var separate = false

    init(urls: [URL], onCompress: @escaping (CompressionOptions) -> Void) {
        self.urls = urls
        self.onCompress = onCompress
        _name = State(initialValue: ArchiveCompressor.defaultName(for: urls))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(systemName: "archivebox.fill")
                    .font(.system(size: 28))
                    .foregroundStyle(Color.accentColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text(L10n.text("Compress")).font(.headline)
                    Text(urls.count == 1 ? urls[0].lastPathComponent : L10n.format("%d items", urls.count))
                        .font(.subheadline).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                }
            }

            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 10, verticalSpacing: 12) {
                if !separate {
                    GridRow {
                        label("Name:")
                        HStack(spacing: 4) {
                            TextField("", text: $name).textFieldStyle(.roundedBorder)
                            Text("." + format.fileExtension).foregroundStyle(.secondary)
                        }
                        .frame(width: 300)
                    }
                }
                GridRow {
                    label("Format:")
                    Picker("", selection: $format) {
                        ForEach(ArchiveFormat.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented).labelsHidden().fixedSize()
                }
                GridRow {
                    label("Compression:")
                    Picker("", selection: $level) {
                        ForEach(CompressionLevel.allCases) { Text(L10n.text($0.title)).tag($0) }
                    }
                    .labelsHidden().fixedSize()
                }
                GridRow {
                    label("Password:")
                    VStack(alignment: .leading, spacing: 4) {
                        SecureField(L10n.text("Optional"), text: $password)
                            .textFieldStyle(.roundedBorder)
                            .disabled(!format.supportsPassword)
                        Text(format.supportsPassword
                             ? L10n.text("AES-256. Mac’s Archive Utility can’t open it; Shark, Keka, 7-Zip and WinRAR can.")
                             : L10n.text("Only ZIP archives can have a password."))
                            .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                GridRow {
                    Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
                    VStack(alignment: .leading, spacing: 6) {
                        if urls.count > 1 {
                            Toggle(L10n.text("One archive per item"), isOn: $separate)
                        }
                        Toggle(L10n.text("Leave out Mac-only files (.DS_Store, ._ files)"), isOn: $excludeMacFiles)
                    }
                    .fixedSize()
                }
            }

            HStack {
                Spacer()
                Button(L10n.text("Cancel")) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(L10n.text("Compress")) { compress() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 460)
    }

    private func label(_ key: String) -> some View {
        Text(L10n.text(key)).gridColumnAlignment(.trailing)
    }

    private func compress() {
        var options = CompressionOptions(name: name)
        options.format = format
        options.level = level
        options.password = format.supportsPassword ? password : ""
        options.separate = separate
        options.excludeMacFiles = excludeMacFiles
        dismiss()
        onCompress(options)
    }
}
