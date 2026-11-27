import SwiftUI
import WebKit
import PhotosUI

// DSH 界面（不卡的路径）：通过桥接反向代理加载 DSH 自带 Web GUI，
// 看界面 / 打字 / 看任务全部走 DSH 原生 WebSocket，延迟 <50ms。
// 底部提供"上传图片"：把手机相册图片传到桌面，返回本地路径（可贴给智能体）。
struct DsWebView: View {
    @ObservedObject var client: BridgeClient
    @State private var showPicker = false
    @State private var pickerItem: PhotosPickerItem?
    @State private var resultText: String?
    @State private var showResult = false
    @State private var uploading = false

    var body: some View {
        VStack(spacing: 0) {
            WebView(url: URL(string: client.baseURL + "/")!)
            Divider()
            HStack(spacing: 12) {
                Button { showPicker = true } label: {
                    if uploading {
                        ProgressView()
                    } else {
                        Label("上传图片", systemImage: "photo.badge.plus")
                    }
                }
                Spacer()
                if let t = resultText {
                    Text("已上传").font(.caption).foregroundColor(.secondary)
                    Button { UIPasteboard.general.string = t } label: { Image(systemName: "doc.on.doc") }
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
        }
        .photosPicker(isPresented: $showPicker, selection: $pickerItem, matching: .images)
        .onChange(of: pickerItem) { item in
            guard let item else { return }
            Task { await upload(item) }
        }
        .alert("上传结果", isPresented: $showResult) {
            Button("复制路径") { if let t = resultText { UIPasteboard.general.string = t } }
            Button("好", role: .cancel) {}
        } message: {
            Text(resultText ?? "")
        }
    }

    private func upload(_ item: PhotosPickerItem) async {
        uploading = true
        defer { uploading = false; pickerItem = nil }
        do {
            guard let data = try await item.loadTransferable(type: Data.self) else { return }
            let res = try await client.uploadImage(data, name: "photo-\(Int(Date().timeIntervalSince1970)).jpg")
            resultText = res.path
            UIPasteboard.general.string = res.path
            showResult = true
        } catch {
            resultText = "上传失败：\(error.localizedDescription)"
            showResult = true
        }
    }
}

struct WebView: UIViewRepresentable {
    let url: URL
    func makeUIView(context: Context) -> WKWebView {
        let wv = WKWebView()
        wv.allowsBackForwardNavigationGestures = true
        wv.configuration.defaultWebpagePreferences.allowsContentJavaScript = true
        wv.load(URLRequest(url: url))
        return wv
    }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
