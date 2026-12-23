import Combine
import Foundation

enum ServerState: Equatable {
    case starting
    case ready(url: URL, token: String)
    case failed(String)
}

struct DownloadNotice: Identifiable, Equatable {
    let id = UUID()
    let message: String
    let fileURL: URL?
}

struct SharedFile: Identifiable {
    let id = UUID()
    let url: URL
}

@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var state: ServerState = .starting
    @Published var notice: DownloadNotice?
    @Published var sharedFile: SharedFile?

    /// Finished browser downloads land here, inside the app's Documents
    /// directory, so they are visible in the Files app under "On My iPhone".
    let filesDirectory: URL = {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return docs.appendingPathComponent("Downloads", isDirectory: true)
    }()

    private var started = false
    private var noticeWorkItem: DispatchWorkItem?

    func start(force: Bool = false) {
        if started && !force { return }
        started = true
        notice = nil
        state = .starting
        if force { ZlibIOSHost.stop() }

        do {
            let dirs = try prepareDirectories()
            let dataPath = dirs.data.path
            let serverPath = dirs.server.path
            DispatchQueue.global(qos: .userInitiated).async {
                var token: NSString?
                var errorMessage: NSString?
                let address = ZlibIOSHost.start(
                    dataDir: dataPath,
                    downloadDir: serverPath,
                    port: 18766,
                    token: &token,
                    error: &errorMessage
                )
                DispatchQueue.main.async {
                    if let address, let url = URL(string: address) {
                        self.state = .ready(url: url, token: token.map { $0 as String } ?? "")
                    } else {
                        let reason = errorMessage.map { $0 as String } ?? "未知错误"
                        self.state = .failed(reason)
                    }
                }
            }
        } catch {
            state = .failed(error.localizedDescription)
        }
    }

    private func prepareDirectories() throws -> (data: URL, server: URL) {
        let fm = FileManager.default
        guard let support = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            throw NSError(domain: "zlib", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "找不到可写的 App 数据目录",
            ])
        }
        let base = support.appendingPathComponent("zlib", isDirectory: true)
        let data = base.appendingPathComponent("data", isDirectory: true)
        let server = base.appendingPathComponent("downloads", isDirectory: true)
        for directory in [filesDirectory, base, data, server] {
            try fm.createDirectory(at: directory, withIntermediateDirectories: true, attributes: nil)
        }
        return (data, server)
    }

    func downloadFinished(_ fileURL: URL) {
        showNotice(
            "已保存到“文件”App → zlib → Downloads\n\(fileURL.lastPathComponent)",
            fileURL: fileURL
        )
    }

    func downloadFailed(_ reason: String) {
        showNotice("下载失败：\(reason)", fileURL: nil)
    }

    func dismissNotice() {
        noticeWorkItem?.cancel()
        notice = nil
    }

    private func showNotice(_ message: String, fileURL: URL?) {
        noticeWorkItem?.cancel()
        let item = DownloadNotice(message: message, fileURL: fileURL)
        notice = item
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.notice?.id == item.id else { return }
            self.notice = nil
        }
        noticeWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 7, execute: work)
    }
}
