import SwiftUI

struct FilesView: View {
    @State private var files: [URL] = []

    var body: some View {
        NavigationStack {
            List {
                if files.isEmpty {
                    Text("No recordings yet.").foregroundStyle(.secondary)
                }
                ForEach(files, id: \.self) { url in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(url.lastPathComponent).font(.footnote).monospaced()
                            Text(sizeString(url)).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        ShareLink(item: url) { Image(systemName: "square.and.arrow.up") }
                    }
                }
                .onDelete { idx in
                    idx.map { files[$0] }.forEach { try? FileManager.default.removeItem(at: $0) }
                    reload()
                }
            }
            .navigationTitle("Files")
            .toolbar { Button("Refresh", action: reload) }
            .onAppear(perform: reload)
            .refreshable { reload() }
        }
    }

    private func reload() {
        let keys: [URLResourceKey] = [.contentModificationDateKey, .fileSizeKey]
        let urls = (try? FileManager.default.contentsOfDirectory(
            at: FileStore.documents, includingPropertiesForKeys: keys)) ?? []
        files = urls
            .filter { $0.pathExtension == "csv" }
            .sorted { modDate($0) > modDate($1) }
    }

    private func modDate(_ url: URL) -> Date {
        (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
    }

    private func sizeString(_ url: URL) -> String {
        let bytes = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        return ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
    }
}
