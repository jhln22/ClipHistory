import Carbon.HIToolbox
import Combine
import Foundation

/// User preferences shared by the menu bar app, history panel, and settings page.
final class AppSettings: ObservableObject {
    static let historyLimitOptions = [100, 200, 500, 1_000]

    private enum Key {
        static let launchAtLogin = "settings.launchAtLogin"
        static let monitoringEnabled = "settings.monitoringEnabled"
        static let menuBarIconVisible = "settings.menuBarIconVisible"
        static let historyLimit = "settings.historyLimit"
        static let captureText = "settings.captureText"
        static let captureImages = "settings.captureImages"
        static let captureFiles = "settings.captureFiles"
        static let excludedApps = "settings.excludedApps"
        static let hotKeyCode = "settings.hotKeyCode"
        static let hotKeyModifiers = "settings.hotKeyModifiers"
        static let compactRows = "settings.compactRows"
        static let windowHeight = "settings.windowHeight"
    }

    @Published var launchAtLogin = AppSettings.bool(forKey: Key.launchAtLogin, default: false) {
        didSet { UserDefaults.standard.set(launchAtLogin, forKey: Key.launchAtLogin) }
    }
    @Published var monitoringEnabled = AppSettings.bool(forKey: Key.monitoringEnabled, default: true) {
        didSet { UserDefaults.standard.set(monitoringEnabled, forKey: Key.monitoringEnabled) }
    }
    @Published var menuBarIconVisible = AppSettings.bool(forKey: Key.menuBarIconVisible, default: true) {
        didSet { UserDefaults.standard.set(menuBarIconVisible, forKey: Key.menuBarIconVisible) }
    }
    @Published var historyLimit = AppSettings.historyLimit() {
        didSet { UserDefaults.standard.set(historyLimit, forKey: Key.historyLimit) }
    }
    @Published var captureText = AppSettings.bool(forKey: Key.captureText, default: true) {
        didSet { UserDefaults.standard.set(captureText, forKey: Key.captureText) }
    }
    @Published var captureImages = AppSettings.bool(forKey: Key.captureImages, default: true) {
        didSet { UserDefaults.standard.set(captureImages, forKey: Key.captureImages) }
    }
    @Published var captureFiles = AppSettings.bool(forKey: Key.captureFiles, default: true) {
        didSet { UserDefaults.standard.set(captureFiles, forKey: Key.captureFiles) }
    }
    @Published var excludedAppsText = UserDefaults.standard.string(forKey: Key.excludedApps) ?? "" {
        didSet { UserDefaults.standard.set(excludedAppsText, forKey: Key.excludedApps) }
    }
    @Published var hotKeyCode = AppSettings.uint32(forKey: Key.hotKeyCode, default: UInt32(kVK_ANSI_V)) {
        didSet { UserDefaults.standard.set(Int(hotKeyCode), forKey: Key.hotKeyCode) }
    }
    @Published var hotKeyModifiers = AppSettings.uint32(
        forKey: Key.hotKeyModifiers,
        default: UInt32(cmdKey | shiftKey)
    ) {
        didSet { UserDefaults.standard.set(Int(hotKeyModifiers), forKey: Key.hotKeyModifiers) }
    }
    @Published var compactRows = AppSettings.bool(forKey: Key.compactRows, default: true) {
        didSet { UserDefaults.standard.set(compactRows, forKey: Key.compactRows) }
    }
    @Published var windowHeight = AppSettings.windowHeight() {
        didSet { UserDefaults.standard.set(windowHeight, forKey: Key.windowHeight) }
    }

    @Published var recordingHotKey = false

    // Runtime messages are intentionally not persisted.
    @Published var loginStatusMessage: String?
    @Published var hotKeyStatusMessage: String?

    var excludedBundleIdentifiers: Set<String> {
        Set(excludedAppsText
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
            .filter { !$0.isEmpty })
    }

    func shouldCapture(_ kind: ClipKind) -> Bool {
        switch kind {
        case .text: return captureText
        case .image: return captureImages
        case .file: return captureFiles
        }
    }

    var hotKeyDisplayString: String {
        var result = ""
        if hotKeyModifiers & UInt32(controlKey) != 0 { result += "⌃" }
        if hotKeyModifiers & UInt32(optionKey) != 0 { result += "⌥" }
        if hotKeyModifiers & UInt32(shiftKey) != 0 { result += "⇧" }
        if hotKeyModifiers & UInt32(cmdKey) != 0 { result += "⌘" }
        return result + Self.keyName(for: hotKeyCode)
    }

    private static func bool(forKey key: String, default fallback: Bool) -> Bool {
        UserDefaults.standard.object(forKey: key) as? Bool ?? fallback
    }

    private static func integer(forKey key: String, default fallback: Int) -> Int {
        guard UserDefaults.standard.object(forKey: key) != nil else { return fallback }
        return UserDefaults.standard.integer(forKey: key)
    }

    private static func historyLimit() -> Int {
        let value = integer(forKey: Key.historyLimit, default: 200)
        return historyLimitOptions.contains(value) ? value : 200
    }

    private static func windowHeight() -> Int {
        min(max(integer(forKey: Key.windowHeight, default: 598), 420), 800)
    }

    private static func uint32(forKey key: String, default fallback: UInt32) -> UInt32 {
        guard UserDefaults.standard.object(forKey: key) != nil else { return fallback }
        let value = UserDefaults.standard.integer(forKey: key)
        guard value >= 0, let converted = UInt32(exactly: value) else { return fallback }
        return converted
    }

    private static func keyName(for keyCode: UInt32) -> String {
        let names: [UInt32: String] = [
            0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X",
            8: "C", 9: "V", 11: "B", 12: "Q", 13: "W", 14: "E", 15: "R",
            16: "Y", 17: "T", 18: "1", 19: "2", 20: "3", 21: "4", 22: "6",
            23: "5", 24: "=", 25: "9", 26: "7", 27: "-", 28: "8", 29: "0",
            30: "]", 31: "O", 32: "U", 33: "[", 34: "I", 35: "P", 36: "↩",
            37: "L", 38: "J", 40: "K", 45: "N", 46: "M", 47: ".", 48: "Tab",
            49: "Space", 51: "⌫", 53: "Esc", 123: "←", 124: "→", 125: "↓", 126: "↑"
        ]
        return names[keyCode] ?? "Key \(keyCode)"
    }
}
