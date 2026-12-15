import AppKit

extension AppDelegate {
    func profilesPanel() -> NSView {
        let title = label("Compatibility Profile", bold: true)
        title.font = .systemFont(ofSize: 13, weight: .bold)
        let explanation = label("Switch patch behavior without reinstalling the IPA or downloading game assets again. Changes apply on the next launch.", size: 12)
        explanation.textColor = .secondaryLabelColor
        profileSelector.removeAllItems()
        for profile in FnMacCompatibilityProfile.allCases {
            profileSelector.addItem(withTitle: profile.title)
            profileSelector.lastItem?.representedObject = profile.rawValue
        }
        profileSelector.setAccessibilityIdentifier("installer.profiles.selector")
        profileSelector.target = self; profileSelector.action = #selector(profileSelectionChanged)
        profileApplyButton.bezelStyle = .rounded
        profileApplyButton.target = self; profileApplyButton.action = #selector(applyProfile)
        profileApplyButton.setAccessibilityIdentifier("installer.profiles.apply")
        profileDetail.font = .systemFont(ofSize: 12); profileDetail.textColor = .secondaryLabelColor
        profileStatus.font = .systemFont(ofSize: 12); profileStatus.textColor = .secondaryLabelColor
        profileTarget.font = .systemFont(ofSize: 12); profileTarget.lineBreakMode = .byTruncatingMiddle
        let locate = NSButton(title: "Choose Fortnite…", target: self, action: #selector(chooseProfileTarget))
        locate.bezelStyle = .rounded; profileLocateButton = locate
        let shared = label("Version-inspired window methods with current session, audio, input and RPC components. 1.6.1/1.6.2 share window behavior, as do 1.6.3/1.6.4. The choice is shared across supported installations.", size: 11)
        shared.textColor = .secondaryLabelColor
        let view = card(vertical([title, explanation, row([profileSelector, profileApplyButton, NSView()]), profileDetail,
                                  row([profileTarget, locate]), profileStatus, shared], spacing: 10))
        view.setAccessibilityIdentifier("installer.settings.profiles")
        syncProfilesPanel()
        return view
    }
    var selectedCompatibilityProfile: FnMacCompatibilityProfile {
        FnMacCompatibilityProfile(rawValue: profileSelector.selectedItem?.representedObject as? String ?? "") ?? .recommended
    }
    func profileApplication() -> URL {
        profileTargetURL ?? outputURL.appendingPathComponent("Fortnite.app", isDirectory: true)
    }
    func syncProfilesPanel() {
        defer {syncRepairPanel();syncRuntimeUpdateControls()}
        let profile = FnMacCompatibilityProfile.selected(in: FnMacOptions.defaults)
        profileSelector.selectItem(at: FnMacCompatibilityProfile.allCases.firstIndex(of: profile) ?? 0)
        updateProfileDescription()
        let target = profileApplication()
        profileTarget.stringValue = "Fortnite: \"" + target.path + "\""
        profileTarget.toolTip = target.path
        let installed = (try? InstallTransaction.existing(at: target)) != nil
        if !installed {
            profileStatus.stringValue = "Current: \(profile.title). This choice will be used for new installations."
        } else if let template=Bundle.main.resourceURL?.appendingPathComponent("Fortnite.app"),
                  !CompatibilityRuntime.needsUpdate(target,from:template) {
            profileStatus.stringValue = "Current: \(profile.title). Ready for the next launch."
        } else {
            profileStatus.stringValue = "Updated compatibility components are available. Quit Fortnite, then click Apply Profile. Your game and downloads are preserved."
        }
    }
    func updateProfileDescription() { profileDetail.stringValue = selectedCompatibilityProfile.detail }
    @objc func profileSelectionChanged() {
        updateProfileDescription()
        profileStatus.stringValue = "Not applied yet. Click Apply Profile; a running game will keep its current profile."
    }
    @objc func chooseProfileTarget() {
        guard !busy else { return }
        let panel = NSOpenPanel(); panel.title = "Choose the installed Fortnite.app"
        panel.canChooseDirectories = false; panel.canChooseFiles = true; panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.applicationBundle]
        panel.directoryURL = profileApplication().deletingLastPathComponent()
        panel.beginSheetModal(for: window) { [weak self] response in
            guard let self, response == .OK, let url = panel.url else { return }
            do {
                guard try InstallTransaction.existing(at: url) != nil else { throw InstallTransactionError("Choose an installed Fortnite.app.") }
                self.profileTargetURL = url.standardizedFileURL; self.syncProfilesPanel()
            } catch { self.alert("Compatibility Profile", error.localizedDescription) }
        }
    }
    @objc func applyProfile() {
        guard !busy, !checkingUpdates else { return }
        guard let template = Bundle.main.resourceURL?.appendingPathComponent("Fortnite.app") else { return }
        let profile = selectedCompatibilityProfile, target = profileApplication()
        do {
            let installed = try InstallTransaction.existing(at: target) != nil
            if !installed || !CompatibilityRuntime.needsUpdate(target,from:template) {
                FnMacCompatibilityProfile.select(profile, in: FnMacOptions.defaults)
                syncProfilesPanel(); return
            }
            try InstallTransaction.ensureClosed(target)
        } catch { alert("Compatibility Profile", error.localizedDescription); return }
        installBundledRuntime(target:target,template:template,profile:profile)
    }
    func installBundledRuntime(target:URL,template:URL,profile:FnMacCompatibilityProfile?) {
        updatingRuntime=true
        busy = true; setBusyControls(true); profileSelector.isEnabled = false
        profileApplyButton.isEnabled = false; profileLocateButton?.isEnabled = false
        profileStatus.stringValue = "Updating compatibility components only…"
        DispatchQueue.global(qos: .userInitiated).async {
            let result = Result { try CompatibilityRuntime.enable(in: target, from: template,supportedGameVersions:SupportedBuilds.supportedVersions) }
            DispatchQueue.main.async {
                self.updatingRuntime=false; self.busy = false; self.setBusyControls(false); self.profileSelector.isEnabled = true
                self.profileApplyButton.isEnabled = true; self.profileLocateButton?.isEnabled = true
                switch result {
                case .success:
                    if let profile { FnMacCompatibilityProfile.select(profile, in: FnMacOptions.defaults) }
                    self.runtimeStatusTarget=nil
                    self.syncProfilesPanel()
                    if profile == nil {self.alert("Fortnite runtime updated","Your compatibility profile and game data were preserved. The update takes effect next time you open Fortnite.")}
                case .failure(let error):
                    self.syncProfilesPanel(); self.alert(profile == nil ? "Runtime update failed" : "Profile was not applied", error.localizedDescription)
                }
            }
        }
    }
}
