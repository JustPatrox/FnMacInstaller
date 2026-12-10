#!/usr/bin/env python3
"""Exercise the actual IPA symbol-construction lines, not a hand-copied icon."""
import pathlib
import subprocess
import sys
import tempfile

root = pathlib.Path(__file__).resolve().parent.parent
source = pathlib.Path(sys.argv[1]) if len(sys.argv)>1 else root/'Sources/InstallerPages.swift'
text = source.read_text()
prefix = text[:text.index('final class InstallerSidebarButton')]
start = text.index('let symbol=NSImageView', text.index('func ownIPAPage'))
symbol = text[start:text.index('let instruction=', start)]
main = r'''
let _ = NSApplication.shared
NSApp.setActivationPolicy(.accessory)
let window=NSWindow(contentRect:NSRect(x:0,y:0,width:620,height:180),styleMask:.borderless,backing:.buffered,defer:false)
window.appearance=NSAppearance(named:.darkAqua)
let root=NSView();window.contentView=root
SYMBOL
let title=NSTextField(labelWithString:"Drop your .ipa file here")
let stack=NSStackView(views:[symbol,title]);stack.orientation = .vertical;stack.alignment = .centerX;stack.spacing=12
root.addSubview(stack);stack.translatesAutoresizingMaskIntoConstraints=false
NSLayoutConstraint.activate([stack.centerXAnchor.constraint(equalTo:root.centerXAnchor),stack.centerYAnchor.constraint(equalTo:root.centerYAnchor)])
root.layoutSubtreeIfNeeded()
let bitmap=symbol.bitmapImageRepForCachingDisplay(in:symbol.bounds)!
symbol.cacheDisplay(in:symbol.bounds,to:bitmap)
var left=bitmap.pixelsWide,right=0,top=bitmap.pixelsHigh,bottom=0
for y in 0..<bitmap.pixelsHigh {for x in 0..<bitmap.pixelsWide {
 if let c=bitmap.colorAt(x:x,y:y)?.usingColorSpace(.deviceRGB),c.alphaComponent>0.2,
    c.redComponent+c.blueComponent-2*c.greenComponent>0.25 {
  left=min(left,x);right=max(right,x+1);top=min(top,y);bottom=max(bottom,y+1)
 }
}}
let scale=Double(bitmap.pixelsWide)/symbol.bounds.width
let visibleWidth=Double(right-left)/scale,visibleHeight=Double(bottom-top)/scale
print(String(format:"IPA_ICON_VIEW=%.0fx%.0f VISIBLE=%.1fx%.1f",symbol.bounds.width,symbol.bounds.height,visibleWidth,visibleHeight))
let okay=symbol.bounds.width==40 && symbol.bounds.height==40 && min(visibleWidth,visibleHeight)>30
print("IPA_ICON_REGRESSION="+(okay ? "PASS":"FAIL"))
if CommandLine.arguments.count>1 {try bitmap.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:CommandLine.arguments[1]))}
exit(okay ? 0:2)
'''.replace('SYMBOL',symbol)
with tempfile.TemporaryDirectory(prefix='FnMacIcon-',suffix='.noindex') as tmp:
    folder=pathlib.Path(tmp);(folder/'main.swift').write_text(prefix+main)
    subprocess.run(['xcrun','swiftc','-O','-module-cache-path',str(folder/'cache'),str(folder/'main.swift'),'-o',str(folder/'Probe')],check=True)
    args=[str(folder/'Probe')]+sys.argv[2:3]
    raise SystemExit(subprocess.run(args).returncode)
