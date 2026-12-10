import AppKit

struct PreparedInstallerUpdate {
    let version:String
    let build:Int
    let data:Data
    let payload:UpdatePayload
}

extension AppDelegate {
    func updatesPanel() -> NSView {
        let title=label("Updates",bold:true);title.font = .systemFont(ofSize:13,weight:.bold)
        let version=Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "Unknown"
        let build=Bundle.main.object(forInfoDictionaryKey:"CFBundleVersion") as? String ?? "?"
        let current=label("Current version: \(version) (\(build))",size:12);current.textColor = .secondaryLabelColor
        for (button,key) in [(automaticChecksButton,InstallerUpdatePreferences.checksKey),(automaticDownloadsButton,InstallerUpdatePreferences.downloadsKey)] {
            button.setButtonType(.switch);button.font = .systemFont(ofSize:13,weight:.bold)
            button.identifier = .init(key);button.target=self;button.action=#selector(updatePreferenceChanged(_:))
        }
        syncUpdatePreferences()
        automaticDownloadsButton.toolTip="Download and verify installer updates automatically. Installing still requires Update Now."
        updateButton.target=self;updateButton.action=#selector(manualUpdateCheck);updateButton.bezelStyle = .rounded
        updateButton.controlSize = .regular
        let releases=NSButton(title:"Open Releases",target:self,action:#selector(openReleases));releases.bezelStyle = .rounded
        let actions=row([updateButton,releases,NSView()])
        let view=card(vertical([title,current,automaticChecksButton,automaticDownloadsButton,actions],spacing:10))
        view.setAccessibilityIdentifier("installer.settings.updates")
        return view
    }
    func syncUpdatePreferences() {
        automaticChecksButton.state=InstallerUpdatePreferences.checks() ? .on : .off
        automaticDownloadsButton.state=InstallerUpdatePreferences.downloads() ? .on : .off
    }
    @objc func updatePreferenceChanged(_ sender:NSButton) {
        guard let key=sender.identifier?.rawValue else{return}
        InstallerUpdatePreferences.set(sender.state == .on,key:key)
    }
    @objc func openReleases() {
        NSWorkspace.shared.open(URL(string:"https://github.com/JustPatrox/FnMacInstaller/releases")!)
    }
}
