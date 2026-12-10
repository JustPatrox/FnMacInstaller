import AppKit
import SwiftUI

private final class InstallerDisclosureCell:NSButtonCell {
    override func hitTest(for event:NSEvent,in cellFrame:NSRect,of controlView:NSView)->NSCell.HitResult {
        guard controlView.bounds.contains(controlView.convert(event.locationInWindow,from:nil)) else {return []}
        return isEnabled ? [.contentArea,.trackableArea] : .contentArea
    }
}

final class InstallerDisclosureButton:NSButton {
    var onToggle:()->Void={}
    var expanded=false {didSet{updateDisclosure()}}
    override init(frame:NSRect) {
        super.init(frame:frame)
        cell=InstallerDisclosureCell(textCell:"")
        setButtonType(.momentaryPushIn)
        isBordered=false;alignment = .left;imagePosition = .imageLeading
        font = .systemFont(ofSize:13,weight:.semibold)
        target=self;action=#selector(activate);focusRingType = .exterior
        updateDisclosure()
    }
    required init?(coder:NSCoder) {fatalError("init(coder:)")}
    override var intrinsicContentSize:NSSize {
        let size=super.intrinsicContentSize
        return NSSize(width:size.width,height:max(32,size.height))
    }
    override func hitTest(_ point:NSPoint)->NSView? {super.hitTest(point)==nil ? nil : self}
    @objc private func activate() {guard isEnabled else{return};onToggle()}
    private func updateDisclosure() {
        image=NSImage(systemSymbolName:expanded ? "chevron.down" : "chevron.right",accessibilityDescription:nil)
        state=expanded ? .on : .off
        setAccessibilityValue(expanded ? "Expanded" : "Collapsed")
    }
}

struct InstallerDisclosureHeader:NSViewRepresentable {
    let title:String
    @Binding var expanded:Bool
    let identifier:String
    func makeNSView(context:Context)->InstallerDisclosureButton {InstallerDisclosureButton(frame:.zero)}
    func updateNSView(_ button:InstallerDisclosureButton,context:Context) {
        button.title=title;button.expanded=expanded
        button.font = .systemFont(ofSize:InstallerUIScale.points(13),weight:.semibold)
        button.identifier = .init(identifier);button.setAccessibilityIdentifier(identifier)
        button.onToggle={expanded.toggle()}
    }
}
