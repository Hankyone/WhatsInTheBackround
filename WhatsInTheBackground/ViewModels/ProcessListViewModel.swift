import Foundation
import SwiftUI

struct ProcessGroup: Identifiable {
    let id = UUID()
    let name: String
    let icon: NSImage?
    var processes: [ListeningProcess]

    var portCount: Int {
        processes.reduce(0) { $0 + $1.ports.count }
    }
}

@MainActor
final class ProcessListViewModel: ObservableObject {
    @Published private(set) var processes: [ListeningProcess] = []
    @Published private(set) var isLoading = false
    @Published var searchText = ""
    @Published var errorMessage: String?
    @Published var showError = false

    // Persisted settings
    @AppStorage("groupingMode") var groupingMode: String = GroupingMode.flat.rawValue
    @AppStorage("hiddenProcessIds") private var hiddenProcessIdsData: Data = Data()
    @AppStorage("systemSectionCollapsed") var systemSectionCollapsed: Bool = true
    @AppStorage("hiddenSectionCollapsed") var hiddenSectionCollapsed: Bool = true

    private let scanner = PortScanner()
    private let stuckScanner = StuckProcessScanner()
    private let killer = ProcessKiller()

    @Published private(set) var stuckProcesses: [ListeningProcess] = []
    @AppStorage("stuckSectionCollapsed") var stuckSectionCollapsed: Bool = false

    var currentGroupingMode: GroupingMode {
        get { GroupingMode(rawValue: groupingMode) ?? .flat }
        set { groupingMode = newValue.rawValue }
    }

    private var hiddenProcessIds: Set<String> {
        get {
            (try? JSONDecoder().decode(Set<String>.self, from: hiddenProcessIdsData)) ?? []
        }
        set {
            hiddenProcessIdsData = (try? JSONEncoder().encode(newValue)) ?? Data()
        }
    }

    // User processes (not system, not hidden)
    var userProcesses: [ListeningProcess] {
        var result = processes.filter { !$0.isSystemProcess && !isProcessHidden($0) }
        return applySearch(to: result)
    }

    // System processes
    var systemProcesses: [ListeningProcess] {
        var result = processes.filter { $0.isSystemProcess && !isProcessHidden($0) }
        return applySearch(to: result)
    }

    // Hidden processes (manually hidden by user)
    var hiddenProcesses: [ListeningProcess] {
        var result = processes.filter { isProcessHidden($0) }
        return applySearch(to: result)
    }

    private func applySearch(to processes: [ListeningProcess]) -> [ListeningProcess] {
        guard !searchText.isEmpty else { return processes }

        let query = searchText.lowercased()
        return processes.filter { process in
            process.name.lowercased().contains(query) ||
            process.displayPath.lowercased().contains(query) ||
            process.commandLine?.lowercased().contains(query) == true ||
            process.displayWorkingDirectory?.lowercased().contains(query) == true ||
            process.parentProcess?.displayName.lowercased().contains(query) == true ||
            process.ports.contains { String($0.port).contains(query) } ||
            String(process.pid).contains(query)
        }
    }

    var groupedUserProcesses: [ProcessGroup] {
        let filtered = userProcesses

        switch currentGroupingMode {
        case .flat:
            return []

        case .byParent:
            var groups: [String: [ListeningProcess]] = [:]
            for process in filtered {
                let key = process.groupKey
                groups[key, default: []].append(process)
            }
            return groups.map { key, procs in
                let icon = procs.first?.parentProcess?.icon
                return ProcessGroup(name: key, icon: icon, processes: procs)
            }.sorted { $0.name < $1.name }

        case .byDirectory:
            var groups: [String: [ListeningProcess]] = [:]
            for process in filtered {
                let key = process.workingDirectoryGroupKey
                groups[key, default: []].append(process)
            }
            return groups.map { key, procs in
                ProcessGroup(name: key, icon: NSWorkspace.shared.icon(forFile: key.replacingOccurrences(of: "~", with: FileManager.default.homeDirectoryForCurrentUser.path)), processes: procs)
            }.sorted { $0.name < $1.name }
        }
    }

    var isEmpty: Bool {
        userProcesses.isEmpty && systemProcesses.isEmpty && stuckProcesses.isEmpty && !isLoading
    }

    var stuckProcessCount: Int {
        filteredStuckProcesses.count
    }

    var filteredStuckProcesses: [ListeningProcess] {
        applySearch(to: stuckProcesses)
    }

    var systemProcessCount: Int {
        systemProcesses.count
    }

    var hiddenProcessCount: Int {
        hiddenProcesses.count
    }

    // MARK: - Process Identification

    private func processIdentifier(for process: ListeningProcess) -> String {
        // Use name + executable path as a stable identifier
        "\(process.name)|\(process.executablePath ?? "")"
    }

    func isProcessHidden(_ process: ListeningProcess) -> Bool {
        hiddenProcessIds.contains(processIdentifier(for: process))
    }

    func hideProcess(_ process: ListeningProcess) {
        var ids = hiddenProcessIds
        ids.insert(processIdentifier(for: process))
        hiddenProcessIds = ids
        objectWillChange.send()
    }

    func unhideProcess(_ process: ListeningProcess) {
        var ids = hiddenProcessIds
        ids.remove(processIdentifier(for: process))
        hiddenProcessIds = ids
        objectWillChange.send()
    }

    func unhideAllProcesses() {
        hiddenProcessIds = []
        objectWillChange.send()
    }

    // MARK: - Actions

    func refresh() async {
        isLoading = true
        errorMessage = nil

        do {
            // Run port scan first
            processes = try await scanner.scan()

            // Then run stuck scan separately
            stuckProcesses = try await stuckScanner.scan()
        } catch {
            errorMessage = error.localizedDescription
            showError = true
        }

        isLoading = false
    }

    func killProcess(_ process: ListeningProcess, force: Bool = false) {
        do {
            try killer.kill(pid: process.pid, force: force)
            Task {
                try? await Task.sleep(nanoseconds: 500_000_000)
                await refresh()
            }
        } catch {
            errorMessage = error.localizedDescription
            showError = true
        }
    }

    func forceKillProcess(_ process: ListeningProcess) {
        Task {
            do {
                try await killer.forceKillAfterDelay(pid: process.pid, delay: 2.0)
                await refresh()
            } catch {
                errorMessage = error.localizedDescription
                showError = true
            }
        }
    }
}
