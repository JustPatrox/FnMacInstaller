import AppKit
import Foundation
func check(_ value:Bool,_ name:String) {
    guard value else { print(name+"=FAIL"); exit(1) }
    print(name+"=PASS")
}
let _ = NSApplication.shared
NSApp.setActivationPolicy(.accessory)
let bar=InstallerProgressBar(frame:NSRect(x:0,y:0,width:620,height:14))
bar.appearance=NSAppearance(named:.darkAqua)
let host=NSWindow(contentRect:bar.bounds,styleMask:.borderless,backing:.buffered,defer:false)
host.isReleasedWhenClosed=false;host.contentView=bar
func pixels() -> NSBitmapImageRep {
    bar.layoutSubtreeIfNeeded()
    let bitmap=bar.bitmapImageRepForCachingDisplay(in:bar.bounds)!
    bar.cacheDisplay(in:bar.bounds,to:bitmap)
    return bitmap
}
func purpleWidth(_ bitmap:NSBitmapImageRep)->Int {
    let y=bitmap.pixelsHigh/2
    return (0..<bitmap.pixelsWide).filter { x in
        guard let c=bitmap.colorAt(x:x,y:y)?.usingColorSpace(.deviceRGB) else{return false}
        return c.alphaComponent>0.5 && c.redComponent+c.blueComponent-2*c.greenComponent>0.3
    }.count
}
bar.reset()
check(bar.isIndeterminate && bar.activityVisible && bar.fraction==0,"CONNECTING_USES_ACTIVITY_NOT_FAKE_PERCENT")
for (bytes,total,expected) in [(Int64(66),Int64(1000),6.6),(250,1000,25),(500,1000,50),(1000,1000,100)] {
    bar.setDownloadProgress(received:bytes,total:total)
    check(!bar.isIndeterminate && !bar.activityVisible && abs(bar.boundedValue-expected)<0.001,"DETERMINATE_PERCENT_"+String(expected))
    check(abs(bar.filledRect.width-bar.bounds.width*expected/100)<0.001,"PROPORTIONAL_FILL_"+String(expected))
    let image=pixels();let count=purpleWidth(image)
    let expectedPixels=Double(image.pixelsWide)*expected/100
    check(abs(Double(count)-expectedPixels)<3,"NATIVE_PIXEL_FILL_"+String(expected))
    if CommandLine.arguments.count>1,expected==6.6 {
        let file=URL(fileURLWithPath:CommandLine.arguments[1]).appendingPathComponent("Progress-6.6.png")
        try image.representation(using:.png,properties:[:])!.write(to:file)
    }
}
bar.setDownloadProgress(received:66,total:1000)
let width=bar.filledRect.width
let first=pixels().representation(using:.png,properties:[:])!
RunLoop.current.run(until:Date().addingTimeInterval(0.2))
let second=pixels().representation(using:.png,properties:[:])!
check(first==second && bar.filledRect.width==width,"DETERMINATE_FILL_DOES_NOT_BOUNCE")
bar.setPaused(true)
check(bar.filledRect.width==width && !bar.activityVisible,"PAUSE_PRESERVES_FILL")
bar.setPaused(false)
check(bar.filledRect.width==width && !bar.activityVisible,"RESUME_PRESERVES_FILL")
bar.frame.size.width=310
check(abs(bar.filledRect.width-310*0.066)<0.001,"RESIZE_PRESERVES_PERCENT")
check((bar.accessibilityValue() as? NSNumber)?.doubleValue==6.6,"ACCESSIBILITY_MATCHES_PERCENT")
bar.setDownloadProgress(received:-1,total:100)
check(bar.fraction==0,"NEGATIVE_BYTES_CLAMP_ZERO")
bar.setDownloadProgress(received:200,total:100)
check(bar.fraction==1,"EXCESS_BYTES_CLAMP_FULL")
bar.doubleValue = .nan
check(bar.fraction==0,"NAN_CANNOT_DRAW_INVALID_FILL")
bar.setDownloadProgress(received:10,total:-1)
check(bar.isIndeterminate && bar.activityVisible && bar.fraction==0,"UNKNOWN_SIZE_HAS_NO_INVENTED_PERCENT")
bar.setPaused(true)
check(!bar.activityVisible,"UNKNOWN_SIZE_PAUSE_STOPS_ACTIVITY")
bar.setPaused(false)
check(bar.activityVisible,"UNKNOWN_SIZE_RESUME_RESTARTS_ACTIVITY")
bar.stopAnimation(nil);bar.isIndeterminate=false;bar.doubleValue=0
check(!bar.activityVisible && bar.fraction==0,"CANCEL_EMPTY_STOPPED_BAR")
bar.reset();bar.setDownloadProgress(received:1,total:10)
check(bar.boundedValue==10,"SECOND_DOWNLOAD_RESETS_PREVIOUS_FILL")
print("INSTALLER_PROGRESS_TESTS=PASS")
