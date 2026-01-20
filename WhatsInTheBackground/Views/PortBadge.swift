import SwiftUI

struct PortBadge: View {
    let port: ListeningPort

    private var backgroundColor: Color {
        port.isIPv6 ? .purple.opacity(0.2) : .blue.opacity(0.2)
    }

    private var foregroundColor: Color {
        port.isIPv6 ? .purple : .blue
    }

    var body: some View {
        Text("\(port.port)")
            .font(.system(.caption, design: .monospaced))
            .fontWeight(.medium)
            .foregroundColor(foregroundColor)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(backgroundColor)
            .clipShape(Capsule())
            .help("\(port.displayAddress):\(port.port) (\(port.isIPv6 ? "IPv6" : "IPv4"))")
    }
}

struct PortBadgeList: View {
    let ports: [ListeningPort]

    var body: some View {
        HStack(spacing: 4) {
            ForEach(ports) { port in
                PortBadge(port: port)
            }
        }
    }
}
