import Foundation
import Combine
import UIKit

// 与桌面桥接服务的连接：REST + WebSocket。
final class BridgeClient: ObservableObject {
    @Published var host: String {
        didSet { UserDefaults.standard.set(host, forKey: "bridge.host") }
    }
    @Published var token: String {
        didSet { UserDefaults.standard.set(token, forKey: "bridge.token") }
    }
    @Published var connected = false
    @Published var latestFrame: UIImage?
    @Published var agents: [AgentStatus] = []
    @Published var lastEvent: String = ""
    @Published var watching = false
    @Published var desktopSize: CGSize = .zero

    private var ws: URLSessionWebSocketTask?
    private var session: URLSession!

    init() {
        host = UserDefaults.standard.string(forKey: "bridge.host") ?? "192.168.1.100:8787"
        token = UserDefaults.standard.string(forKey: "bridge.token") ?? ""
        session = URLSession(configuration: .default)
    }

    var baseURL: String {
        let h = host.trimmingCharacters(in: .whitespaces)
        let withScheme = h.hasPrefix("http") ? h : "http://\(h)"
        return withScheme
    }

    private func authHeader() -> [String: String] {
        token.isEmpty ? [:] : ["Authorization": "Bearer \(token)"]
    }

    // MARK: REST
    func rest<T: Decodable>(_ path: String, method: String = "GET", body: [String: Any]? = nil) async throws -> T {
        var req = URLRequest(url: URL(string: baseURL + path)!)
        req.httpMethod = method
        for (k, v) in authHeader() { req.setValue(v, forHTTPHeaderField: k) }
        if let body { req.httpBody = try? JSONSerialization.data(withJSONObject: body); req.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        let (data, _) = try await session.data(for: req)
        return try JSONDecoder().decode(T.self, from: data)
    }

    // 简单 POST，忽略响应体（键鼠注入等）
    @discardableResult
    func post(_ path: String, _ body: [String: Any]) async -> Bool {
        var req = URLRequest(url: URL(string: baseURL + path)!)
        req.httpMethod = "POST"
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        for (k, v) in authHeader() { req.setValue(v, forHTTPHeaderField: k) }
        guard let (_, res) = try? await session.data(for: req) else { return false }
        return (res as? HTTPURLResponse)?.statusCode == 200
    }

    func sendType(_ text: String) async { await post("/input/type", ["text": text]) }
    func sendClick(x: Double, y: Double, button: String = "left") async { await post("/input/click", ["x": x, "y": y, "button": button]) }
    func sendScroll(x: Double, y: Double, amount: Double) async { await post("/input/scroll", ["x": x, "y": y, "amount": amount]) }

    // 拉取三个智能体状态
    func fetchAgents() async -> [AgentStatus] {
        var req = URLRequest(url: URL(string: baseURL + "/agents")!)
        for (k, v) in authHeader() { req.setValue(v, forHTTPHeaderField: k) }
        guard let (data, _) = try? await session.data(for: req),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let arr = obj["agents"] as? [[String: Any]] else { return [] }
        return arr.compactMap { try? AgentStatus.from(dict: $0) }
    }

    // 拉取 codex/claude 最近对话
    func agentMessages(_ id: String, limit: Int = 60, sessionId: String? = nil) async -> [ChatMessage] {
        var urlStr = baseURL + "/agent/\(id)/messages?limit=\(limit)"
        if let s = sessionId { urlStr += "&session=" + (s.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? s) }
        var req = URLRequest(url: URL(string: urlStr)!)
        for (k, v) in authHeader() { req.setValue(v, forHTTPHeaderField: k) }
        guard let (data, _) = try? await session.data(for: req),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let arr = obj["messages"] as? [[String: Any]] else { return [] }
        return arr.map { ChatMessage(role: $0["role"] as? String ?? "assistant", text: $0["text"] as? String ?? "", ts: $0["ts"] as? String) }
    }

    // 会话列表（dsh/codex/claude 通用）
    func agentSessions(_ id: String = "dsh") async -> [DsSession] {
        var req = URLRequest(url: URL(string: baseURL + "/agent/\(id)/sessions")!)
        for (k, v) in authHeader() { req.setValue(v, forHTTPHeaderField: k) }
        guard let (data, _) = try? await session.data(for: req),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let arr = obj["sessions"] as? [[String: Any]] else { return [] }
        return arr.map { DsSession(id: $0["id"] as? String ?? "", title: $0["title"] as? String ?? "", workspace: $0["workspace"] as? String ?? "", updatedAt: $0["updatedAt"] as? Double ?? 0) }
    }

    // 发送消息：DSH 走窗口粘贴，Codex/Claude 走直连（无窗口塞进各自会话）
    func sendMessage(_ text: String, target: String) async {
        if target == "dsh" {
            await post("/input/send", ["text": text, "target": "dsh"])
        } else {
            await post("/agent/\(target)/send", ["text": text])
        }
    }

    // 图片上传（raw body），返回桌面本地路径 + 可访问 URL
    func uploadImage(_ data: Data, name: String) async throws -> UploadResult {
        var req = URLRequest(url: URL(string: baseURL + "/upload?name=\(name.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? name)")!)
        req.httpMethod = "POST"
        req.httpBody = data
        req.setValue("image/jpeg", forHTTPHeaderField: "Content-Type")
        for (k, v) in authHeader() { req.setValue(v, forHTTPHeaderField: k) }
        let (d, res) = try await session.data(for: req)
        guard (res as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode(UploadResult.self, from: d)
    }

    // MARK: WebSocket
    func connect() {
        disconnect()
        guard let url = URL(string: baseURL.replacingOccurrences(of: "http", with: "ws") + "/bridge-ws" + (token.isEmpty ? "" : "?token=\(token.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? token)")) else { return }
        var req = URLRequest(url: url)
        for (k, v) in authHeader() { req.setValue(v, forHTTPHeaderField: k) }
        ws = session.webSocketTask(with: req)
        ws?.resume()
        receiveLoop()
    }

    func disconnect() {
        ws?.cancel(with: .goingAway, reason: nil)
        ws = nil
        connected = false
        latestFrame = nil
    }

    func setWatching(_ on: Bool) {
        watching = on
        sendJSON(["type": on ? "watch" : "unwatch"])
    }

    private func sendJSON(_ obj: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: obj),
              let s = String(data: data, encoding: .utf8) else { return }
        ws?.send(.string(s)) { _ in }
    }

    private func receiveLoop() {
        ws?.receive { [weak self] result in
            guard let self else { return }
            switch result {
            case .success(let message):
                switch message {
                case .data(let data):
                    if let img = UIImage(data: data) {
                        DispatchQueue.main.async { self.latestFrame = img }
                    }
                case .string(let text):
                    self.handle(text)
                @unknown default: break
                }
                self.receiveLoop()
            case .failure:
                DispatchQueue.main.async { self.connected = false }
                // 断线重连
                DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
                    if self?.ws != nil { self?.connect() }
                }
            }
        }
    }

    private func handle(_ text: String) {
        guard let data = text.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
        DispatchQueue.main.async {
            switch obj["type"] as? String {
            case "hello":
                self.connected = true
                if let w = obj["screen"] as? [String: Any] {
                    self.desktopSize = CGSize(width: w["width"] as? Double ?? 0, height: w["height"] as? Double ?? 0)
                }
                if self.watching { self.setWatching(true) }
            case "agents":
                if let arr = obj["agents"] as? [[String: Any]] {
                    self.agents = arr.compactMap { try? AgentStatus.from(dict: $0) }
                }
            case "status":
                if let a = obj["agent"] as? [String: Any], let st = try? AgentStatus.from(dict: a) {
                    self.upsert(st)
                    self.lastEvent = "\(st.name): \(st.summary)"
                }
            default: break
            }
        }
    }

    private func upsert(_ st: AgentStatus) {
        if let i = agents.firstIndex(where: { $0.id == st.id }) { agents[i] = st } else { agents.append(st) }
    }
}

struct UploadResult: Codable {
    var ok: Bool
    var name: String
    var path: String
    var url: String
    var size: Int
}

extension AgentStatus {
    static func from(dict: [String: Any]) throws -> AgentStatus {
        let id = dict["id"] as? String ?? "unknown"
        return AgentStatus(
            id: id,
            name: dict["name"] as? String ?? id,
            running: dict["running"] as? Bool ?? false,
            summary: dict["summary"] as? String ?? "",
            model: dict["model"] as? String ?? "",
            lastActivity: dict["lastActivity"] as? Double,
            enabled: dict["enabled"] as? Bool ?? true
        )
    }
}
