import SwiftUI
import UIKit
import PhotosUI

// 智能体对话面板：聊天气泡（你右/对方左）+ 按时间分组的会话列表。
struct AgentChatView: View {
    @ObservedObject var client: BridgeClient
    let agentId: String
    let agentName: String

    @State private var messages: [ChatMessage] = []
    @State private var status: AgentStatus?
    @State private var input = ""
    @State private var showPicker = false
    @State private var pickerItem: PhotosPickerItem?
    @State private var alertMsg = ""
    @State private var showAlert = false
    @State private var sessions: [DsSession] = []
    @State private var showSessions = false
    @State private var selectedSession: String? = nil
    @State private var currentTitle = ""

    private struct SessionGroup: Identifiable { let id: String; let title: String; let items: [DsSession] }

    private var groups: [SessionGroup] {
        let cal = Calendar.current
        let now = Date()
        var today: [DsSession] = [], week: [DsSession] = [], month: [DsSession] = [], older: [DsSession] = []
        for s in sessions {
            let d = Date(timeIntervalSince1970: s.updatedAt / 1000)
            let days = cal.dateComponents([.day], from: cal.startOfDay(for: d), to: cal.startOfDay(for: now)).day ?? 999
            if days <= 0 { today.append(s) }
            else if days <= 7 { week.append(s) }
            else if days <= 30 { month.append(s) }
            else { older.append(s) }
        }
        var out: [SessionGroup] = []
        if !today.isEmpty { out.append(SessionGroup(id: "today", title: "今天", items: today)) }
        if !week.isEmpty { out.append(SessionGroup(id: "week", title: "7天内", items: week)) }
        if !month.isEmpty { out.append(SessionGroup(id: "month", title: "30天内", items: month)) }
        if !older.isEmpty { out.append(SessionGroup(id: "older", title: "更早", items: older)) }
        return out
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Button { Task { sessions = await client.agentSessions(agentId); showSessions = true } } label: {
                    Image(systemName: "list.bullet").font(.title3)
                }
                Circle().fill((status?.running ?? false) ? Color.green : Color.secondary).frame(width: 8, height: 8)
                VStack(alignment: .leading, spacing: 0) {
                    Text(agentName).font(.headline)
                    if !currentTitle.isEmpty { Text(currentTitle).font(.caption2).foregroundStyle(.secondary).lineLimit(1) }
                }
                Spacer()
                Text(status?.running == true ? "运行中" : "空闲").font(.caption).foregroundStyle(.secondary)
            }
            .padding(.horizontal).padding(.vertical, 10)
            Divider()

            if messages.isEmpty {
                VStack(spacing: 8) {
                    Spacer()
                    Image(systemName: "bubble.left.and.bubble.right").font(.largeTitle).foregroundStyle(.secondary)
                    Text("暂无对话").foregroundStyle(.secondary).font(.footnote)
                    Spacer()
                }
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 10) {
                            ForEach(messages) { m in
                                let isUser = m.role == "user"
                                HStack {
                                    if isUser { Spacer(minLength: 40) }
                                    Text(m.text)
                                        .font(.system(size: 15))
                                        .foregroundColor(isUser ? .white : .primary)
                                        .padding(.horizontal, 12).padding(.vertical, 9)
                                        .background(isUser ? Color.blue : Color(.systemGray5))
                                        .cornerRadius(16)
                                    if !isUser { Spacer(minLength: 40) }
                                }
                                .id(m.id)
                            }
                        }
                        .padding()
                    }
                    .onChange(of: messages.count) { _ in
                        if let last = messages.last { withAnimation { proxy.scrollTo(last.id, anchor: .bottom) } }
                    }
                }
            }

            Divider()
            HStack(spacing: 8) {
                Button { showPicker = true } label: { Image(systemName: "photo.badge.plus").font(.title3) }
                TextField("发消息…", text: $input).textFieldStyle(.roundedBorder)
                Button("发送") { let t = input; input = ""; Task { await client.sendMessage(t, target: agentId) } }
                    .disabled(input.isEmpty)
            }
            .padding(8)
        }
        .sheet(isPresented: $showSessions) {
            NavigationView {
                List {
                    ForEach(groups) { g in
                        Section(header: Text(g.title).font(.caption).foregroundStyle(.secondary)) {
                            ForEach(g.items) { s in
                                Button {
                                    selectedSession = s.id; currentTitle = s.title; showSessions = false
                                    Task { await refresh() }
                                } label: {
                                    Text(s.title).font(.subheadline).foregroundColor(.primary)
                                }
                            }
                        }
                    }
                }
                .navigationTitle("\(agentName) 会话")
                .toolbar { Button("关闭") { showSessions = false } }
            }
        }
        .photosPicker(isPresented: $showPicker, selection: $pickerItem, matching: .images)
        .onChange(of: pickerItem) { item in guard let item else { return }; Task { await upload(item) } }
        .alert("图片", isPresented: $showAlert) { Button("好", role: .cancel) {} } message: { Text(alertMsg) }
        .task {
            await refresh()
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                await refresh()
            }
        }
    }

    private func refresh() async {
        messages = await client.agentMessages(agentId, sessionId: selectedSession)
        let all = await client.fetchAgents()
        status = all.first { $0.id == agentId }
    }

    private func upload(_ item: PhotosPickerItem) async {
        defer { pickerItem = nil }
        guard let data = try? await item.loadTransferable(type: Data.self) else { return }
        do {
            let res = try await client.uploadImage(data, name: "img-\(Int(Date().timeIntervalSince1970)).jpg")
            UIPasteboard.general.string = res.path
            input = "[图片] " + res.path
            alertMsg = "已上传，路径已复制：\n" + res.path
        } catch { alertMsg = "上传失败：" + error.localizedDescription }
        showAlert = true
    }
}
