import AppKit
func check(_ yes:Bool,_ name:String){print(name+"="+(yes ? "PASS":"FAIL"));if !yes{exit(1)}}
_ = NSApplication.shared
NSApp.setActivationPolicy(.prohibited)
check(InstallerUIScale.defaultWindow==NSSize(width:812,height:466),"LARGE_WINDOW_PRESERVED")
check(InstallerUIScale.points(13)==15 && InstallerUIScale.points(29)==33,"REAL_FONT_AND_ICON_METRICS_ENLARGED")
let label=NSTextField(labelWithString:"Native text at real size")
label.font = .systemFont(ofSize:13,weight:.bold)
let before=label.intrinsicContentSize.width
let button=NSButton(title:"Choose IPA",target:nil,action:nil)
button.font = .systemFont(ofSize:13)
button.image=NSImage(systemSymbolName:"shippingbox",accessibilityDescription:nil)
let stack=NSStackView(views:[label,button]);stack.orientation = .vertical;stack.spacing=10
let root=NSView(frame:NSRect(origin:.zero,size:InstallerUIScale.defaultWindow))
root.addSubview(stack);stack.frame=NSRect(x:20,y:20,width:400,height:200)
let minimum=button.widthAnchor.constraint(greaterThanOrEqualToConstant:100);minimum.isActive=true
InstallerUIScale.enlargeNativeTree(root)
check(label.font?.pointSize==15 && button.font?.pointSize==15,"ACTUAL_NATIVE_FONT_POINT_SIZE")
check(label.intrinsicContentSize.width>before,"TEXT_RELAYOUT_NOT_BITMAP_STRETCH")
check(NSFontManager.shared.traits(of:label.font!).contains(.boldFontMask),"BOLD_FONT_TRAIT_PRESERVED")
check(stack.spacing==12 && minimum.constant==115,"NATIVE_SPACING_AND_SIZE_CONSTRAINTS")
check(button.controlSize == .large && button.symbolConfiguration != nil,"NATIVE_CONTROLS_AND_SYMBOLS_ENLARGED")
root.layoutSubtreeIfNeeded()
let physical=button.convert(button.bounds,to:root)
check(abs(physical.width-button.bounds.width)<0.01 && abs(physical.height-button.bounds.height)<0.01,"NATIVE_COORDINATES_1_TO_1")
check(!root.isRotatedOrScaledFromBase && !stack.isRotatedOrScaledFromBase,"NO_ANCESTOR_MAGNIFICATION")
InstallerUIScale.enlargeNativeTree(root)
check(label.font?.pointSize==15 && stack.spacing==12 && minimum.constant==115,"NATIVE_ENLARGEMENT_IDEMPOTENT")
print("RENDER_MODE=NATIVE_FONTS_AND_LAYOUT")
print("NATIVE_RENDERING=PASS")
