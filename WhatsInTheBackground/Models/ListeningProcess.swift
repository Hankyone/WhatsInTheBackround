import Foundation
import AppKit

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
        ports.map { String($0.port) }.joined(separator: ", ")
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
