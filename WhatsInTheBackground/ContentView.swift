import SwiftUI

extension View {
    func instantTooltip(_ text: String) -> some View {
        self.help(text)
    }
}

struct ContentView: View {
    @StateObject private var viewModel = ProcessListViewModel()

    var body: some View {
        VStack(spacing: 0) {
            if viewModel.isLoading && viewModel.processes.isEmpty {
                loadingView
            } else if viewModel.isEmpty && viewModel.hiddenProcessCount == 0 {
                emptyView
            } else {
                processList
            }
        }
        .frame(minWidth: 700, minHeight: 450)
        .searchable(text: $viewModel.searchText, prompt: "Search by name, port, path, or directory")
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Menu {
                    ForEach(GroupingMode.allCases) { mode in
                        Button(action: { viewModel.currentGroupingMode = mode }) {
                            HStack {
                                Text(mode.rawValue)
                                if viewModel.currentGroupingMode == mode {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: groupingIcon)
                        Text(viewModel.currentGroupingMode.rawValue)
                            .frame(width: 85, alignment: .leading)
                        Image(systemName: "chevron.down")
                            .font(.caption2)
                    }
                }
                .instantTooltip("Group processes")

                Button(action: { Task { await viewModel.refresh() } }) {
                    if viewModel.isLoading {
                        ProgressView()
                            .scaleEffect(0.7)
                    } else {
                        Image(systemName: "arrow.clockwise")
                    }
                }
                .disabled(viewModel.isLoading)
                .instantTooltip("Refresh")
            }
        }
        .alert("Error", isPresented: $viewModel.showError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(viewModel.errorMessage ?? "An unknown error occurred.")
        }
        .task {
            await viewModel.refresh()
        }
    }

    private var groupingIcon: String {
        switch viewModel.currentGroupingMode {
        case .flat: return "list.bullet"
        case .byParent: return "app.badge"
        case .byDirectory: return "folder"
        }
    }

    private var loadingView: some View {
        VStack(spacing: 16) {
            ProgressView()
            Text("Scanning for listening processes...")
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var emptyView: some View {
        VStack(spacing: 16) {
            Image(systemName: "network.slash")
                .font(.system(size: 48))
                .foregroundColor(.secondary)
            Text("No processes listening on ports")
                .font(.headline)
            Text("Start a server or service to see it here.")
                .foregroundColor(.secondary)
            Button("Refresh") {
                Task { await viewModel.refresh() }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var processList: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                // User processes
                userProcessesSection

                // Stuck processes section
                if !viewModel.filteredStuckProcesses.isEmpty {
                    stuckProcessesSection
                }

                // System processes section
                if !viewModel.systemProcesses.isEmpty {
                    systemProcessesSection
                }

                // Hidden processes section
                if !viewModel.hiddenProcesses.isEmpty {
                    hiddenProcessesSection
                }
            }
            .padding()
        }
    }

    @ViewBuilder
    private var userProcessesSection: some View {
        if viewModel.currentGroupingMode == .flat {
            ForEach(viewModel.userProcesses) { process in
                ProcessRowView(
                    process: process,
                    onKill: { viewModel.killProcess(process) },
                    onForceKill: { viewModel.forceKillProcess(process) },
                    onHide: { viewModel.hideProcess(process) }
                )
            }
        } else {
            ForEach(viewModel.groupedUserProcesses) { group in
                GroupSectionView(
                    group: group,
                    showParentInfo: viewModel.currentGroupingMode != .byParent,
                    onKill: { process in viewModel.killProcess(process) },
                    onForceKill: { process in viewModel.forceKillProcess(process) },
                    onHide: { process in viewModel.hideProcess(process) }
                )
            }
        }
    }

    private var stuckProcessesSection: some View {
        CollapsibleSection(
            title: "Stuck",
            icon: "exclamationmark.triangle.fill",
            count: viewModel.stuckProcessCount,
            isCollapsed: $viewModel.stuckSectionCollapsed,
            color: .red
        ) {
            ForEach(viewModel.filteredStuckProcesses) { process in
                ProcessRowView(
                    process: process,
                    onKill: { viewModel.killProcess(process) },
                    onForceKill: { viewModel.forceKillProcess(process) }
                )
            }
        }
    }

    private var systemProcessesSection: some View {
        CollapsibleSection(
            title: "System",
            icon: "gearshape.2",
            count: viewModel.systemProcesses.count,
            isCollapsed: $viewModel.systemSectionCollapsed,
            color: .orange
        ) {
            ForEach(viewModel.systemProcesses) { process in
                ProcessRowView(
                    process: process,
                    onKill: { viewModel.killProcess(process) },
                    onForceKill: { viewModel.forceKillProcess(process) },
                    onHide: { viewModel.hideProcess(process) }
                )
            }
        }
    }

    private var hiddenProcessesSection: some View {
        CollapsibleSection(
            title: "Hidden",
            icon: "eye.slash",
            count: viewModel.hiddenProcesses.count,
            isCollapsed: $viewModel.hiddenSectionCollapsed,
            color: .gray,
            headerAccessory: {
                Button("Show All") {
                    viewModel.unhideAllProcesses()
                }
                .font(.caption)
                .buttonStyle(.plain)
                .foregroundColor(.blue)
            }
        ) {
            ForEach(viewModel.hiddenProcesses) { process in
                ProcessRowView(
                    process: process,
                    onKill: { viewModel.killProcess(process) },
                    onForceKill: { viewModel.forceKillProcess(process) },
                    onUnhide: { viewModel.unhideProcess(process) },
                    isHidden: true
                )
            }
        }
    }
}

struct CollapsibleSection<Content: View, Accessory: View>: View {
    let title: String
    let icon: String
    let count: Int
    @Binding var isCollapsed: Bool
    let color: Color
    let headerAccessory: () -> Accessory
    let content: () -> Content

    init(
        title: String,
        icon: String,
        count: Int,
        isCollapsed: Binding<Bool>,
        color: Color,
        @ViewBuilder headerAccessory: @escaping () -> Accessory = { EmptyView() },
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.title = title
        self.icon = icon
        self.count = count
        self._isCollapsed = isCollapsed
        self.color = color
        self.headerAccessory = headerAccessory
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: { withAnimation { isCollapsed.toggle() } }) {
                HStack(spacing: 8) {
                    Image(systemName: isCollapsed ? "chevron.right" : "chevron.down")
                        .foregroundColor(.secondary)
                        .frame(width: 12)

                    Image(systemName: icon)
                        .foregroundColor(color)

                    Text(title)
                        .font(.headline)
                        .foregroundColor(.primary)

                    Text("\(count)")
                        .font(.caption)
                        .foregroundColor(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(color.opacity(0.8))
                        .cornerRadius(10)

                    Spacer()

                    headerAccessory()
                }
                .contentShape(Rectangle())
                .padding(.vertical, 10)
                .padding(.horizontal, 12)
            }
            .buttonStyle(.plain)

            if !isCollapsed {
                VStack(spacing: 2) {
                    content()
                }
                .padding(.leading, 12)
                .padding(.bottom, 8)
            }
        }
        .background(color.opacity(0.05))
        .cornerRadius(10)
    }
}

struct GroupSectionView: View {
    let group: ProcessGroup
    let showParentInfo: Bool
    let onKill: (ListeningProcess) -> Void
    let onForceKill: (ListeningProcess) -> Void
    var onHide: ((ListeningProcess) -> Void)? = nil

    @State private var isExpanded = true

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: { withAnimation { isExpanded.toggle() } }) {
                HStack(spacing: 8) {
                    Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                        .foregroundColor(.secondary)
                        .frame(width: 12)

                    if let icon = group.icon {
                        Image(nsImage: icon)
                            .resizable()
                            .frame(width: 20, height: 20)
                    }

                    Text(group.name)
                        .font(.headline)

                    Text("\(group.processes.count) process\(group.processes.count == 1 ? "" : "es")")
                        .font(.caption)
                        .foregroundColor(.secondary)

                    Text("\(group.portCount) port\(group.portCount == 1 ? "" : "s")")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.blue.opacity(0.15))
                        .cornerRadius(4)

                    Spacer()
                }
                .contentShape(Rectangle())
                .padding(.vertical, 8)
                .padding(.horizontal, 12)
            }
            .buttonStyle(.plain)

            if isExpanded {
                VStack(spacing: 2) {
                    ForEach(group.processes) { process in
                        ProcessRowView(
                            process: process,
                            onKill: { onKill(process) },
                            onForceKill: { onForceKill(process) },
                            onHide: onHide.map { hide in { hide(process) } },
                            showParentInfo: showParentInfo
                        )
                    }
                }
                .padding(.leading, 24)
            }
        }
        .background(Color.gray.opacity(0.05))
        .cornerRadius(10)
    }
}
