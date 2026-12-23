import SwiftUI
import UIKit

struct RootView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        ZStack(alignment: .bottom) {
            Color(UIColor.systemBackground)
                .ignoresSafeArea()

            switch model.state {
            case .starting:
                LaunchView()
            case let .ready(url, token):
                ZlibWebView(
                    url: url,
                    setupToken: token,
                    downloadsDirectory: model.filesDirectory,
                    onDownloadFinished: { model.downloadFinished($0) },
                    onDownloadFailed: { model.downloadFailed($0) }
                )
            case let .failed(message):
                FailureView(message: message) { model.start(force: true) }
            }

            if let notice = model.notice {
                NoticeToast(
                    notice: notice,
                    onShare: {
                        if let fileURL = notice.fileURL {
                            model.sharedFile = SharedFile(url: fileURL)
                        }
                    },
                    onClose: { model.dismissNotice() }
                )
                .padding(.horizontal, 14)
                .padding(.bottom, 8)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: model.notice?.id)
        .sheet(item: $model.sharedFile) { file in
            ShareSheet(items: [file.url])
                .ignoresSafeArea()
        }
    }
}

private struct LaunchView: View {
    var body: some View {
        VStack(spacing: 16) {
            AppGlyph()
                .frame(width: 92, height: 92)
            Text("zlib")
                .font(.system(size: 32, weight: .bold, design: .rounded))
            ProgressView()
                .padding(.top, 6)
            Text("正在启动本地书库…")
                .font(.subheadline)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct FailureView: View {
    let message: String
    let retry: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 40))
                .foregroundColor(.orange)
            Text("zlib 启动失败")
                .font(.title2.weight(.semibold))
            Text(message)
                .font(.footnote)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .textSelection(.enabled)
            Button("重试", action: retry)
                .buttonStyle(.borderedProminent)
                .padding(.top, 4)
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct AppGlyph: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.06, green: 0.62, blue: 0.58),
                            Color(red: 0.02, green: 0.38, blue: 0.42),
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            Image(systemName: "books.vertical.fill")
                .font(.system(size: 42, weight: .semibold))
                .foregroundColor(.white)
        }
    }
}

private struct NoticeToast: View {
    let notice: DownloadNotice
    let onShare: () -> Void
    let onClose: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: notice.fileURL == nil ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .foregroundColor(notice.fileURL == nil ? .orange : .green)
                .font(.system(size: 18))
            Text(notice.message)
                .font(.footnote)
                .lineLimit(3)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            if notice.fileURL != nil {
                Button("分享", action: onShare)
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(.secondary)
                    .padding(4)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("关闭")
        }
        .padding(12)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: .black.opacity(0.18), radius: 12, y: 4)
    }
}
