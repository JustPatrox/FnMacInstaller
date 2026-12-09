import AppKit

enum FnMacOptions {
    static let domain = "local.fnmacinstaller.options"
    static let titleBarKey = "ShowFortniteTitleBar"
    static let discordRPCKey = "DiscordRichPresenceEnabled"
    static let framePacingKey = "RecommendedFramePacingEnabled"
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
    static let definitions = [Definition(key: titleBarKey, section: "Fortnite Window",
        title: "Show macOS title bar and window buttons",
        detail: "Overlay the title and red, yellow and green buttons on the game. No background strip or blur. Off hides them.", defaultValue: true),
        Definition(key: discordRPCKey, section: "Discord",
        title: "Enable Discord Rich Presence",
        detail: "Show your current game mode and lobby or match status in Discord while Fortnite is running.", defaultValue: true),
        Definition(key: framePacingKey, section: "Performance",
        title: "Use recommended frame pacing (VSync)",
        detail: "Apply VSync at startup and cap lobby rendering at 60 FPS. Graphics and your match FPS setting stay unchanged; VSync can limit presentation to your display refresh rate. Off stops applying these settings.", defaultValue: true)]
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
    }
    static func value(_ definition: Definition, in store: UserDefaults = defaults) -> Bool {
        store.object(forKey: definition.key) as? Bool ?? definition.defaultValue
    }
    static var showTitleBar: Bool { value(definitions.first{$0.key == titleBarKey}!) }
    static func discordRPCEnabled(arguments:[String], in store:UserDefaults = defaults) -> Bool {
        !arguments.contains("--no-discord-rpc") && value(definitions.first{$0.key == discordRPCKey}!,in:store)
    }
    static var launchEnvironment: [String: String] {
        launchEnvironment(in: defaults)
    }
    static func launchEnvironment(in store:UserDefaults) -> [String:String] {
        ["FNMAC_SHOW_TITLEBAR": value(definitions.first{$0.key == titleBarKey}!,in:store) ? "1" : "0",
         "FNMAC_FRAME_PACING": value(definitions.first{$0.key == framePacingKey}!,in:store) ? "1" : "0"]
    }
    static func gameArguments(showTitleBar: Bool) -> [String] {
        // Keep KBM rendering to the top edge in both states. FrameCompat controls
        // only the native title/buttons, without reserving an opaque titlebar band.
        // NSArgumentDomain is volatile; do not overwrite the game's saved preferences.
        ["-fnmactweak.borderlessWindowEnabled", "YES"]
    }
}

private final class OptionsDocumentView: NSView {
    override var isFlipped: Bool { true }
}

final class OptionsWindowController: NSWindowController {
    private var controls: [String: NSButton] = [:]
    private let store: UserDefaults
    private let legacyStore: UserDefaults?
    init(store: UserDefaults = FnMacOptions.defaults, legacyStore:UserDefaults? = FnMacOptions.legacyDefaults) {
        self.store = store
        self.legacyStore=legacyStore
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
        let heading = NSTextField(labelWithString: "Options")
        heading.font = .systemFont(ofSize: 23, weight: .semibold)
        let explanation = NSTextField(wrappingLabelWithString: "Changes apply the next time you open Fortnite.")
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
        var section: String?
        for definition in FnMacOptions.definitions {
            if section != definition.section {
                let label = NSTextField(labelWithString: definition.section)
                label.font = .systemFont(ofSize: 13, weight: .semibold)
                rows.addView(label, in: .top); section = definition.section
            }
            let button = NSButton(checkboxWithTitle: definition.title, target: self, action: #selector(changed(_:)))
            button.identifier = NSUserInterfaceItemIdentifier(definition.key)
            button.setAccessibilityIdentifier("options." + definition.key)
            button.state = FnMacOptions.value(definition, in: store) ? .on : .off
            button.toolTip = definition.detail
            let detail = NSTextField(wrappingLabelWithString: definition.detail)
            detail.font = .systemFont(ofSize: 12); detail.textColor = .secondaryLabelColor
            let row = NSStackView(views: [button, detail]); row.orientation = .vertical; row.alignment = .leading; row.spacing = 5
            row.setHuggingPriority(.required, for: .vertical)
            rows.addView(row, in: .top)
            row.widthAnchor.constraint(equalTo: rows.widthAnchor).isActive = true
            detail.widthAnchor.constraint(equalTo: row.widthAnchor).isActive = true
            controls[definition.key] = button
        }
        let reset = NSButton(title: "Reset to Defaults", target: self, action: #selector(resetDefaults))
        reset.bezelStyle = .rounded
        let done = NSButton(title: "Done", target: self, action: #selector(done))
        done.bezelStyle = .rounded; done.keyEquivalent = "\r"
        for view in [heading, explanation, scroll, reset, done] { content.addSubview(view); view.translatesAutoresizingMaskIntoConstraints = false }
        rows.translatesAutoresizingMaskIntoConstraints = false
        document.translatesAutoresizingMaskIntoConstraints = false
        // Prefer the viewport height; grow the document only when its rows
        // need scrolling. Give its height a preferred, compact solution.
        let viewportHeight = document.heightAnchor.constraint(equalTo: scroll.contentView.heightAnchor)
        viewportHeight.priority = .defaultLow
        NSLayoutConstraint.activate([
            viewportHeight,
            heading.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 24), heading.topAnchor.constraint(equalTo: content.topAnchor, constant: 20),
            explanation.leadingAnchor.constraint(equalTo: heading.leadingAnchor), explanation.topAnchor.constraint(equalTo: heading.bottomAnchor, constant: 7), explanation.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -24),
            scroll.leadingAnchor.constraint(equalTo: heading.leadingAnchor), scroll.trailingAnchor.constraint(equalTo: explanation.trailingAnchor), scroll.topAnchor.constraint(equalTo: explanation.bottomAnchor, constant: 25), scroll.bottomAnchor.constraint(equalTo: done.topAnchor, constant: -22),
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
    }
    @objc private func done() { close() }
}
