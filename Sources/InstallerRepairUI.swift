import AppKit

extension AppDelegate {
    func repairPanel()->NSView {
        let title=label("Repair installed Fortnite",bold:true)
        let detail=label("Update the base compatibility library in the selected Fortnite.app without importing an IPA. The game must be closed. Downloads, preferences and session data are not deleted.",size:12)
        detail.textColor = .secondaryLabelColor
        detail.setContentCompressionResistancePriority(.defaultLow,for:.horizontal)
        let note=label("The previous application is kept as a backup. macOS may request keychain authorization after re-signing. Uses the same Fortnite selection as Compatibility profile.",size:11)
        note.textColor = .secondaryLabelColor
        note.setContentCompressionResistancePriority(.defaultLow,for:.horizontal)
        repairTarget.font = .systemFont(ofSize:12);repairTarget.lineBreakMode = .byTruncatingMiddle
        repairTarget.setContentCompressionResistancePriority(.defaultLow,for:.horizontal)
        repairStatus.font = .systemFont(ofSize:12);repairStatus.textColor = .secondaryLabelColor
        for (button,action,id) in [(repairButton,#selector(repairInstalledGame),"start"),(repairChooseButton,#selector(chooseProfileTarget),"choose"),(repairBackupButton,#selector(showRepairBackup),"backup")] {
            button.bezelStyle = .rounded;button.target=self;button.action=action
            button.setAccessibilityIdentifier("installer.repair."+id)
        }
        let view=card(vertical([title,detail,row([repairTarget,repairChooseButton]),row([repairButton,repairBackupButton,NSView()]),repairStatus,note],spacing:10))
        view.setAccessibilityIdentifier("installer.settings.repair")
        syncRepairPanel()
        return view
    }
    func syncRepairPanel() {
        let target=profileApplication()
        repairTarget.stringValue="Fortnite: \""+target.path+"\"";repairTarget.toolTip=target.path
        repairButton.isEnabled = !busy && !checkingUpdates && (try? InstallTransaction.existing(at:target)) != nil
        repairChooseButton.isEnabled = !busy && !checkingUpdates
        repairBackupButton.isEnabled = !busy && repairBackupURL.map{FileManager.default.fileExists(atPath:$0.path)}==true
    }
    @objc func repairInstalledGame() {
        guard !busy,!checkingUpdates else {return}
        let target=profileApplication().standardizedFileURL
        do {
            guard try InstallTransaction.existing(at:target) != nil else {throw InstallTransactionError("Choose a Fortnite.app installed by FnMacInstaller.")}
            try InstallTransaction.ensureClosed(target)
        } catch {alert("Repair could not start",error.localizedDescription);return}
        let dialog=NSAlert();dialog.messageText="Repair installed Fortnite?"
        dialog.informativeText="Update only the base compatibility library in \(target.path)? No IPA is required. Game downloads and settings are kept, and the previous app is retained as a backup."
        dialog.addButton(withTitle:"Repair");dialog.addButton(withTitle:"Cancel")
        dialog.beginSheetModal(for:window) { [weak self] answer in
            guard let self,answer == .alertFirstButtonReturn,!self.busy,!self.checkingUpdates else {return}
            self.performInstalledRepair(target)
        }
    }
    func performInstalledRepair(_ target:URL) {
        guard !busy,!checkingUpdates,let template=Bundle.main.resourceURL?.appendingPathComponent("Fortnite.app") else {return}
        busy=true;repairing=true;setBusyControls(true);repairStatus.stringValue="Checking the installed application…"
        let allowUntested=FnMacOptions.allowUntestedIPAs
        DispatchQueue.global(qos:.userInitiated).async {
            let result=Result {
                try InstalledGameRepair.repair(target,trustedKey:ReleaseUpdater.key(template),supportedVersions:SupportedBuilds.supportedVersions,allowUntested:allowUntested,progress:{message in
                    DispatchQueue.main.async {self.repairStatus.stringValue=message}
                })
            }
            DispatchQueue.main.async {
                self.busy=false;self.repairing=false
                switch result {
                case .success(let receipt):
                    self.repairBackupURL=receipt.backup
                    self.repairStatus.stringValue="Base library \(receipt.version) repaired. Previous application kept as backup."
                    self.repairStatus.toolTip=receipt.backup.path
                case .failure(let error):
                    self.repairStatus.stringValue="Repair did not complete. "+error.localizedDescription
                    self.alert("Repair did not complete",error.localizedDescription)
                }
                self.setBusyControls(false);self.syncProfilesPanel()
            }
        }
    }
    @objc func showRepairBackup() {
        guard let backup=repairBackupURL,FileManager.default.fileExists(atPath:backup.path) else {return}
        NSWorkspace.shared.activateFileViewerSelecting([backup])
    }
}
