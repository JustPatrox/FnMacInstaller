import AppKit
import UniformTypeIdentifiers

extension AppDelegate {
    func chooseOptionalDylibs() {
        guard !busy else {return}
        let panel=NSOpenPanel()
        panel.title="Add optional dylibs"
        panel.message="Select ARM64 dylibs to include with this IPA. Original files are preserved."
        panel.prompt="Add dylibs"
        panel.canChooseFiles=true;panel.canChooseDirectories=false;panel.allowsMultipleSelection=true
        panel.allowedContentTypes=[UTType(filenameExtension:"dylib") ?? .data]
        panel.beginSheetModal(for:window) { [weak self] answer in
            guard let self,answer == .OK,!self.busy else {return}
            self.stageOptionalDylibs(panel.urls)
        }
    }
    func stageOptionalDylibs(_ urls:[URL]) {
        guard !busy,!urls.isEmpty else {return}
        guard urls.count<=OptionalDylibs.maximumCount else {launcher.dylibMessage="Select up to 8 optional dylibs.";launcher.dylibError=true;return}
        beginDylibWork("Reading selected dylibs…")
        DispatchQueue.global(qos:.userInitiated).async {
            let result=Result {
                var entries=[OptionalDylib]()
                for url in urls {
                    entries.append(try OptionalDylibs.read(url))
                    try OptionalDylibs.validateSelection(entries)
                }
                return entries
            }
            DispatchQueue.main.async {self.finishDylibWork(result)}
        }
    }
    private func beginDylibWork(_ message:String) {
        busy=true;setBusyControls(true);launcher.dylibWorking=true
        launcher.dylibMessage=message;launcher.dylibError=false
    }
    private func finishDylibWork(_ result:Result<[OptionalDylib],Error>) {
        defer {busy=false;setBusyControls(false);launcher.dylibWorking=false}
        do {
            try launcher.addDylibs(result.get())
            launcher.dylibMessage="Ready to include when you click Install IPA."
            launcher.dylibError=false
        } catch {launcher.dylibMessage=error.localizedDescription;launcher.dylibError=true}
    }
}
