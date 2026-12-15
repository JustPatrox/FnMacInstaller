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
        runtimeUpdateButton.target=self;runtimeUpdateButton.action=#selector(manualRuntimeUpdateCheck);runtimeUpdateButton.bezelStyle = .rounded
        runtimeUpdateButton.setAccessibilityIdentifier("installer.runtime.check")
        runtimeUpdateButton.toolTip="Always check the selected Fortnite runtime now. Installing an update requires Fortnite to be closed."
        runtimeUpdateStatus.font = .systemFont(ofSize:12);runtimeUpdateStatus.textColor = .secondaryLabelColor
        runtimeUpdateStatus.setContentCompressionResistancePriority(.defaultLow,for:.horizontal)
        syncRuntimeUpdateControls()
        let actions=row([updateButton,runtimeUpdateButton,releases,NSView()])
        let view=card(vertical([title,current,automaticChecksButton,automaticDownloadsButton,actions,runtimeUpdateStatus],spacing:10))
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

extension AppDelegate {
    func applicationDidBecomeActive(_ notification:Notification) {
        guard window != nil, !busy, !checkingUpdates else {return}
        syncRuntimeUpdateControls()
    }
    func syncRuntimeUpdateControls(template:URL? = Bundle.main.resourceURL?.appendingPathComponent("Fortnite.app")) {
        let target=profileApplication()
        let installed=(try? InstallTransaction.existing(at:target)) != nil
        runtimeUpdateButton.isEnabled = installed && !busy && !checkingUpdates
        let installedBuild=installed ? ReleaseUpdater.build(target) : 0
        let bundledBuild=template.map(ReleaseUpdater.build) ?? 0
        if installedBuild>0, bundledBuild>installedBuild, let template {
            let old=(try? ReleaseUpdater.plist(target.appendingPathComponent("Contents/Info.plist"))["CFBundleShortVersionString"]) as? String ?? "build \(installedBuild)"
            let new=(try? ReleaseUpdater.plist(template.appendingPathComponent("Contents/Info.plist"))["CFBundleShortVersionString"]) as? String ?? "build \(bundledBuild)"
            launcher.runtimeNotice=updatingRuntime ? "Updating Fortnite runtime…" : "Fortnite runtime \(old) → \(new) available"
            launcher.runtimeActionEnabled = !busy && !checkingUpdates && !updatingRuntime
            launcher.runtimeAction={ [weak self] in self?.applyBundledRuntime(target:target,build:installedBuild) }
        } else {
            launcher.runtimeNotice=nil
            launcher.runtimeActionEnabled=false
            launcher.runtimeAction={}
        }
        if runtimeStatusTarget != target || runtimeStatusBuild != installedBuild || runtimeUpdateStatus.stringValue.isEmpty {
            runtimeStatusBuild=installedBuild
            runtimeStatusTarget=target
            let version=(try? ReleaseUpdater.plist(target.appendingPathComponent("Contents/Info.plist"))["CFBundleShortVersionString"]) as? String ?? "Unknown"
            runtimeUpdateStatus.stringValue=installed ? "Fortnite runtime: \(version) (\(ReleaseUpdater.build(target))). Automatic checks are eligible every 2 hours at startup; manual checks run immediately." : "Select an installed Fortnite.app in Compatibility profile to check its runtime."
        }
    }
    func applyBundledRuntime(target:URL,build:Int) {
        guard !busy,!checkingUpdates,!updatingRuntime,window.attachedSheet==nil else {return}
        guard let template=Bundle.main.resourceURL?.appendingPathComponent("Fortnite.app"),
              target==profileApplication(),ReleaseUpdater.build(target)==build,build>0,
              ReleaseUpdater.build(template)>build,(try? InstallTransaction.existing(at:target)) != nil else {
            syncRuntimeUpdateControls()
            return
        }
        do {try InstallTransaction.ensureClosed(target)}
        catch {alert("Quit Fortnite before updating",error.localizedDescription);return}
        installBundledRuntime(target:target,template:template,profile:nil)
    }
    @objc func manualRuntimeUpdateCheck() {
        guard !busy,!checkingUpdates else{return}
        let target=profileApplication()
        let keys:[Data]
        do {keys=try ReleaseUpdater.keys(Bundle.main.bundleURL)}catch{alert("Runtime check did not complete",error.localizedDescription);return}
        checkingUpdates=true;runtimeUpdateButton.title="Checking Runtime…"
        runtimeUpdateStatus.stringValue="Checking the selected Fortnite runtime…"
        setBusyControls(false)
        DispatchQueue.global(qos:.utility).async {
            let result=Result{try InstalledRuntimeUpdate.check(target,trustedKeys:keys)}
            DispatchQueue.main.async {
                self.runtimeUpdateButton.title="Check Runtime Updates…"
                guard !self.busy else {self.checkingUpdates=false;self.syncRuntimeUpdateControls();return}
                switch result {
                case .success(let check):
                    guard let update=check.update else {
                        self.checkingUpdates=false;self.setBusyControls(false)
                        self.runtimeUpdateStatus.stringValue=self.launcher.runtimeNotice ?? "Fortnite runtime \(check.version) (\(check.build)) is up to date."
                        return
                    }
                    let dialog=NSAlert();dialog.messageText="Fortnite runtime \(update.manifest.version) is available"
                    dialog.informativeText="Update \(check.app.path) from \(check.version) to \(update.manifest.version)? Quit Fortnite before installing. Game data and your current settings are kept, and the previous app is retained as a backup."
                    dialog.addButton(withTitle:"Update Runtime");dialog.addButton(withTitle:"Later")
                    dialog.beginSheetModal(for:self.window) {answer in
                        self.checkingUpdates=false;self.setBusyControls(self.busy)
                        self.runtimeUpdateStatus.stringValue="Runtime \(update.manifest.version) is available for \(check.app.lastPathComponent)."
                        if answer == .alertFirstButtonReturn,!self.busy {self.performRuntimeUpdate(check)}
                    }
                case .failure(let error):
                    self.checkingUpdates=false;self.setBusyControls(false)
                    self.runtimeUpdateStatus.stringValue="Runtime check did not complete. "+error.localizedDescription
                }
            }
        }
    }
    func performRuntimeUpdate(_ check:InstalledRuntimeCheck) {
        guard !busy,!checkingUpdates else{return}
        do {try InstallTransaction.ensureClosed(check.app)}catch{runtimeUpdateStatus.stringValue=error.localizedDescription;alert("Quit Fortnite before updating",error.localizedDescription);return}
        busy=true;updatingRuntime=true;setBusyControls(true)
        runtimeUpdateStatus.stringValue="Downloading and applying the verified runtime update…"
        DispatchQueue.global(qos:.userInitiated).async {
            let result=Result{try InstalledRuntimeUpdate.apply(check)}
            DispatchQueue.main.async {
                self.busy=false;self.updatingRuntime=false;self.setBusyControls(false)
                switch result {
                case .success(let backup):
                    self.repairBackupURL=backup;self.syncProfilesPanel()
                    self.runtimeUpdateStatus.stringValue="Runtime \(check.update?.manifest.version ?? "") installed. Backup is available under Repair installed Fortnite."
                    self.runtimeUpdateStatus.toolTip=backup.path
                case .failure(let error):
                    self.runtimeUpdateStatus.stringValue="Runtime update did not complete. "+error.localizedDescription
                }
            }
        }
    }
}
