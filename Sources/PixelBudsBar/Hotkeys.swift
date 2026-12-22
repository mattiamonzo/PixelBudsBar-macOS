import AppKit
import KeyboardShortcuts
import Maestro
import SwiftUI

extension KeyboardShortcuts.Name {
    static let cycleAnc = Self("cycleAnc")
    static let toggleConversationDetection = Self("toggleConversationDetection")
}

@MainActor
enum Hotkeys {
    static func register(model: BudsViewModel) {
        KeyboardShortcuts.onKeyUp(for: .cycleAnc) { [weak model] in
            guard let model, model.showsLiveData, let snap = model.snapshot else { return }
            var order: [MaestroPw_AncState] = []
            if let loop = snap.ancGestureLoop {
                if loop.active { order.append(.active) }
                if snap.supportsAdaptiveAnc && loop.adaptive { order.append(.adaptive) }
                if loop.aware { order.append(.aware) }
                if loop.off { order.append(.off) }
            }
            if order.isEmpty {
                order = snap.supportsAdaptiveAnc ? [.active, .adaptive, .aware, .off] : [.active, .aware, .off]
            }
            let next: MaestroPw_AncState
            if let idx = order.firstIndex(of: snap.anc) {
                next = order[(idx + 1) % order.count]
            } else {
                next = order[0]
            }
            model.setAnc(next)
        }

        KeyboardShortcuts.onKeyUp(for: .toggleConversationDetection) { [weak model] in
            guard let model, model.showsLiveData, let snap = model.snapshot else { return }
            let current = snap.conversationDetection ?? false
            model.setConversationDetection(!current)
        }
    }
}

/// Native SwiftUI shortcut recorder that avoids KeyboardShortcuts.RecorderCocoa / NSSearchField
/// gesture-recognizer bugs on macOS.
struct HotkeyRecorderRow: View {
    let title: String
    let name: KeyboardShortcuts.Name

    @State private var shortcut: KeyboardShortcuts.Shortcut?
    @State private var isRecording = false
    @State private var monitor: Any?

    init(_ title: String, name: KeyboardShortcuts.Name) {
        self.title = title
        self.name = name
        _shortcut = State(initialValue: KeyboardShortcuts.getShortcut(for: name))
    }

    var body: some View {
        LabeledContent(title) {
            HStack(spacing: 6) {
                Button {
                    if isRecording { stopRecording() } else { startRecording() }
                } label: {
                    Text(labelText)
                        .frame(minWidth: 110)
                        .foregroundStyle(isRecording ? Color.accentColor : (shortcut == nil ? .secondary : .primary))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                if shortcut != nil && !isRecording {
                    Button {
                        KeyboardShortcuts.reset(name)
                        shortcut = nil
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help(String(localized: "Clear shortcut"))
                }
            }
        }
        .onAppear {
            shortcut = KeyboardShortcuts.getShortcut(for: name)
        }
        .onDisappear {
            stopRecording()
        }
    }

    private var labelText: String {
        if isRecording { return String(localized: "Press shortcut…") }
        if let shortcut { return shortcut.description }
        return String(localized: "Record Shortcut")
    }

    private func startRecording() {
        stopRecording()
        isRecording = true
        KeyboardShortcuts.disable(name)
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            // Esc cancels recording
            if event.keyCode == 53 && event.modifierFlags.intersection(.deviceIndependentFlagsMask).isEmpty {
                stopRecording()
                return nil
            }
            if let recorded = KeyboardShortcuts.Shortcut(event: event) {
                KeyboardShortcuts.setShortcut(recorded, for: name)
                shortcut = recorded
                stopRecording()
                return nil
            }
            return event
        }
    }

    private func stopRecording() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
        isRecording = false
        KeyboardShortcuts.enable(name)
    }
}
