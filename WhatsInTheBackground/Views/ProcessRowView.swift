import SwiftUI

struct ProcessRowView: View {
    let process: ListeningProcess
    let onKill: () -> Void
    let onForceKill: () -> Void
    var onHide: (() -> Void)? = nil
    var onUnhide: (() -> Void)? = nil
    var showParentInfo: Bool = true
    var isHidden: Bool = false

    @State private var isHovering = false
    @State private var showKillConfirmation = false
    @State private var isExpanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            mainRow
            if isExpanded {
                detailsView
            }
        }
        .contentShape(Rectangle())
        .background(isHovering ? Color.gray.opacity(0.1) : Color.clear)
        .cornerRadius(8)
        .onHover { hovering in
            isHovering = hovering
        }
        .confirmationDialog(
            "Kill \(process.name)?",
            isPresented: $showKillConfirmation,
            titleVisibility: .visible
        ) {
            Button("Kill (SIGTERM)", role: .destructive) {
                onKill()
            }
            Button("Force Kill (SIGKILL)", role: .destructive) {
                onForceKill()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            if process.processType == .stuck {
                Text("PID: \(process.pid)\nState: \(process.stateDescription ?? process.state ?? "Unknown")")
            } else {
                Text("PID: \(process.pid)\nPorts: \(process.portsSummary)")
            }
        }
    }

    private var mainRow: some View {
        HStack(spacing: 12) {
            Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                .foregroundColor(.secondary)
                .frame(width: 12)

            Image(nsImage: process.icon)
                .resizable()
                .frame(width: 32, height: 32)
                .opacity(isHidden ? 0.5 : 1.0)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(process.displayName)
                        .font(.headline)
                        .opacity(isHidden ? 0.5 : 1.0)

                    Text("PID: \(process.pid)")
                        .font(.caption)
                        .foregroundColor(.secondary)

                    if showParentInfo, let parent = process.parentProcess {
                        HStack(spacing: 2) {
                            Image(systemName: "arrow.turn.up.left")
                                .font(.caption2)
                            Text(parent.displayName)
                                .font(.caption)
                        }
                        .foregroundColor(.secondary)
                    }
                }

                if let cwd = process.displayWorkingDirectory {
                    HStack(spacing: 4) {
                        Image(systemName: "folder")
                            .font(.caption2)
                        Text(cwd)
                            .font(.caption)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    .foregroundColor(.secondary)
                }
            }

            Spacer()

            if process.processType == .stuck {
                StuckBadge(state: process.state, startTime: process.startTime)
            } else {
                PortBadgeList(ports: process.ports)
            }

            if isHovering {
                HStack(spacing: 8) {
                    if isHidden, let onUnhide = onUnhide {
                        Button(action: onUnhide) {
                            Image(systemName: "eye")
                                .foregroundColor(.blue)
                                .font(.body)
                        }
                        .buttonStyle(.plain)
                        .instantTooltip("Show process")
                    } else if let onHide = onHide {
                        Button(action: onHide) {
                            Image(systemName: "eye.slash")
                                .foregroundColor(.secondary)
                                .font(.body)
                        }
                        .buttonStyle(.plain)
                        .instantTooltip("Hide process")
                    }

                    Button(action: { showKillConfirmation = true }) {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundColor(.red)
                            .font(.title2)
                    }
                    .buttonStyle(.plain)
                    .instantTooltip("Kill process")
                }
            }
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 12)
        .contentShape(Rectangle())
        .onTapGesture {
            withAnimation(.easeInOut(duration: 0.2)) { isExpanded.toggle() }
        }
    }

    private var detailsView: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let cmdLine = process.commandLine {
                DetailRow(icon: "terminal", label: "Command", value: cmdLine)
            }

            DetailRow(icon: "gearshape", label: "Executable", value: process.displayPath)

            if let parent = process.parentProcess {
                DetailRow(icon: "arrow.turn.up.left", label: "Parent", value: "\(parent.displayName) (PID: \(parent.pid))")
            }

            if process.processType == .stuck, let stateDesc = process.stateDescription {
                DetailRow(icon: "exclamationmark.triangle", label: "State", value: stateDesc)
            }

            HStack(spacing: 4) {
                Image(systemName: "person")
                    .font(.caption)
                    .frame(width: 16)
                Text("User:")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Text(process.user)
                    .font(.caption.monospaced())
            }
        }
        .padding(.horizontal, 56)
        .padding(.bottom, 12)
        .transition(.opacity.combined(with: .move(edge: .top)))
    }
}

struct DetailRow: View {
    let icon: String
    let label: String
    let value: String

    var body: some View {
        HStack(alignment: .top, spacing: 4) {
            Image(systemName: icon)
                .font(.caption)
                .frame(width: 16)
            Text("\(label):")
                .font(.caption)
                .foregroundColor(.secondary)
            Text(value)
                .font(.caption.monospaced())
                .lineLimit(2)
                .truncationMode(.middle)
                .textSelection(.enabled)
        }
    }
}

struct StuckBadge: View {
    let state: String?
    let startTime: String?

    var body: some View {
        HStack(spacing: 6) {
            if let startTime = startTime {
                Text("Since \(startTime)")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            HStack(spacing: 4) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.caption2)
                Text(stateLabel)
                    .font(.caption.bold())
            }
            .foregroundColor(.white)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color.red.opacity(0.85))
            .cornerRadius(6)
        }
    }

    private var stateLabel: String {
        guard let state = state else { return "Stuck" }
        if state.hasPrefix("U") {
            return "Uninterruptible"
        } else if state.hasPrefix("Z") {
            return "Zombie"
        }
        return state
    }
}
