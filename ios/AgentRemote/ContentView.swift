import SwiftUI

// 顶部切换：DSH(完整网页界面) / Codex / Claude / 设置
struct ContentView: View {
    @StateObject private var client = BridgeClient()
    @State private var tab = 0

    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $tab) {
                Text("DSH").tag(0)
                Text("Codex").tag(1)
                Text("Claude").tag(2)
                Text("设置").tag(3)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)
            .padding(.vertical, 8)

            Group {
                switch tab {
                case 0: AgentChatView(client: client, agentId: "dsh", agentName: "DSH")
                case 1: AgentChatView(client: client, agentId: "codex", agentName: "Codex")
                case 2: AgentChatView(client: client, agentId: "claude", agentName: "Claude")
                default: SettingsView(client: client)
                }
            }
        }
        .onAppear { if client.connected == false { client.connect() } }
    }
}

struct SettingsView: View {
    @ObservedObject var client: BridgeClient

    var body: some View {
        Form {
            Section("桌面桥接地址") {
                TextField("192.168.1.8:8787", text: $client.host)
                    .keyboardType(.URL)
                    .autocapitalization(.none)
                TextField("Token", text: $client.token)
                    .autocapitalization(.none)
            }
            Section {
                Button(client.connected ? "重新连接" : "连接") { client.connect() }
                if client.connected {
                    Button("断开") { client.disconnect() }.foregroundColor(.red)
                }
            }
            Section("状态") {
                HStack { Text("连接"); Spacer(); Text(client.connected ? "已连接" : "未连接").foregroundColor(client.connected ? .green : .secondary) }
            }
        }
    }
}
