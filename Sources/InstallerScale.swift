import AppKit
import SwiftUI

// Enlarge actual layout/font metrics. Never zoom NSHostingView's finished layer:
// the foreground must be rasterized at the current display's native resolution.
enum InstallerUIScale {
    static let factor:CGFloat=1.15
    static func points(_ design:CGFloat)->CGFloat {(design*factor).rounded()}
    static func size(_ design:NSSize)->NSSize {
        NSSize(width:ceil(design.width*factor),height:ceil(design.height*factor))
    }
    static var defaultWindow:NSSize {size(NSSize(width:706,height:405))}
    static var minimumWindow:NSSize {size(NSSize(width:600,height:360))}
    static var body:Font {.system(size:points(13))}
    static var callout:Font {.system(size:points(12))}
    static var caption:Font {.system(size:points(10))}
    static var title2:Font {.system(size:points(17))}

    private static let enlargedViews=NSHashTable<NSView>.weakObjects()
    private static let enlargedConstraints=NSHashTable<NSLayoutConstraint>.weakObjects()
    static func enlargeNativeTree(_ root:NSView) {
        precondition(Thread.isMainThread)
        var views=[NSView]()
        func collect(_ v:NSView) {
            views.append(v)
            if let scroll=v as? NSScrollView {
                if let document=scroll.documentView {collect(document)}
            } else if let stack=v as? NSStackView {
                for child in stack.arrangedSubviews {collect(child)}
            } else if !(v is NSControl) && !(v is NSTextView) {
                for child in v.subviews {collect(child)}
            }
        }
        collect(root)
        let owned=Set(views.map(ObjectIdentifier.init))
        for view in views {
            // Scale only public, app-owned constraints, not AppKit's private
            // stack spacers, scroll bars, cells or SwiftUI hosting internals.
            for c in view.constraints where !enlargedConstraints.contains(c) {
                guard let first=c.firstItem as? NSView,owned.contains(ObjectIdentifier(first)),
                      c.secondItem==nil || (c.secondItem as? NSView).map({owned.contains(ObjectIdentifier($0))})==true else{continue}
                c.constant=points(c.constant);enlargedConstraints.add(c)
            }
            guard !enlargedViews.contains(view) else{continue}
            enlargedViews.add(view)
            if let control=view as? NSControl {
                if let f=control.font {
                    control.font=NSFont(descriptor:f.fontDescriptor,size:points(f.pointSize)) ?? .systemFont(ofSize:points(f.pointSize))
                }
                control.controlSize = .large
                if let popup=control as? NSPopUpButton {
                    let f=popup.menu?.font ?? NSFont.systemFont(ofSize:NSFont.systemFontSize)
                    popup.menu?.font=NSFont(descriptor:f.fontDescriptor,size:points(f.pointSize))
                }
                if let button=control as? NSButton,button.image != nil {
                    button.symbolConfiguration=NSImage.SymbolConfiguration(pointSize:points(12),weight:.regular)
                }
            } else if let text=view as? NSTextView,let f=text.font {
                text.font=NSFont(descriptor:f.fontDescriptor,size:points(f.pointSize))
            }
            if let stack=view as? NSStackView {
                stack.spacing=points(stack.spacing)
                let e=stack.edgeInsets
                stack.edgeInsets=NSEdgeInsets(top:points(e.top),left:points(e.left),bottom:points(e.bottom),right:points(e.right))
            }
            view.invalidateIntrinsicContentSize();view.needsLayout=true
        }
    }
}
