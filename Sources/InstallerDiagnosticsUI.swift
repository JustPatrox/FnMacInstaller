import AppKit
import Carbon

// A single opt-in hotkey, not an input monitor. It avoids switching away from
// Fortnite (which would change the workload immediately before the sample).
final class DiagnosticShortcut {
    private var hotkey: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private let action: () -> Void
    private static let signature: OSType = 0x464E5354
    init?(_ action: @escaping () -> Void) {
        self.action = action
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let installed = InstallEventHandler(GetApplicationEventTarget(), { _, event, data in
            guard let event, let data else { return OSStatus(eventNotHandledErr) }
            var identifier = EventHotKeyID()
            guard GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                                    MemoryLayout<EventHotKeyID>.size, nil, &identifier) == noErr,
                  identifier.signature == DiagnosticShortcut.signature, identifier.id == 1 else { return OSStatus(eventNotHandledErr) }
            Unmanaged<DiagnosticShortcut>.fromOpaque(data).takeUnretainedValue().action()
            return noErr
        }, 1, &type, Unmanaged.passUnretained(self).toOpaque(), &handler)
        guard installed == noErr else { return nil }
        guard RegisterEventHotKey(UInt32(kVK_ANSI_L), UInt32(controlKey | optionKey),
                                  EventHotKeyID(signature: Self.signature, id: 1), GetApplicationEventTarget(), 0, &hotkey) == noErr else {
            if let handler { RemoveEventHandler(handler) }; handler = nil; return nil
        }
    }
    deinit { if let hotkey { UnregisterEventHotKey(hotkey) }; if let handler { RemoveEventHandler(handler) } }
}

extension AppDelegate {
    func diagnosticsPanel() -> NSView {
        let title = label("Diagnostics", bold: true); title.font = .systemFont(ofSize: 13, weight: .bold)
        let detail = label("Launch Fortnite or attach to the selected running installation. Record CPU, memory, swap, thermal state and disk activity every 2 seconds. Mark a stutter to request a short stack-category sample.", size: 12)
        detail.textColor = .secondaryLabelColor
        let note = label("Optional · Keep this installer open · Stops at game exit or after 20 minutes. While recording, press Control–Option–L in Fortnite to mark a stutter without leaving the game. A marked sample may briefly add overhead. Reports stay on your Mac.", size: 11)
        note.textColor = .secondaryLabelColor
        for (button, action, identifier) in [(diagnosticStartButton, #selector(startDiagnostic), "start"),
            (diagnosticMarkButton, #selector(markDiagnostic), "mark"),
            (diagnosticStopButton, #selector(stopDiagnostic), "stop"),
            (diagnosticShowButton, #selector(showDiagnostic), "show")] {
            button.bezelStyle = .rounded; button.target = self; button.action = action
            button.setAccessibilityIdentifier("installer.diagnostics." + identifier)
        }
        diagnosticStatus.font = .systemFont(ofSize: 12); diagnosticStatus.textColor = .secondaryLabelColor
        diagnosticStatus.setAccessibilityIdentifier("installer.diagnostics.status")
        diagnosticMarkButton.isEnabled = false; diagnosticStopButton.isEnabled = false; diagnosticShowButton.isEnabled = false
        let view = card(vertical([title, detail,
            row([diagnosticStartButton, diagnosticMarkButton, diagnosticStopButton, NSView()]),
            row([diagnosticStatus, NSView(), diagnosticShowButton]), note], spacing: 10))
        view.setAccessibilityIdentifier("installer.settings.diagnostics")
        return view
    }
    @objc func startDiagnostic() {
        guard !busy, !checkingUpdates, gameDiagnostic == nil else { return }
        let target = profileApplication().standardizedFileURL
        do {
            guard try InstallTransaction.existing(at: target) != nil else {
                throw InstallError(message: "Choose your installed Fortnite.app in Compatibility Profile above first.")
            }
            let game = target.appendingPathComponent("Contents/Resources/Fortnite.app").standardizedFileURL
            let root = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/FnMacInstaller")
            let collector = try GameDiagnostics(parent: root.appendingPathComponent("Diagnostics"), metadata: [
                "macos": ProcessInfo.processInfo.operatingSystemVersionString,
                "ram_bytes": ProcessInfo.processInfo.physicalMemory,
                "logical_cpus": ProcessInfo.processInfo.activeProcessorCount,
                "installer_version": Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown",
                "profile": FnMacCompatibilityProfile.selected(in: FnMacOptions.defaults).rawValue,
                "options": FnMacOptions.definitions.reduce(into: [String: Bool]()) { $0[$1.key] = FnMacOptions.value($1, in: FnMacOptions.defaults) }
            ], lifecycleLog: root.appendingPathComponent("Startup.log"), targets: {
                NSWorkspace.shared.runningApplications.compactMap { app in
                    guard !app.isTerminated, let bundle = app.bundleURL?.standardizedFileURL else { return nil }
                    if bundle == target { return DiagnosticTarget(pid: app.processIdentifier, role: "bootstrap") }
                    if bundle == game { return DiagnosticTarget(pid: app.processIdentifier, role: "game") }
                    return nil
                }
            }, notify: { [weak self] finished, text in
                guard let self else { return }
                self.diagnosticStatus.stringValue = text
                if finished {
                    self.diagnosticShortcut = nil
                    self.gameDiagnostic = nil; self.diagnosticStartButton.isEnabled = true
                    self.diagnosticStopButton.isEnabled = false; self.diagnosticMarkButton.isEnabled = false
                    self.diagnosticShowButton.isEnabled = true
                }
            })
            gameDiagnostic = collector; diagnosticReportURL = collector.directory
            diagnosticShortcut = DiagnosticShortcut { [weak self] in self?.markDiagnostic() }
            collector.event(diagnosticShortcut == nil ? "hotkey_unavailable_use_button" : "hotkey_control_option_l_ready")
            diagnosticStartButton.isEnabled = false; diagnosticMarkButton.isEnabled = true
            diagnosticStopButton.isEnabled = true; diagnosticShowButton.isEnabled = true
            diagnosticStatus.stringValue = "Starting local recording…"; collector.start()
            let configuration = NSWorkspace.OpenConfiguration()
            configuration.createsNewApplicationInstance = false; configuration.activates = true
            NSWorkspace.shared.openApplication(at: target, configuration: configuration) { _, error in
                if error != nil { collector.stop(reason: "launch_failed") }
                else { collector.event("application_opened_or_activated") }
            }
        } catch { alert("Diagnostics did not start", error.localizedDescription) }
    }
    @objc func markDiagnostic() { gameDiagnostic?.markStutter() }
    @objc func stopDiagnostic() { gameDiagnostic?.stop() }
    @objc func showDiagnostic() {
        guard let folder = diagnosticReportURL else { return }
        NSWorkspace.shared.open(folder)
    }
    func applicationWillTerminate(_ notification: Notification) { diagnosticShortcut = nil; gameDiagnostic?.stop(reason: "installer_closed") }
}
