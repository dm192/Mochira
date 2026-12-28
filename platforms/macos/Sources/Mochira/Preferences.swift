import SwiftUI
import ServiceManagement

final class Preferences: ObservableObject {
    static let sizes = [16, 20, 24, 28, 32, 40, 48]
    static let languages = [("", ""), ("en", "English"), ("zh-Hans", "简体中文"),
                            ("zh-Hant", "繁體中文"), ("ja", "日本語"), ("ko", "한국어")]
    private let store = UserDefaults.standard
    var change: ((String) -> Void)?
    @Published var theme = false { didSet { save("theme", theme) } }
    @Published var feedback = true { didSet { save("feedback", feedback) } }
    @Published var animationMode: AnimationMode = .automatic {
        didSet { save("animationMode", animationMode.rawValue) }
    }
    @Published var animationStatus: AnimationStatus = .highlight

    var statusText: String {
        if !feedback { return text("animationOff") }
        switch animationStatus {
        case .native: return text("native")
        case .image: return text("image")
        case .unmatched: return text("animationUnmatched")
        case .failed: return text("animationFailed")
        case .highlight:
            if animationMode == .highlight { return text("highlight") }
            if animationMode == .image { return text(theme ? "animationWaiting" : "animationNeedsTheme") }
            return text("animationUnverified")
        }
    }
    @Published var size = 24 { didSet { save("size", size) } }
    @Published var intensity = 1.0 { didSet { save("intensity", intensity) } }
    @Published var speed = 1.0 { didSet { save("speed", speed) } }
    @Published var rgb = 0xff66aa { didSet { save("rgb", rgb) } }
    @Published var language = "" { didSet { save("language", language) } }
    @Published var login = false

    init() {
        // The system theme is opt-in. Feedback can start without touching
        // WindowServer registrations or launching a theme helper.
        store.register(defaults: ["feedback": true, "size": 24,
                                  "intensity": 1.0, "speed": 1.0, "rgb": 0xff66aa])
        theme = store.bool(forKey: "theme")
        feedback = store.bool(forKey: "feedback")
        animationMode = AnimationMode.saved(store.string(forKey: "animationMode"),
                                            legacyShrink: store.object(forKey: "shrink") as? Bool)
        let saved = store.integer(forKey: "size")
        size = Self.sizes.contains(saved) ? saved : 24
        intensity = min(1, max(0, store.double(forKey: "intensity")))
        speed = min(2, max(0.5, store.double(forKey: "speed")))
        rgb = store.integer(forKey: "rgb")
        language = store.string(forKey: "language") ?? ""
        refreshLogin()
    }

    func desktopStatus(running: Bool, active: Bool) -> [String: Any] {
        refreshLogin()
        let installed = FileManager.default.fileExists(atPath: DesktopService.catalog.path)
        return ["protocol": 1, "running": running, "enabled": running && feedback,
                "auto": login, "active": active, "installed": installed, "managed": installed,
                "canApply": installed, "canRestore": active, "size": size, "sizes": Self.sizes,
                "mode": animationMode.rawValue, "effective": statusText, "intensity": intensity,
                "speed": speed, "rgb": rgb]
    }

    func refreshLogin() {
        login = SMAppService.mainApp.status == .enabled
    }

    private func save(_ key: String, _ value: Any) {
        store.set(value, forKey: key)
        change?(key)
    }

    var bundle: Bundle {
        guard !language.isEmpty, let path = Bundle.main.path(forResource: language, ofType: "lproj"),
              let selected = Bundle(path: path) else { return .main }
        return selected
    }

    func text(_ key: String) -> String {
        bundle.localizedString(forKey: key, value: nil, table: nil)
    }

    var color: Color {
        get {
            Color(.sRGB, red: Double(rgb >> 16 & 255) / 255, green: Double(rgb >> 8 & 255) / 255,
                  blue: Double(rgb & 255) / 255)
        }
        set {
            guard let c = NSColor(newValue).usingColorSpace(.sRGB) else { return }
            rgb = Int((c.redComponent * 255).rounded()) << 16 |
                  Int((c.greenComponent * 255).rounded()) << 8 | Int((c.blueComponent * 255).rounded())
        }
    }
}

struct PreferencesView: View {
    @ObservedObject var prefs: Preferences
    let setLogin: (Bool) -> Void
    let catalog: CursorCatalog?
    @State private var preview = false

    // Preview uses bundled artwork only. Changing the preview animation
    // must never register a cursor with WindowServer.
    private func sample(_ key: String) -> some View {
        let size = CGFloat(prefs.size)
        return Group {
            if let data = catalog?.assets[key]?.images.last, let image = NSImage(data: data) {
                Image(nsImage: image).resizable().interpolation(.high)
                    .background(prefs.color.opacity(preview ? prefs.intensity : 0)
                        .mask(Image(nsImage: image).resizable()))
                    .frame(width: size, height: size)
                    .scaleEffect(preview && [.image, .native].contains(prefs.animationStatus) ? 0.9 : 1)
            }
        }.frame(width: 52, height: 56)
    }

    var body: some View {
        Form {
            Section {
                Toggle(prefs.text("cursors"), isOn: $prefs.theme)
                Text(prefs.text("macThemeHint"))
                    .font(.caption).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Picker(prefs.text("size"), selection: $prefs.size) {
                    ForEach(Preferences.sizes, id: \.self) { size in
                        Text(String(size)).tag(size)
                    }
                }.pickerStyle(.segmented)
                HStack(spacing: 0) {
                    ForEach(["default", "pointer", "text", "grab", "copy", "zoom-in"], id: \.self) { key in
                        sample(key)
                    }
                    Spacer()
                    Button(prefs.text("preview")) {
                        withAnimation(.easeOut(duration: 0.18 / prefs.speed)) { preview = true }
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35 / prefs.speed) {
                            withAnimation(.spring(response: 0.3 / prefs.speed, dampingFraction: 0.5)) { preview = false }
                        }
                    }
                }
            }
            Section {
                Toggle(prefs.text("feedback"), isOn: $prefs.feedback)
                Group {
                    Picker(prefs.text("animationMode"), selection: $prefs.animationMode) {
                        ForEach(AnimationMode.allCases, id: \.self) { mode in
                            Text(prefs.text(mode.rawValue)).tag(mode)
                        }
                    }
                    Text(prefs.text("animationActive") + " · " + prefs.statusText)
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    ColorPicker(prefs.text("color"), selection: $prefs.color, supportsOpacity: false)
                    LabeledContent(prefs.text("intensity")) {
                        Slider(value: $prefs.intensity, in: 0...1, step: 0.05).frame(width: 175)
                        Text(prefs.intensity.formatted(.percent)).monospacedDigit().frame(width: 56, alignment: .trailing)
                    }
                    LabeledContent(prefs.text("speed")) {
                        Slider(value: $prefs.speed, in: 0.5...2, step: 0.1).frame(width: 175)
                        Text(String(format: "%.1f×", prefs.speed)).monospacedDigit().frame(width: 56, alignment: .trailing)
                    }
                }.disabled(!prefs.feedback)
            }
            Section {
                Picker(prefs.text("language"), selection: $prefs.language) {
                    ForEach(Preferences.languages, id: \.0) { code, title in
                        Text(code.isEmpty ? prefs.text("auto") : title).tag(code)
                    }
                }
                Toggle(prefs.text("start"), isOn: Binding(get: { prefs.login }, set: setLogin))
            }
        }.formStyle(.grouped).frame(width: 510, height: 660)
    }
}
