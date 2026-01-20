import Foundation
import AppKit

enum ProcessType: String, CaseIterable {
    case listeningOnPort = "Listening"
    case stuck = "Stuck"
}

struct ListeningPort: Identifiable, Hashable {
    let id = UUID()
    let port: Int
    let address: String
    let isIPv6: Bool

    var displayAddress: String {
        if address == "*" {
            return isIPv6 ? "[::]" : "0.0.0.0"
        }
        return address
    }
}

struct ParentProcess: Hashable {
    let pid: Int32
    let name: String
    let path: String?

    var displayName: String {
        if let path = path {
            let url = URL(fileURLWithPath: path)
            if path.contains(".app/") {
                let components = path.components(separatedBy: ".app/")
                if let appPath = components.first {
                    return URL(fileURLWithPath: appPath + ".app").deletingPathExtension().lastPathComponent
                }
            }
            return url.lastPathComponent
        }
        return name
    }

    var icon: NSImage {
        if let path = path {
            if path.contains(".app/") {
                let components = path.components(separatedBy: ".app/")
                if let appPath = components.first {
                    return NSWorkspace.shared.icon(forFile: appPath + ".app")
                }
            }
            return NSWorkspace.shared.icon(forFile: path)
        }
        return NSWorkspace.shared.icon(for: .unixExecutable)
    }
}

struct ListeningProcess: Identifiable {
    let id = UUID()
    let pid: Int32
    let name: String
    let user: String
    let executablePath: String?
    let commandLine: String?
    let workingDirectory: String?
    let parentProcess: ParentProcess?
    var ports: [ListeningPort]
    let processType: ProcessType
    let state: String?
    let startTime: String?

    init(
        pid: Int32,
        name: String,
        user: String,
        executablePath: String?,
        commandLine: String?,
        workingDirectory: String?,
        parentProcess: ParentProcess?,
        ports: [ListeningPort],
        processType: ProcessType = .listeningOnPort,
        state: String? = nil,
        startTime: String? = nil
    ) {
        self.pid = pid
        self.name = name
        self.user = user
        self.executablePath = executablePath
        self.commandLine = commandLine
        self.workingDirectory = workingDirectory
        self.parentProcess = parentProcess
        self.ports = ports
        self.processType = processType
        self.state = state
        self.startTime = startTime
    }

    var icon: NSImage {
        if let path = executablePath {
            if path.contains(".app/") {
                let components = path.components(separatedBy: ".app/")
                if let appPath = components.first {
                    return NSWorkspace.shared.icon(forFile: appPath + ".app")
                }
            }
            return NSWorkspace.shared.icon(forFile: path)
        }
        return NSWorkspace.shared.icon(for: .unixExecutable)
    }

    var displayPath: String {
        executablePath ?? "Unknown"
    }

    var displayName: String {
        if let cmd = commandLine, !cmd.isEmpty {
            let firstArg = cmd.components(separatedBy: " ").first ?? name
            return URL(fileURLWithPath: firstArg).lastPathComponent
        }
        return name
    }

    var displayWorkingDirectory: String? {
        guard let cwd = workingDirectory else { return nil }
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        if cwd.hasPrefix(home) {
            return "~" + cwd.dropFirst(home.count)
        }
        return cwd
    }

    var portsSummary: String {
        if ports.isEmpty {
            return processType == .stuck ? "Stuck" : "None"
        }
        return ports.map { String($0.port) }.joined(separator: ", ")
    }

    var stateDescription: String? {
        guard let state = state else { return nil }
        switch state {
        case _ where state.hasPrefix("U"):
            return "Uninterruptible (\(state))"
        case _ where state.hasPrefix("Z"):
            return "Zombie (\(state))"
        default:
            return state
        }
    }

    var isSystemProcess: Bool {
        if user == "root" || user.hasPrefix("_") {
            return true
        }

        let systemPaths = ["/System/", "/usr/libexec/", "/usr/sbin/"]
        if let path = executablePath {
            for systemPath in systemPaths {
                if path.hasPrefix(systemPath) {
                    return true
                }
            }
        }

        let systemProcessNames = [
            "ControlCenter", "WindowServer", "mDNSResponder", "airportd",
            "configd", "coreaudiod", "corebrightnessd", "launchd",
            "logd", "notifyd", "opendirectoryd", "powerd",
            "symptomsd", "syslogd", "UserEventAgent", "rapportd",
            "sharingd", "bluetoothd", "locationd", "remoted"
        ]
        if systemProcessNames.contains(name) {
            return true
        }

        return false
    }

    var groupKey: String {
        parentProcess?.displayName ?? "Other"
    }

    var workingDirectoryGroupKey: String {
        displayWorkingDirectory ?? "Unknown"
    }
}

enum GroupingMode: String, CaseIterable, Identifiable {
    case flat = "Flat"
    case byParent = "By Parent App"
    case byDirectory = "By Directory"

    var id: String { rawValue }
}
