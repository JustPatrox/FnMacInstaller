import AppKit
import SwiftUI

func check(_ ok:Bool,_ name:String) {print(name+"="+(ok ? "PASS":"FAIL"));if !ok {exit(1)}}
_ = NSApplication.shared
NSApp.setActivationPolicy(.prohibited)
let window=NSWindow(contentRect:NSRect(x:0,y:0,width:660,height:260),styleMask:[.titled],backing:.buffered,defer:false)
window.isReleasedWhenClosed=false
let root=NSView(frame:NSRect(x:0,y:0,width:660,height:260))
window.contentView=root
let button=InstallerDisclosureButton(frame:NSRect(x:20,y:170,width:600,height:37))
button.title="Installation & data folders"
root.addSubview(button)
check(button.intrinsicContentSize.height>=32,"MINIMUM_DISCLOSURE_HIT_HEIGHT")
check(button.accessibilityValue() as? String=="Collapsed","ACCESSIBILITY_COLLAPSED")
var calls=0
button.onToggle={calls+=1;button.expanded.toggle()}
var eventNumber=0
func event(_ local:NSPoint)->NSEvent {
    eventNumber+=1
    return NSEvent.mouseEvent(with:.leftMouseDown,location:button.convert(local,to:nil),modifierFlags:[],timestamp:0,windowNumber:window.windowNumber,context:nil,eventNumber:eventNumber,clickCount:1,pressure:1)!
}
for (xi,x) in [CGFloat(1),300,599].enumerated() {
    for (yi,y) in [CGFloat(1),18.5,36].enumerated() {
        let local=NSPoint(x:x,y:y)
        let parentPoint=button.convert(local,to:root)
        check(button.hitTest(parentPoint)===button,"FULL_ROW_VIEW_HIT_\(xi)_\(yi)")
        let hit=button.cell!.hitTest(for:event(local),in:button.bounds,of:button)
        check(hit.contains(.contentArea) && hit.contains(.trackableArea),"FULL_ROW_CELL_HIT_\(xi)_\(yi)")
        let before=calls,expanded=button.expanded
        button.performClick(nil)
        check(calls==before+1 && button.expanded != expanded,"FULL_ROW_CALLBACK_\(xi)_\(yi)")
    }
}
check(button.accessibilityValue() as? String=="Expanded","ACCESSIBILITY_EXPANDED")
let outside=NSPoint(x:button.bounds.maxX+1,y:button.bounds.midY)
check(button.hitTest(button.convert(outside,to:root))==nil,"OUTSIDE_ROW_VIEW_REJECTED")
check(button.cell!.hitTest(for:event(outside),in:button.bounds,of:button).isEmpty,"OUTSIDE_ROW_CELL_REJECTED")
button.isEnabled=false
let disabled=button.cell!.hitTest(for:event(NSPoint(x:599,y:18)),in:button.bounds,of:button)
check(disabled.contains(.contentArea) && !disabled.contains(.trackableArea),"DISABLED_CELL_NOT_TRACKABLE")
let beforeDisabled=calls
button.performClick(nil)
check(calls==beforeDisabled,"DISABLED_CALLBACK_NOT_CALLED")
button.isEnabled=true
let constraint=button.heightAnchor.constraint(equalToConstant:32)
constraint.isActive=true
InstallerUIScale.enlargeNativeTree(button)
check(button.font?.pointSize==InstallerUIScale.points(13),"NATIVE_SCALED_DISCLOSURE_FONT")
check(constraint.constant==InstallerUIScale.points(32) && constraint.constant>=36,"NATIVE_SCALED_HIT_HEIGHT")
constraint.isActive=false
final class DisclosureState:ObservableObject {@Published var expanded=false}
struct DisclosureHarness:View {
    @ObservedObject var state:DisclosureState
    var body:some View {InstallerDisclosureHeader(title:"Optional dylibs",expanded:$state.expanded,identifier:"test.disclosure")}
}
let state=DisclosureState()
let host=NSHostingView(rootView:DisclosureHarness(state:state))
host.frame=NSRect(x:20,y:50,width:600,height:37)
root.addSubview(host)
func disclosure(_ view:NSView)->InstallerDisclosureButton? {
    if let b=view as? InstallerDisclosureButton {return b}
    for child in view.subviews {if let b=disclosure(child) {return b}}
    return nil
}
root.layoutSubtreeIfNeeded()
RunLoop.main.run(until:Date(timeIntervalSinceNow:0.1))
guard let wrapped=disclosure(host) else {check(false,"SWIFTUI_WRAPPER_NATIVE_CONTROL");exit(1)}
check(wrapped.identifier?.rawValue=="test.disclosure" && wrapped.title=="Optional dylibs","SWIFTUI_WRAPPER_CONFIGURATION")
check(wrapped.font?.pointSize==InstallerUIScale.points(13),"SWIFTUI_WRAPPER_NATIVE_FONT")
check(wrapped.bounds.width>=host.bounds.width*0.9,"SWIFTUI_WRAPPER_FULL_ROW_WIDTH")
for (index,x) in [host.bounds.midX,host.bounds.maxX-1].enumerated() {
    let inWindow=host.convert(NSPoint(x:x,y:host.bounds.midY),to:nil)
    let hit=NSEvent.mouseEvent(with:.leftMouseDown,location:inWindow,modifierFlags:[],timestamp:0,windowNumber:window.windowNumber,context:nil,eventNumber:100+index,clickCount:1,pressure:1)!
    let result=wrapped.cell!.hitTest(for:hit,in:wrapped.bounds,of:wrapped)
    check(result.contains(.contentArea) && result.contains(.trackableArea),"SWIFTUI_WRAPPER_CELL_HIT_\(index)")
}
wrapped.performClick(nil)
check(state.expanded,"SWIFTUI_BINDING_CALLBACK")
root.layoutSubtreeIfNeeded()
RunLoop.main.run(until:Date(timeIntervalSinceNow:0.15))
check(wrapped.expanded && wrapped.accessibilityValue() as? String=="Expanded","SWIFTUI_BINDING_REFRESH_EXPANDED")
wrapped.performClick(nil)
check(!state.expanded,"SWIFTUI_BINDING_COLLAPSE")
root.layoutSubtreeIfNeeded()
RunLoop.main.run(until:Date(timeIntervalSinceNow:0.15))
check(!wrapped.expanded && wrapped.accessibilityValue() as? String=="Collapsed","SWIFTUI_BINDING_REFRESH_COLLAPSED")
print("ALL_INSTALLER_DISCLOSURE_TESTS_PASSED")
