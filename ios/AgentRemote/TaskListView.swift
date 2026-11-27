import SwiftUI

struct TaskListView: View {
    @ObservedObject var client: BridgeClient

    var body: some View {
        NavigationView {
            List {
                if client.agents.isEmpty {
                    Text("暂无智能体状态，稍等 2 秒自动刷新…").foregroundColor(.secondary)
                }
                ForEach(client.agents) { agent in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Circle().fill(agent.color).frame(width: 10, height: 10)
                            Text(agent.name).font(.headline)
                            Spacer()
                            Text(agent.statusText)
                                .font(.caption.weight(.semibold))
                                .foregroundColor(agent.running ? .green : .secondary)
                        }
                        if !agent.summary.isEmpty {
                            Text(agent.summary)
                                .font(.footnote)
                                .foregroundColor(.secondary)
                                .lineLimit(4)
                        }
                        if !agent.model.isEmpty {
                            Text(agent.model).font(.caption2).foregroundStyle(.tertiary)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            .navigationTitle("任务状态")
            .toolbar {
                Button { client.connect() } label: { Image(systemName: "arrow.clockwise") }
            }
        }
    }
}
