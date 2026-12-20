import AppKit
import SwiftUI

enum AppearanceMode: String, CaseIterable, Identifiable {
case system
case light
case dark

static let storageKey = "pixelBudsBar.appearanceMode"

var id: String { rawValue }

var colorScheme: ColorScheme? {
    switch self {
    case .system: return nil
    case .light: return .light
    case .dark: return .dark
    }
}

var nsAppearance: NSAppearance? {
    switch self {
    case .system: return nil
    case .light: return NSAppearance(named: .aqua)
    case .dark: return NSAppearance(named: .darkAqua)
    }
}

var label: String {
    switch self {
    case .system: return String(localized: "System")
    case .light: return String(localized: "Light")
    case .dark: return String(localized: "Dark")
    }
}

static func current() -> AppearanceMode {
    let raw = UserDefaults.standard.string(forKey: storageKey) ?? Self.system.rawValue
    return AppearanceMode(rawValue: raw) ?? .system
}

func apply(to windows: [NSWindow?]) {
    UserDefaults.standard.set(rawValue, forKey: Self.storageKey)
    let app = nsAppearance
    NSApp.appearance = app
    for w in windows {
        w?.appearance = app
    }
}
}
