import SwiftUI

/// What the panel shows. AppDelegate fills it in and handles the actions.
final class PanelModel: ObservableObject {
    struct Mic: Identifiable, Equatable {
        let id: String
        let name: String
        let symbol: String
    }

    @Published var deviceName = ""
    @Published var connected = false
    @Published var reconnecting = false
    @Published var muted = false
    @Published var warnings: [String] = []
    @Published var mics: [Mic] = []
    @Published var lockedMic: String?
    @Published var lockedMicMissing = false
    @Published var autoFix = true
    @Published var startAtLogin = false

    var onReconnect: () -> Void = {}
    var onToggleMute: () -> Void = {}
    var onLockMic: (String?) -> Void = { _ in }
    var onToggleAutoFix: () -> Void = {}
    var onToggleLogin: () -> Void = {}
}

/// The top part of the menu: status, two main buttons, mic choice and settings.
/// It has no background of its own, so the menu's own material shows through.
struct PanelView: View {
    static let width: CGFloat = 300
    @ObservedObject var model: PanelModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            HStack(spacing: 8) {
                Tile(symbol: "arrow.triangle.2.circlepath", title: "Reconnect",
                     detail: model.reconnecting ? "Working…" : "⌃⌥⌘A",
                     tint: model.reconnecting ? .accentColor : nil, action: model.onReconnect)
                    .disabled(model.reconnecting)
                Tile(symbol: model.muted ? "mic.slash.fill" : "mic.fill", title: "Mute mic",
                     detail: model.muted ? "On, all apps" : "Off",
                     tint: model.muted ? .red : nil, action: model.onToggleMute)
                    .accessibilityAddTraits(model.muted ? .isSelected : [])
            }
            ForEach(model.warnings, id: \.self) { text in
                Label(text, systemImage: "exclamationmark.triangle.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Divider()
            micList
            Divider()
            VStack(spacing: 8) {
                setting("Auto-fix broken sound", model.autoFix, model.onToggleAutoFix)
                    .help("Checks after wake, unlock and connect, and reconnects only if something looks broken")
                setting("Start at login", model.startAtLogin, model.onToggleLogin)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .frame(width: Self.width)
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "airpodsmax")
                .font(.system(size: 20))
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(model.deviceName).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                HStack(spacing: 5) {
                    Circle().fill(model.connected ? Color.green : Color.secondary).frame(width: 6, height: 6)
                    Text(model.connected ? "Connected" : "Not connected")
                        .font(.system(size: 11)).foregroundStyle(.secondary)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var micList: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Lock microphone to")
                .font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                .padding(.bottom, 2)
            MicRow(symbol: "lock.open.fill", name: "Off (macOS decides)", selected: model.lockedMic == nil) {
                model.onLockMic(nil)
            }
            ForEach(model.mics) { mic in
                MicRow(symbol: mic.symbol, name: mic.name, selected: model.lockedMic == mic.id) {
                    model.onLockMic(mic.id)
                }
            }
            if model.lockedMicMissing {
                MicRow(symbol: "clock.fill", name: "Locked mic not connected", selected: true) {}
                    .disabled(true)
            }
        }
    }

    private func setting(_ title: String, _ on: Bool, _ action: @escaping () -> Void) -> some View {
        Toggle(title, isOn: Binding(get: { on }, set: { _ in action() }))
            .toggleStyle(PanelSwitch())
    }
}

/// Not `@State`: that is a macro in newer SDKs, and the Command Line Tools can't build it without Xcode.
private final class Hover: ObservableObject {
    @Published var on = false
}

private struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.6 : 1)
    }
}

private struct Tile: View {
    let symbol: String
    let title: String
    let detail: String
    let tint: Color?
    let action: () -> Void
    @StateObject private var hover = Hover()

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: symbol)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(tint == nil ? Color.primary : Color.white)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(tint ?? Color.primary.opacity(0.12)))
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.system(size: 12, weight: .semibold))
                    Text(detail).font(.system(size: 10.5)).foregroundStyle(.secondary)
                }
                .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(8)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.primary.opacity(hover.on ? 0.11 : 0.06)))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .onHover { hover.on = $0 }
    }
}

private struct MicRow: View {
    let symbol: String
    let name: String
    let selected: Bool
    let action: () -> Void
    @StateObject private var hover = Hover()

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: symbol)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(selected ? Color.white : Color.primary)
                    .frame(width: 24, height: 24)
                    .background(Circle().fill(selected ? Color.accentColor : Color.primary.opacity(0.12)))
                Text(name).font(.system(size: 13)).lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.vertical, 3)
            .padding(.horizontal, 6)
            .background(RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(Color.primary.opacity(hover.on ? 0.08 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .padding(.horizontal, -6)
        .onHover { hover.on = $0 }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Looks like a small system switch. The real one is drawn grey inside a menu,
/// because a menu's window is never the active window.
private struct PanelSwitch: ToggleStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack {
                configuration.label.font(.system(size: 13))
                Spacer()
                Capsule()
                    .fill(configuration.isOn ? Color.accentColor : Color.primary.opacity(0.18))
                    .frame(width: 30, height: 18)
                    .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                        Circle().fill(.white).shadow(color: .black.opacity(0.2), radius: 1, y: 0.5).padding(2)
                    }
                    .animation(reduceMotion ? nil : .spring(response: 0.25, dampingFraction: 1), value: configuration.isOn)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(configuration.isOn ? "On" : "Off")
    }
}
