import Foundation
import SwiftUI

struct AgentStatus: Identifiable, Codable, Equatable {
    var id: String
    var name: String
    var running: Bool
    var summary: String
    var model: String
    var lastActivity: Double?
    var enabled: Bool

    enum CodingKeys: String, CodingKey {
        case id, name, running, summary, model, lastActivity, enabled
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? "unknown"
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? id
        running = try c.decodeIfPresent(Bool.self, forKey: .running) ?? false
        summary = try c.decodeIfPresent(String.self, forKey: .summary) ?? ""
        model = try c.decodeIfPresent(String.self, forKey: .model) ?? ""
        lastActivity = try c.decodeIfPresent(Double.self, forKey: .lastActivity)
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
    }

    init(id: String, name: String, running: Bool, summary: String, model: String = "", lastActivity: Double? = nil, enabled: Bool = true) {
        self.id = id; self.name = name; self.running = running; self.summary = summary
        self.model = model; self.lastActivity = lastActivity; self.enabled = enabled
    }

    var statusText: String { running ? "运行中" : "空闲" }
    var color: Color { running ? .green : .secondary }
}

struct ChatMessage: Identifiable {
    let id = UUID()
    let role: String
    let text: String
    let ts: String?
}

struct DsSession: Identifiable {
    let id: String
    let title: String
    let workspace: String
    let updatedAt: Double
}
