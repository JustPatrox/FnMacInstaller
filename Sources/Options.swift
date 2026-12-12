import AppKit

// Curated feature sets implemented by the same current runtime. Historical
// references describe behavior, not byte-for-byte historical releases.
enum FnMacCompatibilityProfile: String, CaseIterable {
    case recommended, classic, legacy161 = "legacy-1.6.1", legacy162 = "legacy-1.6.2", legacy163 = "legacy-1.6.3", legacy164 = "legacy-1.6.4", continueRun = "continue-run"
    static let key = "CompatibilityProfile"
    var title: String {
        switch self {
        case .recommended: return "Recommended (current)"
        case .classic: return "Classic (1.6.0-style)"
        case .legacy161: return "1.6.1 (Temporary)"
        case .legacy162: return "1.6.2 (Temporary)"
        case .legacy163: return "1.6.3 (Temporary)"
        case .legacy164: return "1.6.4 (Temporary)"
        case .continueRun: return "Continue Run (1.6.5-style)"
        }
    }
    var detail: String {
        switch self {
        case .recommended: return "Adds the latest compatibility improvements."
        case .classic: return "Adds the core Mac compatibility feature set."
        case .legacy161: return "Adds the 1.6.1-style window refresh and native title-bar method for temporary testing."
        case .legacy162: return "Adds the 1.6.2-style window refresh and native title-bar method for temporary testing."
        case .legacy163: return "Adds the 1.6.3-style window refresh and transparent title-bar overlay for temporary testing."
        case .legacy164: return "Adds the 1.6.4-style window refresh method for temporary compatibility testing."
        case .continueRun: return "Adds the Continue Run / Infinites transition fix."
        }
    }
    var historicalWindowVersion: String? {
        switch self {
        case .legacy161: return "1.6.1"
        case .legacy162: return "1.6.2"
        case .legacy163: return "1.6.3"
        case .legacy164: return "1.6.4"
        default: return nil
        }
    }
    var legacyNativeTitleBar: Bool { self == .legacy161 || self == .legacy162 }
    var movieFallback: Bool { self == .recommended || self == .continueRun }
    static func selected(in store: UserDefaults) -> Self {
        Self(rawValue: store.string(forKey: key) ?? "") ?? .recommended
    }
    static func select(_ profile: Self, in store: UserDefaults) {
        store.set(profile.rawValue, forKey: key); store.synchronize()
    }
    func environment(framePacing _: Bool) -> [String: String] {
        ["FNMAC_COMPATIBILITY_PROFILE": rawValue,
         "FNMAC_CONTINUE_RUN": movieFallback ? "1" : "0",
         "FNMAC_WINDOW_REFRESH_POLICY": historicalWindowVersion ?? "current",
         "FNMAC_TITLEBAR_POLICY": legacyNativeTitleBar ? "legacy-native" : "overlay",
         "FNMAC_FRAME_PACING": "0"]
    }
}

enum FnMacOptions {
    static let domain = "local.fnmacinstaller.options"
    static let titleBarKey = "ShowFortniteTitleBar"
    static let unfocusedKey = "KeepRunningWhenUnfocused"
    static let discordRPCKey = "DiscordRichPresenceEnabled"
    static let framePacingKey = "RecommendedFramePacingEnabled"
    static let untestedIPAKey = "AllowUntestedFortniteIPAs"
    static let keepPreviousAppKey = "KeepPreviousAppOnReplacement"
    static let settingsExplanation = "Installation options apply to the next install. Game options apply the next time you open Fortnite."
    // Foundation rejects opening the current app's own identifier as a suite.
    // In the Fortnite launcher that identifier is also the legacy options domain.
    static func preferenceStore(named name:String,
                                applicationID:String? = Bundle.main.bundleIdentifier,
                                standard:UserDefaults = .standard,
                                makeSuite:(String)->UserDefaults? = {UserDefaults(suiteName:$0)}) -> UserDefaults {
        if name == applicationID {return standard}
        return makeSuite(name) ?? standard
    }
    static var legacyDefaults: UserDefaults { preferenceStore(named:"local.fnmacinstaller.fortnite") }
    static var defaults: UserDefaults {
        let store=preferenceStore(named:domain)
        prepareDefaults(in:store,legacy:legacyDefaults)
        return store
    }
    struct Definition {
        let key: String
        let section: String
        let title: String
        let detail: String
        let defaultValue: Bool
    }
    // Additional settings belong here; the window builds its sections/rows from this list.
    static let definitions = [Definition(key: untestedIPAKey, section: "Installation",
        title: "Allow untested Fortnite IPAs (experimental)",
        detail: "Try newer or unrecognized Fortnite builds before an installer update. Compatibility is not guaranteed. ARM64, encryption, platform and unique patch-location checks still apply. Off uses tested builds only.", defaultValue: false),
        Definition(key: keepPreviousAppKey, section: "Installation",
        title: "Keep previous app when replacing",
        detail: "Keep the previous Fortnite.app after a successful replacement. This can use several GB. Off removes it after verification; failed replacements still restore the original app.", defaultValue: false),
        Definition(key: titleBarKey, section: "Fortnite Window",
        title: "Show macOS title bar and window buttons",
        detail: "Control the title and red, yellow and green buttons. Modern profiles overlay them; temporary 1.6.1/1.6.2 use their original reserved title area. Off hides them.", defaultValue: true),
        Definition(key: unfocusedKey, section: "Fortnite Window",
        title: "Keep running when switching apps in fullscreen",
        detail: "Keep the game running when another app or Space is in front. The cursor and keyboard remain with the active app. Hiding, minimizing, locking and system sleep retain normal behavior. Requires reopening Fortnite.", defaultValue: true),
        Definition(key: discordRPCKey, section: "Discord",
        title: "Enable Discord Rich Presence",
        detail: "Show your current game mode and lobby or match status in Discord while Fortnite is running.", defaultValue: true)]
    static func prepareDefaults(in store:UserDefaults, legacy:UserDefaults?) {
        var changed=false
        for definition in definitions where store.object(forKey:definition.key) as? Bool == nil {
            let previous = definition.key == discordRPCKey ? legacy?.object(forKey:discordRPCKey) as? Bool : nil
            store.set(previous ?? definition.defaultValue,forKey:definition.key)
            changed=true
        }
        if changed {store.synchronize()}
    }
    static func set(_ value:Bool, key:String, in store:UserDefaults, legacy:UserDefaults?) {
        guard definitions.contains(where:{$0.key == key}) else {return}
        store.set(value,forKey:key);store.synchronize()
        // Older installed launchers already understand this preference. Keep
        // their next-launch behavior consistent with the new Options checkbox.
        if key == discordRPCKey {legacy?.set(value,forKey:key);legacy?.synchronize()}
    }
    static func reset(in store:UserDefaults, legacy:UserDefaults?) {
        for definition in definitions {set(definition.defaultValue,key:definition.key,in:store,legacy:legacy)}
        FnMacCompatibilityProfile.select(.recommended, in: store)
    }
    static func value(_ definition: Definition, in store: UserDefaults = defaults) -> Bool {
        store.object(forKey: definition.key) as? Bool ?? definition.defaultValue
    }
    static var showTitleBar: Bool { value(definitions.first{$0.key == titleBarKey}!) }
    static var keepPreviousApp: Bool { value(definitions.first{$0.key == keepPreviousAppKey}!) }
    static var allowUntestedIPAs: Bool { value(definitions.first{$0.key == untestedIPAKey}!) }
    static func discordRPCEnabled(arguments:[String], in store:UserDefaults = defaults) -> Bool {
        !arguments.contains("--no-discord-rpc") && value(definitions.first{$0.key == discordRPCKey}!,in:store)
    }
    static var launchEnvironment: [String: String] {
        launchEnvironment(in: defaults)
    }
    static func launchEnvironment(in store:UserDefaults) -> [String:String] {
        var environment = FnMacCompatibilityProfile.selected(in: store).environment(framePacing:false)
        environment["FNMAC_SHOW_TITLEBAR"] = value(definitions.first{$0.key == titleBarKey}!, in: store) ? "1" : "0"
        return environment
    }
    static let borderlessKey = "fnmactweak.borderlessWindowEnabled"
    static func gameArguments(launchArguments: [String] = Array(CommandLine.arguments.dropFirst())) -> [String] {
        var arguments = ["-ApplePersistenceIgnoreState", "YES", "-windowed"]
        if let index = launchArguments.lastIndex(of: "-" + borderlessKey), index + 1 < launchArguments.count {
            let value = launchArguments[index + 1].uppercased()
            if ["YES", "NO", "1", "0", "TRUE", "FALSE"].contains(value) {
                arguments += ["-" + borderlessKey, ["YES", "1", "TRUE"].contains(value) ? "YES" : "NO"]
            }
        }
        return arguments
    }
}

private final class OptionsDocumentView: NSView {
    override var isFlipped: Bool { true }
}

final class OptionsWindowController: NSWindowController {
    private var controls: [String: NSButton] = [:]
    private var resetAdditional:(()->Void)?
    private let store: UserDefaults
    private let legacyStore: UserDefaults?
    init(store: UserDefaults = FnMacOptions.defaults, legacyStore:UserDefaults? = FnMacOptions.legacyDefaults, embedded:Bool = false, leadingView:NSView? = nil, additionalView:NSView? = nil, onReset:(()->Void)? = nil) {
        self.store = store
        self.legacyStore=legacyStore
        self.resetAdditional=onReset
        FnMacOptions.prepareDefaults(in:store,legacy:legacyStore)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 520, height: 420),
                              styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
        super.init(window: window)
        window.title = "Options"
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 460, height: 300)
        window.setFrameAutosaveName("FnMacInstallerOptions")
        window.center()
        let content = NSView(); window.contentView = content
        let margin:CGFloat = embedded ? 0 : 24
        let heading = NSTextField(labelWithString: "Options")
        heading.font = .systemFont(ofSize: 23, weight: .semibold)
        let explanation = NSTextField(wrappingLabelWithString: FnMacOptions.settingsExplanation)
        explanation.textColor = .secondaryLabelColor
        explanation.font = .systemFont(ofSize: 12)
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        let rows = NSStackView()
        rows.orientation = .vertical; rows.alignment = .leading; rows.spacing = 12
        rows.distribution = .gravityAreas
        // Keep every section at its natural height. Extra viewport space belongs
        // below the settings, never between the sections or inside a row.
        rows.setHuggingPriority(.required, for: .vertical)
        let document = OptionsDocumentView()
        document.addSubview(rows)
        scroll.documentView = document
        if let leadingView {
            rows.addView(leadingView, in: .top)
            leadingView.widthAnchor.constraint(equalTo: rows.widthAnchor).isActive = true
        }
        var section: String?
        for definition in FnMacOptions.definitions {
            if section != definition.section {
                let label = NSTextField(labelWithString: definition.section)
                label.font = .systemFont(ofSize: 13, weight: .bold)
                rows.addView(label, in: .top); section = definition.section
            }
            let button = NSButton(checkboxWithTitle: definition.title, target: self, action: #selector(changed(_:)))
            button.identifier = NSUserInterfaceItemIdentifier(definition.key)
            button.setAccessibilityIdentifier("options." + definition.key)
            button.state = FnMacOptions.value(definition, in: store) ? .on : .off
            button.toolTip = definition.detail
            button.font = .systemFont(ofSize:13,weight:.bold)
            let detail = NSTextField(wrappingLabelWithString: definition.detail)
            detail.font = .systemFont(ofSize: 12); detail.textColor = .secondaryLabelColor
            let row = NSStackView(views: [button, detail]); row.orientation = .vertical; row.alignment = .leading; row.spacing = 5
            row.setHuggingPriority(.required, for: .vertical)
            rows.addView(row, in: .top)
            row.widthAnchor.constraint(equalTo: rows.widthAnchor).isActive = true
            detail.widthAnchor.constraint(equalTo: row.widthAnchor).isActive = true
            controls[definition.key] = button
        }
        if let additionalView {
            rows.addView(additionalView,in:.top)
            additionalView.widthAnchor.constraint(equalTo:rows.widthAnchor).isActive=true
        }
        let reset = NSButton(title: "Reset to Defaults", target: self, action: #selector(resetDefaults))
        reset.bezelStyle = .rounded
        let done = NSButton(title: "Done", target: self, action: #selector(done))
        done.bezelStyle = .rounded; done.keyEquivalent = "\r"
        for view in [heading, explanation, scroll, reset, done] { content.addSubview(view); view.translatesAutoresizingMaskIntoConstraints = false }
        if embedded {heading.isHidden=true;explanation.isHidden=true;done.isHidden=true;done.keyEquivalent=""}
        rows.translatesAutoresizingMaskIntoConstraints = false
        document.translatesAutoresizingMaskIntoConstraints = false
        // Prefer the viewport height; grow the document only when its rows
        // need scrolling. Give its height a preferred, compact solution.
        let viewportHeight = document.heightAnchor.constraint(equalTo: scroll.contentView.heightAnchor)
        viewportHeight.priority = .defaultLow
        NSLayoutConstraint.activate([
            viewportHeight,
            heading.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: margin), heading.topAnchor.constraint(equalTo: content.topAnchor, constant: 20),
            explanation.leadingAnchor.constraint(equalTo: heading.leadingAnchor), explanation.topAnchor.constraint(equalTo: heading.bottomAnchor, constant: 7), explanation.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -margin),
            scroll.leadingAnchor.constraint(equalTo: heading.leadingAnchor), scroll.trailingAnchor.constraint(equalTo: explanation.trailingAnchor), embedded ? scroll.topAnchor.constraint(equalTo:content.topAnchor) : scroll.topAnchor.constraint(equalTo: explanation.bottomAnchor, constant: 25), scroll.bottomAnchor.constraint(equalTo: done.topAnchor, constant: -22),
            document.widthAnchor.constraint(equalTo: scroll.contentView.widthAnchor),
            document.heightAnchor.constraint(greaterThanOrEqualTo: scroll.contentView.heightAnchor),
            rows.leadingAnchor.constraint(equalTo: document.leadingAnchor), rows.trailingAnchor.constraint(equalTo: document.trailingAnchor),
            rows.topAnchor.constraint(equalTo: document.topAnchor), rows.bottomAnchor.constraint(lessThanOrEqualTo: document.bottomAnchor),
            reset.leadingAnchor.constraint(equalTo: heading.leadingAnchor), reset.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -18),
            done.trailingAnchor.constraint(equalTo: explanation.trailingAnchor), done.bottomAnchor.constraint(equalTo: reset.bottomAnchor), done.widthAnchor.constraint(greaterThanOrEqualToConstant: 80)
        ])
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }
    var settingsStartAtTop: Bool {
        guard let content = window?.contentView else { return false }
        content.layoutSubtreeIfNeeded()
        guard let scroll = content.subviews.compactMap({ $0 as? NSScrollView }).first,
              let document = scroll.documentView,
              let rows = document.subviews.first as? NSStackView,
              let first = rows.views(in: .top).first else { return false }
        let frame = first.convert(first.bounds, to: scroll.contentView)
        let gap = scroll.contentView.isFlipped ? frame.minY - scroll.contentView.bounds.minY
                                             : scroll.contentView.bounds.maxY - frame.maxY
        return abs(gap) < 2
    }
    @objc private func changed(_ sender: NSButton) {
        guard let key = sender.identifier?.rawValue, FnMacOptions.definitions.contains(where: { $0.key == key }) else { return }
        FnMacOptions.set(sender.state == .on,key:key,in:store,legacy:legacyStore)
    }
    @objc private func resetDefaults() {
        FnMacOptions.reset(in:store,legacy:legacyStore)
        for definition in FnMacOptions.definitions {controls[definition.key]?.state = definition.defaultValue ? .on : .off}
        resetAdditional?()
    }
    @objc private func done() { close() }
}
