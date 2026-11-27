import SwiftUI
import UIKit

// 桌面屏幕镜像 + 触摸控制（可选，费流量，默认关闭）。
// 触摸点按 aspect-fit 映射回桌面物理坐标。
struct ScreenView: View {
    @ObservedObject var client: BridgeClient

    var body: some View {
        VStack(spacing: 0) {
            GeometryReader { geo in
                ZStack {
                    Color.black
                    if let img = client.latestFrame {
                        Image(uiImage: img)
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .gesture(
                                DragGesture(minimumDistance: 0)
                                    .onEnded { value in
                                        guard let pt = map(value.location, in: geo.size) else { return }
                                        Task { await client.sendClick(x: pt.x, y: pt.y) }
                                    }
                            )
                            .simultaneousGesture(
                                DragGesture(minimumDistance: 20)
                                    .onEnded { value in
                                        let dx = value.translation.width
                                        let dy = value.translation.height
                                        if abs(dy) > abs(dx) {
                                            guard let pt = map(value.startLocation, in: geo.size) else { return }
                                            Task { await client.sendScroll(x: pt.x, y: pt.y, amount: dy > 0 ? -240 : 240) }
                                        }
                                    }
                            )
                    } else {
                        VStack(spacing: 12) {
                            Image(systemName: "rectangle.slash").font(.largeTitle)
                            Text(client.watching ? "等待画面…" : "开启「实时查看桌面屏幕」后显示画面")
                                .foregroundColor(.secondary)
                        }
                    }
                }
            }
            InputBar(client: client)
        }
        .navigationTitle("桌面屏幕")
    }

    // 把 SwiftUI 视图坐标映射为桌面物理像素坐标（显示区 aspect-fit，再乘桌面物理分辨率）。
    private func map(_ point: CGPoint, in size: CGSize) -> CGPoint? {
        guard let img = client.latestFrame else { return nil }
        let imageSize = img.size
        let target = client.desktopSize == .zero ? imageSize : client.desktopSize
        guard imageSize.width > 0, imageSize.height > 0, size.width > 0, size.height > 0,
              target.width > 0, target.height > 0 else { return nil }
        let scale = min(size.width / imageSize.width, size.height / imageSize.height)
        let dispW = imageSize.width * scale
        let dispH = imageSize.height * scale
        let offX = (size.width - dispW) / 2
        let offY = (size.height - dispH) / 2
        let nx = (point.x - offX) / dispW
        let ny = (point.y - offY) / dispH
        guard nx >= 0, nx <= 1, ny >= 0, ny <= 1 else { return nil }
        return CGPoint(x: nx * target.width, y: ny * target.height)
    }
}

struct InputBar: View {
    @ObservedObject var client: BridgeClient
    @State private var text = ""
    @State private var sending = false
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 8) {
            TextField("输入文字发送到桌面…", text: $text)
                .textFieldStyle(.roundedBorder)
                .focused($focused)
                .onSubmit { send() }
            Button(action: send) {
                if sending { ProgressView() } else { Image(systemName: "arrow.up.circle.fill").font(.title2) }
            }
            .disabled(text.isEmpty)
        }
        .padding(.horizontal)
        .padding(.vertical, 6)
    }

    private func send() {
        guard !text.isEmpty else { return }
        sending = true
        let t = text
        text = ""
        focused = true
        Task {
            await client.sendType(t)
            sending = false
        }
    }
}
