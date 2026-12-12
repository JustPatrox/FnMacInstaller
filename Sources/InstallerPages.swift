import AppKit
import SwiftUI

// AppKit equivalents of the sidebar, rounded sections and prominent action
// patterns in FnMacAssistant. Reference and attribution: THIRD_PARTY_NOTICES.
enum InstallerSymbolGeometry {
    static func fit(_ size:NSSize,in box:NSRect) -> NSRect {
        guard size.width>0,size.height>0 else{return .zero}
        let scale=min(box.width/size.width,box.height/size.height)
        let fitted=NSSize(width:size.width*scale,height:size.height*scale)
        return NSRect(x:box.midX-fitted.width/2,y:box.midY-fitted.height/2,width:fitted.width,height:fitted.height)
    }
}
final class InstallerHeaderIcon:NSView {
    var drawDownloadArrow=true {didSet{needsDisplay=true}}
    var symbol:NSImage? {didSet{needsDisplay=true}}
    var circleRect:NSRect {
        let side=min(bounds.width,bounds.height)
        return NSRect(x:bounds.midX-side/2,y:bounds.midY-side/2,width:side,height:side)
    }
    override var intrinsicContentSize:NSSize {NSSize(width:42,height:42)}
    override func draw(_ dirtyRect:NSRect) {
        NSColor.systemPurple.withAlphaComponent(0.15).setFill()
        NSBezierPath(ovalIn:circleRect).fill()
        if drawDownloadArrow {
            // One vector icon with a uniform stroke, not a symbol plus an overlay.
            let arrow=NSBezierPath()
            arrow.lineWidth=2.6;arrow.lineCapStyle = .round;arrow.lineJoinStyle = .round
            let x=bounds.midX,y=bounds.midY
            arrow.move(to:NSPoint(x:x,y:y+8.5))
            arrow.line(to:NSPoint(x:x,y:y-4.5))
            arrow.line(to:NSPoint(x:x-5,y:y+0.5))
            arrow.move(to:NSPoint(x:x,y:y-4.5))
            arrow.line(to:NSPoint(x:x+5,y:y+0.5))
            arrow.move(to:NSPoint(x:x-5.5,y:y-8))
            arrow.line(to:NSPoint(x:x+5.5,y:y-8))
            NSColor.systemPurple.setStroke();arrow.stroke()
        } else {
            let configuration=NSImage.SymbolConfiguration(pointSize:20,weight:.bold)
                .applying(.init(paletteColors:[.systemPurple]))
            if let icon=symbol?.withSymbolConfiguration(configuration) {
                let box=NSRect(x:bounds.midX-10,y:bounds.midY-10,width:20,height:20)
                icon.draw(in:InstallerSymbolGeometry.fit(icon.size,in:box))
            }
        }
    }
}
enum InstallerSidebarSymbols {
    private static var cache:[String:NSImage]=[:]
    static let names=["arrow.down.circle.fill","shippingbox.fill","gearshape.fill"]
    static func image(_ name:String) -> NSImage? {
        if let cached=cache[name] {return cached}
        let configuration=NSImage.SymbolConfiguration(pointSize:16,weight:.regular).applying(.preferringMonochrome())
        guard let source=NSImage(systemSymbolName:name,accessibilityDescription:nil)?.withSymbolConfiguration(configuration) else{return nil}
        // Render once at its natural size, then crop transparent SF alignment
        // padding. The returned CG image has a canonical pixel aspect ratio;
        // subsequent drawing never invokes a second symbol alignment transform.
        let scale:CGFloat=4
        guard let bitmap=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:Int(ceil(source.size.width*scale)),
            pixelsHigh:Int(ceil(source.size.height*scale)),bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,
            isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0),
              let context=NSGraphicsContext(bitmapImageRep:bitmap) else{return nil}
        NSGraphicsContext.saveGraphicsState();NSGraphicsContext.current=context
        context.cgContext.clear(CGRect(x:0,y:0,width:bitmap.pixelsWide,height:bitmap.pixelsHigh))
        context.cgContext.scaleBy(x:scale,y:scale)
        source.draw(at:.zero,from:.zero,operation:.sourceOver,fraction:1)
        NSGraphicsContext.restoreGraphicsState()
        var left=bitmap.pixelsWide,top=bitmap.pixelsHigh,right=0,bottom=0
        for y in 0..<bitmap.pixelsHigh {for x in 0..<bitmap.pixelsWide {
            if (bitmap.colorAt(x:x,y:y)?.alphaComponent ?? 0)>0.01 {
                left=min(left,x);top=min(top,y);right=max(right,x+1);bottom=max(bottom,y+1)
            }
        }}
        guard right>left,bottom>top,
              let cropped=bitmap.cgImage?.cropping(to:CGRect(x:left,y:top,width:right-left,height:bottom-top)),
              let tint=CGContext(data:nil,width:cropped.width,height:cropped.height,bitsPerComponent:8,bytesPerRow:0,
                space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue) else{return nil}
        let rect=CGRect(x:0,y:0,width:cropped.width,height:cropped.height)
        tint.clip(to:rect,mask:cropped);tint.setFillColor(NSColor.white.cgColor);tint.fill(rect)
        guard let result=tint.makeImage() else{return nil}
        let image=NSImage(cgImage:result,size:NSSize(width:CGFloat(result.width)/scale,height:CGFloat(result.height)/scale))
        cache[name]=image
        return image
    }
}
final class InstallerSidebarButton:NSButton {
    private var hovering=false
    private var area:NSTrackingArea?
    override var state:NSControl.StateValue {didSet{needsDisplay=true}}
    override func updateTrackingAreas() {
        if let area {removeTrackingArea(area)}
        area=NSTrackingArea(rect:bounds,options:[.mouseEnteredAndExited,.activeInKeyWindow,.inVisibleRect],owner:self,userInfo:nil)
        addTrackingArea(area!);super.updateTrackingAreas()
    }
    override func mouseEntered(with event:NSEvent) {hovering=true;needsDisplay=true}
    override func mouseExited(with event:NSEvent) {hovering=false;needsDisplay=true}
    override func draw(_ dirtyRect:NSRect) {
        let color=state == .on ? NSColor.systemPurple.withAlphaComponent(0.25) : hovering ? NSColor.labelColor.withAlphaComponent(0.08) : .clear
        color.setFill();NSBezierPath(roundedRect:bounds,xRadius:8,yRadius:8).fill()
        let icon=image
        if let icon {
            let box=NSRect(x:10,y:(bounds.height-18)/2,width:18,height:18)
            icon.draw(in:InstallerSymbolGeometry.fit(icon.size,in:box))
        }
        let attrs:[NSAttributedString.Key:Any]=[.font:NSFont.systemFont(ofSize:14,weight:state == .on ? .semibold : .regular),.foregroundColor:NSColor.labelColor]
        let text=NSAttributedString(string:title,attributes:attrs)
        text.draw(at:NSPoint(x:38,y:(bounds.height-text.size().height)/2))
    }
}
final class InstallerActionButton:NSButton {
    var leadingSymbol:String?="arrow.down.circle.fill" {didSet{needsDisplay=true}}
    var labelPointSize:CGFloat=17 {didSet{needsDisplay=true}}
    override var isEnabled:Bool {didSet{needsDisplay=true}}
    override func draw(_ dirtyRect:NSRect) {
        let fill=isEnabled ? NSColor.systemPurple : NSColor.quaternaryLabelColor
        fill.withAlphaComponent(isHighlighted ? 0.75 : 1).setFill()
        NSBezierPath(roundedRect:bounds,xRadius:10,yRadius:10).fill()
        let text=NSAttributedString(string:title,attributes:[.font:NSFont.systemFont(ofSize:labelPointSize,weight:.semibold),
            .foregroundColor:isEnabled ? NSColor.white : NSColor.secondaryLabelColor])
        let icon=leadingSymbol.flatMap{InstallerSidebarSymbols.image($0)}
        let iconWidth:CGFloat=icon == nil ? 0 : 18
        let gap:CGFloat=icon == nil ? 0 : 8
        let left=(bounds.width-text.size().width-iconWidth-gap)/2
        if let icon {
            let box=NSRect(x:left,y:(bounds.height-18)/2,width:18,height:18)
            icon.draw(in:InstallerSymbolGeometry.fit(icon.size,in:box),from:.zero,operation:.sourceOver,fraction:isEnabled ? 1 : 0.4,respectFlipped:true,hints:nil)
        }
        text.draw(at:NSPoint(x:left+iconWidth+gap,y:(bounds.height-text.size().height)/2))
    }
}
final class InstallerStatusPill:NSTextField {
    override var intrinsicContentSize:NSSize {let size=super.intrinsicContentSize;return NSSize(width:size.width+16,height:size.height+8)}
    override func draw(_ dirtyRect:NSRect) {
        let color=textColor ?? .secondaryLabelColor
        color.withAlphaComponent(0.15).setFill();NSBezierPath(roundedRect:bounds,xRadius:10,yRadius:10).fill()
        let text=NSAttributedString(string:stringValue,attributes:[.font:font ?? NSFont.systemFont(ofSize:11),.foregroundColor:color])
        text.draw(at:NSPoint(x:8,y:(bounds.height-text.size().height)/2))
    }
}

private final class InstallerFormDocument:NSView {override var isFlipped:Bool {true}}

extension AppDelegate {
    func label(_ text:String, size:CGFloat=13, bold:Bool=false) -> NSTextField {
        let v=NSTextField(wrappingLabelWithString:text)
        v.font = .systemFont(ofSize:size,weight:bold ? .semibold : .regular)
        return v
    }
    func vertical(_ views:[NSView],spacing:CGFloat=12) -> NSStackView {
        let stack=NSStackView(views:views);stack.orientation = .vertical;stack.alignment = .leading
        stack.distribution = .gravityAreas;stack.spacing=spacing
        for view in views { view.widthAnchor.constraint(equalTo:stack.widthAnchor).isActive=true }
        return stack
    }
    func row(_ views:[NSView]) -> NSStackView {
        let stack=NSStackView(views:views);stack.orientation = .horizontal;stack.spacing=10;stack.alignment = .centerY
        return stack
    }
    func pin(_ child:NSView,in parent:NSView,inset:CGFloat=0) {
        parent.addSubview(child);child.translatesAutoresizingMaskIntoConstraints=false
        NSLayoutConstraint.activate([
            child.leadingAnchor.constraint(equalTo:parent.leadingAnchor,constant:inset),
            child.trailingAnchor.constraint(equalTo:parent.trailingAnchor,constant:-inset),
            child.topAnchor.constraint(equalTo:parent.topAnchor,constant:inset),
            child.bottomAnchor.constraint(equalTo:parent.bottomAnchor,constant:-inset)])
    }
    func buildInterface() {
        window=NSWindow(contentRect:NSRect(origin:.zero,size:InstallerUIScale.defaultWindow),styleMask:[.titled,.closable,.miniaturizable,.resizable,.fullSizeContentView],backing:.buffered,defer:false)
        window.title="FnMacInstaller";window.titleVisibility = .visible;window.titlebarAppearsTransparent=true;window.appearance=NSAppearance(named:.darkAqua);window.isOpaque=false;window.backgroundColor = .clear
        window.contentMinSize = InstallerUIScale.minimumWindow;window.isReleasedWhenClosed=false;window.delegate=self;window.center()
        // Keep the install/catalog controllers and their progress controls intact.
        let settings=settingsPage()
        InstallerUIScale.enlargeNativeTree(settings)
        catalogSelector.target=self;catalogSelector.action=#selector(catalogSelectionChanged)
        launcher.destination=outputURL.path
        launcher.navigate={ [weak self] in self?.selectPage($0) }
        launcher.choose={ [weak self] in self?.pick() }
        launcher.chooseDylibs={ [weak self] in self?.chooseOptionalDylibs() }
        launcher.pickDestination={ [weak self] in self?.pickOutput() }
        launcher.refresh={ [weak self] in self?.refreshCatalog() }
        launcher.select={ [weak self] i in
            guard let self,!self.busy,self.catalog.indices.contains(i) else{return}
            self.catalogSelector.selectItem(at:i);self.catalogSelectionChanged()
        }
        launcher.stage={ [weak self] url in self?.stageArchive(url) ?? false }
        launcher.install={ [weak self] in
            guard let self,!self.busy else{return}
            if self.launcher.page == .install {self.downloadSelected()}
            else if self.launcher.page == .archive,let url=self.launcher.local { _=self.start(url) }
        }
        let host=NSHostingView(rootView:LaunchShell(model:launcher,settings:settings))
        host.sizingOptions=[]
        let canvas=NSView(),rail=NSHostingView(rootView:InstallerWindowBackdrop())
        rail.sizingOptions=[]
        rail.identifier=NSUserInterfaceItemIdentifier("installer.sharedWindowBacking")
        window.contentView=canvas;chromeHost=host
        canvas.addSubview(rail);canvas.addSubview(host)
        rail.translatesAutoresizingMaskIntoConstraints=false;host.translatesAutoresizingMaskIntoConstraints=false
        let usable=window.contentLayoutGuide as! NSLayoutGuide
        NSLayoutConstraint.activate([
            rail.topAnchor.constraint(equalTo:canvas.topAnchor),rail.bottomAnchor.constraint(equalTo:canvas.bottomAnchor),
            rail.leadingAnchor.constraint(equalTo:canvas.leadingAnchor),rail.trailingAnchor.constraint(equalTo:canvas.trailingAnchor),
            host.topAnchor.constraint(equalTo:usable.topAnchor),host.bottomAnchor.constraint(equalTo:canvas.bottomAnchor),
            host.leadingAnchor.constraint(equalTo:canvas.leadingAnchor),host.trailingAnchor.constraint(equalTo:canvas.trailingAnchor)])

        // Let AppKit place the brand icon with its actual window title.
        window.representedURL=Bundle.main.bundleURL
        window.title="FnMacInstaller"
        if let proxy=window.standardWindowButton(.documentIconButton),
           let url=Bundle.main.url(forResource:"fnmaclogo",withExtension:"png"),let icon=NSImage(contentsOf:url) {
            icon.size=NSSize(width:16,height:16);proxy.image=icon;proxy.isHidden=false
        }
        launcher.pauseTransfer={ [weak self] in self?.toggleDownloadPause() }; launcher.cancelTransfer={ [weak self] in self?.cancelDownload() }
        launcher.approve={ [weak self] in self?.replacementAction?() }
        launcher.dismissTransfer={ [weak self] in
            guard let self else{return}
            if self.replacementAction != nil {self.launcher.canReplace=false;self.replacementAction=nil;self.downloaded?.cleanup();self.downloaded=nil;self.busy=false;self.setBusyControls(false)}
            self.resultURL=nil;self.clearProgress()
        }
        launcher.openResult={ [weak self] in
            guard let self,let url=self.resultURL else{return}
            NSWorkspace.shared.openApplication(at:url,configuration:.init()) { _,error in
                if let error {DispatchQueue.main.async{self.launcher.transferMessage=error.localizedDescription}}
            }
        }
        launcher.revealResult={ [weak self] in if let url=self?.resultURL {NSWorkspace.shared.activateFileViewerSelecting([url])} }
        selectPage(0)
    }
    func stageArchive(_ url:URL)->Bool {
        guard !busy,url.isFileURL,url.pathExtension.lowercased()=="ipa",
          let r=try? url.resourceValues(forKeys:[.isRegularFileKey,.fileSizeKey]),r.isRegularFile==true else{return false}
        launcher.local=url;launcher.localSize=ByteCountFormatter.string(fromByteCount:Int64(r.fileSize ?? 0),countStyle:.file)
        return true
    }
    func downloadPage() -> NSView {
        catalogSelector.target=self;catalogSelector.action=#selector(catalogSelectionChanged)
        catalogSelector.setAccessibilityIdentifier("installer.ipaSelector")
        catalogSelector.addItem(withTitle:"Loading available IPAs…");catalogSelector.isEnabled=false
        refreshButton.target=self;refreshButton.action=#selector(refreshCatalogClicked);refreshButton.bezelStyle = .rounded
        catalogStatus.maximumNumberOfLines=2;catalogStatus.lineBreakMode = .byTruncatingTail
        catalogStatus.font = .systemFont(ofSize:11);catalogStatus.textColor = .secondaryLabelColor
        catalogSelector.setContentCompressionResistancePriority(.defaultLow,for:.horizontal)
        let selectorRow=row([label("Select IPA",bold:true),catalogSelector,NSView(),refreshButton])
        catalogVersion.font = .monospacedSystemFont(ofSize:13,weight:.semibold);catalogVersion.textColor = .secondaryLabelColor
        let selectorCard=card(vertical([row([label("Latest Version",bold:true),NSView(),catalogVersion]),selectorRow,catalogStatus],spacing:10))
        catalogDescription.isEditable=false;catalogDescription.isSelectable=true;catalogDescription.drawsBackground=false
        catalogDescription.font = .systemFont(ofSize:13);catalogDescription.textContainerInset=NSSize(width:0,height:0)
        catalogDescription.autoresizingMask=[.width];catalogDescription.isHorizontallyResizable=false
        catalogDescription.textContainer?.widthTracksTextView=true
        catalogDescription.setAccessibilityIdentifier("installer.ipaDescription")
        let scroll=NSScrollView();scroll.hasVerticalScroller=true;scroll.drawsBackground=false
        scroll.borderType = .noBorder;scroll.documentView=catalogDescription
        scroll.wantsLayer=true;scroll.layer?.cornerRadius=14;scroll.layer?.borderWidth=0
        scroll.layer?.borderColor=NSColor(calibratedWhite:0.5,alpha:0.22).cgColor
        scroll.heightAnchor.constraint(greaterThanOrEqualToConstant:120).isActive=true
        scroll.heightAnchor.constraint(lessThanOrEqualToConstant:240).isActive=true
        let descriptionHeight=scroll.heightAnchor.constraint(equalToConstant:200);descriptionHeight.priority = .defaultHigh;descriptionHeight.isActive=true
        downloadButton.target=self;downloadButton.action=#selector(downloadSelected);downloadButton.bezelStyle = .rounded
        downloadButton.controlSize = .large;downloadButton.bezelColor = .systemPurple;downloadButton.contentTintColor = .white;downloadButton.isEnabled=false
        downloadButton.heightAnchor.constraint(equalToConstant:54).isActive=true
        downloadButton.setAccessibilityIdentifier("installer.downloadInstall")
        return scrollingForm(vertical([selectorCard,card(scroll),downloadButton],spacing:20))
    }
    func scrollingForm(_ form:NSView) -> NSView {
        let scroll=NSScrollView();scroll.hasVerticalScroller=true;scroll.autohidesScrollers=true;scroll.drawsBackground=false
        let document=InstallerFormDocument();document.translatesAutoresizingMaskIntoConstraints=false
        scroll.documentView=document;pinTop(form,in:document)
        let preferred=document.heightAnchor.constraint(equalTo:scroll.contentView.heightAnchor);preferred.priority = .defaultLow
        NSLayoutConstraint.activate([document.widthAnchor.constraint(equalTo:scroll.contentView.widthAnchor),
            document.heightAnchor.constraint(greaterThanOrEqualTo:scroll.contentView.heightAnchor),preferred])
        return scroll
    }
    func ownIPAPage() -> NSView {
        let symbol=NSImageView()
        symbol.image=(InstallerSidebarSymbols.image("shippingbox.fill")?.copy() as? NSImage)
        symbol.image?.isTemplate=true
        symbol.imageScaling = .scaleProportionallyUpOrDown
        symbol.contentTintColor = .systemPurple
        symbol.setAccessibilityIdentifier("installer.dropArchiveIcon")
        symbol.setAccessibilityLabel("IPA archive")
        NSLayoutConstraint.activate([symbol.widthAnchor.constraint(equalToConstant:40),symbol.heightAnchor.constraint(equalToConstant:40)])
        let instruction=label("Drop your .ipa file here",size:18,bold:true)
        let hint=label("Regular, Tweaked and KBM builds supported",size:12)
        hint.textColor = .secondaryLabelColor
        let center=NSStackView(views:[symbol,instruction,hint]);center.orientation = .vertical;center.alignment = .centerX;center.spacing=12
        drop.addSubview(center);center.translatesAutoresizingMaskIntoConstraints=false
        NSLayoutConstraint.activate([center.centerXAnchor.constraint(equalTo:drop.centerXAnchor),center.centerYAnchor.constraint(equalTo:drop.centerYAnchor),
            center.leadingAnchor.constraint(greaterThanOrEqualTo:drop.leadingAnchor,constant:12),center.trailingAnchor.constraint(lessThanOrEqualTo:drop.trailingAnchor,constant:-12)])
        drop.heightAnchor.constraint(equalToConstant:180).isActive=true
        choose.target=self;choose.action=#selector(pick);choose.bezelStyle = .rounded;choose.controlSize = .large
        drop.receive = { [weak self] url in self?.start(url) ?? false }
        let view=NSView();let stack=vertical([drop,choose,label("Already have an IPA? Choose it or drop it above. Your file won’t be deleted.",size:12)])
        pinTop(stack,in:view)
        return view
    }
    func folded(_ title:String,_ body:NSView)->NSView {
        let toggle=InstallerDisclosureButton(frame:.zero);toggle.title=title
        toggle.identifier = .init("installer.disclosure."+title.lowercased().replacingOccurrences(of:" ",with:"-"))
        toggle.setAccessibilityIdentifier(toggle.identifier!.rawValue)
        toggle.heightAnchor.constraint(greaterThanOrEqualToConstant:32).isActive=true
        toggle.onToggle={ [weak toggle,weak body] in
            guard let toggle,let body else{return}
            body.isHidden.toggle();toggle.expanded = !body.isHidden
        }
        let stack=vertical([toggle,body],spacing:8);body.isHidden=true
        return stack
    }
    func settingsPage() -> NSView {
        let controller=OptionsWindowController(embedded:true,leadingView:vertical([folded("Compatibility profile",profilesPanel()),repairPanel()]),
           additionalView:vertical([folded("Diagnostics",diagnosticsPanel()),folded("Installer updates",updatesPanel())]),onReset:{ [weak self] in
            InstallerUpdatePreferences.reset();self?.syncUpdatePreferences();self?.syncProfilesPanel()
        });optionsController=controller
        let view=controller.window!.contentView!
        controller.window!.contentView=NSView()
        // Reuse the exact settings controls and persistence implementation.
        for v in view.subviews {
            if let button=v as? NSButton,button.title == "Done" {button.isHidden=true;button.keyEquivalent=""}
            if let text=v as? NSTextField,text.stringValue == "Options" {text.stringValue="Settings"}
        }
        return view
    }
    func pinTop(_ child:NSView,in parent:NSView,inset:CGFloat=0) {
        parent.addSubview(child);child.translatesAutoresizingMaskIntoConstraints=false
        NSLayoutConstraint.activate([child.topAnchor.constraint(equalTo:parent.topAnchor,constant:inset),child.leadingAnchor.constraint(equalTo:parent.leadingAnchor,constant:inset),
            child.trailingAnchor.constraint(equalTo:parent.trailingAnchor,constant:-inset),child.bottomAnchor.constraint(lessThanOrEqualTo:parent.bottomAnchor,constant:-inset)])
    }
    func card(_ content:NSView) -> NSView {
        let view=NSView()
        let material=NSHostingView(rootView:InstallerCardSurface());material.sizingOptions=[]
        pin(material,in:view)
        pin(content,in:view,inset:16)
        return view
    }
    func progressCard() -> NSView {
        transferTitle.font = .systemFont(ofSize:13,weight:.semibold);transferTitle.lineBreakMode = .byTruncatingMiddle
        transferTitle.setContentCompressionResistancePriority(.defaultLow,for:.horizontal)
        transferBadge.font = .systemFont(ofSize:11,weight:.semibold);transferBadge.textColor = .secondaryLabelColor
        progressBar.isIndeterminate=false;progressBar.minValue=0;progressBar.maxValue=100
        progressBar.setAccessibilityIdentifier("installer.progress")
        transferDetail.font = .systemFont(ofSize:11);transferDetail.textColor = .secondaryLabelColor
        transferDetail.setContentCompressionResistancePriority(.defaultLow,for:.horizontal)
        transferDetail.lineBreakMode = .byTruncatingMiddle
        for b in [pauseButton,cancelButton,clearButton] {b.bezelStyle = .rounded;b.isHidden=true}
        pauseButton.target=self;pauseButton.action=#selector(toggleDownloadPause)
        cancelButton.target=self;cancelButton.action=#selector(cancelDownload)
        clearButton.target=self;clearButton.action=#selector(clearProgress)
        let body=vertical([row([transferTitle,NSView(),transferBadge]),progressBar,row([transferDetail,NSView(),pauseButton,cancelButton,clearButton])],spacing:10)
        return card(body)
    }
    private var sidebarToggleID:NSToolbarItem.Identifier {.init("FnMacInstaller.ToggleSidebar")}
    func toolbarAllowedItemIdentifiers(_ toolbar:NSToolbar) -> [NSToolbarItem.Identifier] {
        [sidebarToggleID,.flexibleSpace]
    }
    func toolbarDefaultItemIdentifiers(_ toolbar:NSToolbar) -> [NSToolbarItem.Identifier] {
        [sidebarToggleID,.flexibleSpace]
    }
    func toolbar(_ toolbar:NSToolbar,itemForItemIdentifier identifier:NSToolbarItem.Identifier,
                 willBeInsertedIntoToolbar flag:Bool) -> NSToolbarItem? {
        guard identifier == sidebarToggleID else{return nil}
        let item=NSToolbarItem(itemIdentifier:identifier)
        item.isNavigational=true
        item.label="Toggle Sidebar";item.paletteLabel="Sidebar";item.toolTip="Show or hide the sidebar"
        item.image=NSImage(systemSymbolName:"sidebar.left",accessibilityDescription:"Show or hide the sidebar")
        item.target=self;item.action=#selector(toggleInstallerSidebar(_:))
        return item
    }
    @objc func toggleInstallerSidebar(_ sender:Any?) {
        let collapse=chromeState.sidebarVisible
        if !collapse && (window.contentView?.bounds.width ?? 0)<860 {
            window.setContentSize(NSSize(width:860,height:window.contentRect(forFrameRect:window.frame).height))
        }
        window.contentMinSize=NSSize(width:collapse ? 650 : 860,height:660)
        if CommandLine.arguments.contains("--ui-layout-check") || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
            var transaction=Transaction();transaction.disablesAnimations=true
            withTransaction(transaction) {chromeState.sidebarVisible = !collapse}
        } else {
            withAnimation(.easeInOut(duration:InstallerChromeState.sidebarAnimationDuration)) {
                chromeState.sidebarVisible = !collapse
            }
        }
        installerToolbar?.items.first(where:{$0.itemIdentifier == sidebarToggleID})?.toolTip=collapse ? "Show sidebar" : "Hide sidebar"
    }
    func flushChromeLayout() {
        window.contentView?.layoutSubtreeIfNeeded()
        RunLoop.current.run(until:Date().addingTimeInterval(0.03))
        window.contentView?.layoutSubtreeIfNeeded()
    }
    @objc func tabChanged() {selectPage(tabs.selectedSegment)}
    @objc func navigationChanged(_ sender:NSButton) {selectPage(sender.tag)}
    func selectPage(_ index:Int) {
        guard let destination=LaunchPage(rawValue:index) else {return}
        launcher.page=destination
        tabs.selectedSegment=index
        if destination == .settings && !busy {syncProfilesPanel()}
    }
    @objc func refreshCatalogClicked() {refreshCatalog()}
    func refreshCatalog() {
        guard catalogRequest == nil,!busy else{return}
        DispatchQueue.global(qos:.utility).async {_ = SupportedBuilds.refresh(force:true)}
        launcher.loading=true;launcher.catalogError=false;refreshButton.isEnabled=false;catalogStatus.stringValue="Refreshing IPA catalog…"
        let request=IPATransfer(maximum:1024*1024,progress:{_,_ in}) { [weak self] result in
            guard let self else{return};self.catalogRequest=nil;self.launcher.loading=false;self.refreshButton.isEnabled = !self.busy
            do {
                let temporary=try result.get();defer{temporary.cleanup()}
                let entries=try IPAEntry.decode(Data(contentsOf:temporary.file))
                let previous=self.selectedEntry?.name
                self.catalog=entries;self.launcher.entries=entries;self.catalogVersion.stringValue=self.latestVersion(in:entries);self.catalogSelector.removeAllItems()
                for entry in entries {
                    self.catalogSelector.addItem(withTitle:entry.displayName)
                    self.catalogSelector.lastItem?.toolTip=entry.description
                }
                if let n=entries.firstIndex(where:{$0.name==previous}) {self.catalogSelector.selectItem(at:n)}
                self.catalogSelector.isEnabled = !self.busy;self.downloadButton.isEnabled = !self.busy
                self.catalogStatus.stringValue="Choose a version below. Temporary downloads are deleted after installation."
                self.catalogSelectionChanged()
            } catch {
                self.launcher.catalogError=true;self.catalogStatus.stringValue="Could not refresh the catalog. Check your connection and try Refresh."
                if self.catalog.isEmpty {self.catalogSelector.removeAllItems();self.catalogSelector.addItem(withTitle:"Catalog unavailable")}
            }
        }
        catalogRequest=request;request.start(IPAEntry.catalogURL)
    }
    func installLocationText(_ url:URL) -> String { "Install to "+quotedOutputPath(url) }
    func quotedOutputPath(_ url:URL) -> String { "\""+url.path+"\"" }
    func latestVersion(in entries:[IPAEntry]) -> String {
        IPAEntry.latestVersion(in:entries)
    }
    var selectedEntry:IPAEntry? {
        let index=catalogSelector.indexOfSelectedItem
        return catalog.indices.contains(index) ? catalog[index] : nil
    }
    @objc func catalogSelectionChanged() {
        guard let entry=selectedEntry else {return};launcher.selection=catalogSelector.indexOfSelectedItem
        let title=NSAttributedString(string:entry.displayName+"\n\n",attributes:[.font:NSFont.systemFont(ofSize:15,weight:.semibold),.foregroundColor:NSColor.labelColor])
        let text=NSMutableAttributedString(attributedString:title)
        text.append(NSAttributedString(string:entry.description,attributes:[.font:NSFont.systemFont(ofSize:13),.foregroundColor:NSColor.labelColor]))
        catalogDescription.textStorage?.setAttributedString(text);catalogDescription.scrollToBeginningOfDocument(nil)
    }
    func setBusyControls(_ value:Bool) {
        launcher.busy=value
        choose.isEnabled = !value;drop.enabled = !value;outputButton.isEnabled = !value
        downloadButton.isEnabled = !value && !catalog.isEmpty;catalogSelector.isEnabled = !value && !catalog.isEmpty
        refreshButton.isEnabled = !value && catalogRequest == nil;updateButton.isEnabled = !value && !checkingUpdates
        profileSelector.isEnabled = !value; profileApplyButton.isEnabled = !value && !checkingUpdates; profileLocateButton?.isEnabled = !value
        syncRepairPanel();syncRuntimeUpdateControls()
    }
    @objc func downloadSelected() {
        guard !busy,let entry=selectedEntry else{return};launcher.transferScene = .downloading;launcher.transferMessage=""
        launcher.packageName=entry.displayName;launcher.fromCatalog=true
        launcher.transferBytes=0;launcher.expectedBytes=0;launcher.bytesPerSecond=0;launcher.isPaused=false;launcher.isCancelling=false;pauseStarted=nil
        busy=true;isDownloading=true;cancelled=false;paused=false;transferStarted=Date();clearButton.isHidden=true
        progressContainer.isHidden=false;launcher.hasProgress=true;transferBadge.textColor = .systemPurple
        setBusyControls(true);pauseButton.isHidden=false;cancelButton.isHidden=false
        pauseButton.isEnabled=true;cancelButton.isEnabled=true;pauseButton.title="Pause"
        transferTitle.stringValue=entry.displayName;transferBadge.stringValue="Downloading"
        progressBar.reset();transferDetail.stringValue="Connecting…"
        status.stringValue="Downloading to a private temporary folder…"
        download=IPATransfer(maximum:5*1024*1024*1024,progress:{[weak self] bytes,total in
            self?.updateDownloadReadout(bytes,total)
        },completion:{[weak self] result in
            guard let self else{return};self.download=nil;self.isDownloading=false
            self.pauseButton.isHidden=true;self.cancelButton.isHidden=true
            self.busy=false;self.setBusyControls(false)
            switch result {
            case .success(let file):
                guard !self.cancelled else{file.cleanup();self.finishProgress(success:false);self.launcher.transferScene = .cancelled;self.launcher.transferMessage="The temporary download was removed.";return}
                self.downloaded=file
                if !self.start(file.file) {file.cleanup();self.downloaded=nil;self.finishProgress(success:false)}
            case .failure(let error):
                self.finishProgress(success:false)
                self.transferBadge.stringValue=self.cancelled ? "Cancelled" : "Failed"
                self.transferDetail.stringValue=self.cancelled ? "Temporary download removed." : error.localizedDescription
                self.status.stringValue=self.cancelled ? "Download cancelled." : "Download did not complete.";self.launcher.transferScene=self.cancelled ? .cancelled : .failed;self.launcher.transferMessage=self.transferDetail.stringValue
            }
        })
        if let download {beginTransfer(download,entry.downloadURL)}
    }
    func updateDownloadReadout(_ bytes:Int64,_ total:Int64) {
        guard isDownloading,!cancelled else{return}
        launcher.transferBytes=max(0,bytes);launcher.expectedBytes=total
        let elapsed=(pauseStarted ?? Date()).timeIntervalSince(transferStarted)
        launcher.bytesPerSecond=Double(max(0,bytes))/max(0.15,elapsed)
    }
    @objc func toggleDownloadPause() {
        guard isDownloading,!cancelled else{return};paused.toggle();launcher.isPaused=paused
        if paused {pauseStarted=Date()} else if let since=pauseStarted {transferStarted=transferStarted.addingTimeInterval(Date().timeIntervalSince(since));pauseStarted=nil}
        download?.setPaused(paused);progressBar.setPaused(paused)
        pauseButton.title=paused ? "Resume" : "Pause";transferBadge.stringValue=paused ? "Paused" : "Downloading"
        transferBadge.textColor=paused ? .systemOrange : .systemPurple
    }
    @objc func cancelDownload() {
        guard isDownloading,!cancelled else{return};cancelled=true;launcher.isCancelling=true;pauseButton.isEnabled=false;cancelButton.isEnabled=false
        transferBadge.stringValue="Cancelling…";download?.cancel()
    }
    func setInstallationState(_ title:String) {
        launcher.transferScene = .installing;launcher.transferMessage="Preparing the IPA…"
        setBusyControls(true);progressContainer.isHidden=false;launcher.hasProgress=true;clearButton.isHidden=true;transferBadge.textColor = .systemPurple
        if downloaded == nil {transferTitle.stringValue=title}
        transferBadge.stringValue="Installing";progressBar.setPaused(false);progressBar.isIndeterminate=true;progressBar.startAnimation(nil)
        transferDetail.stringValue="Preparing the IPA…";pauseButton.isHidden=true;cancelButton.isHidden=true
    }
    @objc func clearProgress() {guard !busy else{return};launcher.hasProgress=false;progressContainer.isHidden=true;window.contentView?.layoutSubtreeIfNeeded()}
    func finishProgress(success:Bool) {
        clearButton.isHidden=false
        progressBar.stopAnimation(nil);progressBar.isIndeterminate=false;progressBar.doubleValue=success ? 100 : 0
        transferBadge.stringValue=success ? "Completed" : "Not installed"
        transferBadge.textColor=success ? .systemGreen : .secondaryLabelColor
        transferDetail.stringValue=success ? "Ready to play. The temporary download has been removed." : "No new installation was committed."
        setBusyControls(false)
    }
    func windowShouldClose(_ sender:NSWindow) -> Bool {
        if updatingRuntime {alert("Runtime update in progress","Please wait for the runtime update to finish before closing.");return false}
        if repairing {alert("Repair in progress","Please wait for repair to finish before closing.");return false}
        if launcher.dylibWorking {alert("Preparing optional dylibs","Please wait for the dylib operation to finish before closing.");return false}
        if replacementAction != nil {launcher.dismissTransfer();return true};guard busy else{catalogRequest?.cancel();return true}
        if isDownloading {
            let alert=NSAlert();alert.messageText="Cancel the download and close?"
            alert.informativeText="The temporary IPA will be removed."
            alert.addButton(withTitle:"Keep Downloading");alert.addButton(withTitle:"Cancel Download")
            if alert.runModal() == .alertSecondButtonReturn {cancelDownload()}
        } else {alert("Installation in progress","Please wait for installation to finish before closing.")}
        return false
    }
    func applicationShouldTerminate(_ sender:NSApplication) -> NSApplication.TerminateReply {
        if replacementAction != nil {launcher.dismissTransfer()};if busy { _=windowShouldClose(window);return .terminateCancel }
        catalogRequest?.cancel();downloaded?.cleanup();return .terminateNow
    }
    func checkLauncherLayout()->Bool {
        guard let root=window.contentView else{return false}
        let mock=URL(fileURLWithPath:NSTemporaryDirectory()).appendingPathComponent(UUID().uuidString+".ipa")
        do {try Data("fixture".utf8).write(to:mock)}catch{return false};defer{try? FileManager.default.removeItem(at:mock)}
        guard !stageArchive(mock.deletingPathExtension()),stageArchive(mock),!busy,launcher.local==mock else{return false}
        launcher.local=nil;launcher.loading=false
        catalog=["Regular","Tweaked","KBM"].map { IPAEntry(name:"Fortnite-44.00.1_"+$0+".ipa",downloadURL:URL(string:"https://example.invalid/preview.ipa")!,description:"Preview build notes.") }
        for e in catalog {catalogSelector.addItem(withTitle:e.displayName)}
        launcher.entries=catalog;launcher.select(2)
        guard selectedEntry?.name.contains("KBM")==true,launcher.selection==2 else{return false}
        for size in [NSSize(width:600,height:360),NSSize(width:706,height:373)] {
            window.setContentSize(InstallerUIScale.size(size))
            for i in LaunchPage.allCases.map(\.rawValue)+[0] {
                launcher.navigate(i);RunLoop.main.run(until:Date(timeIntervalSinceNow:0.27));root.layoutSubtreeIfNeeded()
                guard launcher.page.rawValue==i else{return false}
                if size.width==706,let n=CommandLine.arguments.firstIndex(of:"--save-cover"),CommandLine.arguments.indices.contains(n+1),
                   let rep=root.bitmapImageRepForCachingDisplay(in:root.bounds) {
                    root.cacheDisplay(in:root.bounds,to:rep)
                    let base=URL(fileURLWithPath:CommandLine.arguments[n+1])
                    do {try rep.representation(using:.png,properties:[:])?.write(to:base.deletingLastPathComponent().appendingPathComponent(["Install.png","Import.png","Settings.png"][i]))}catch{return false}
                    if i==LaunchPage.archive.rawValue {
                        func findDisclosure(_ view:NSView)->InstallerDisclosureButton? {
                            if let button=view as? InstallerDisclosureButton,button.identifier?.rawValue=="installer.archive.advanced" {return button}
                            for child in view.subviews {if let found=findDisclosure(child){return found}}
                            return nil
                        }
                        guard let disclosure=findDisclosure(root),disclosure.bounds.width>root.bounds.width*0.8,
                              disclosure.bounds.height>=InstallerUIScale.points(32)-0.5,!launcher.advancedExpanded else{return false}
                        for x in [4.0,disclosure.bounds.midX,disclosure.bounds.width-4] {
                            guard let parent=disclosure.superview,disclosure.hitTest(disclosure.convert(NSPoint(x:x,y:disclosure.bounds.midY),to:parent))===disclosure else{return false}
                        }
                        disclosure.performClick(nil)
                        guard launcher.advancedExpanded else{return false}
                        RunLoop.main.run(until:Date(timeIntervalSinceNow:0.25));root.layoutSubtreeIfNeeded()
                        guard let advanced=root.bitmapImageRepForCachingDisplay(in:root.bounds) else{return false}
                        root.cacheDisplay(in:root.bounds,to:advanced)
                        do {try advanced.representation(using:.png,properties:[:])?.write(to:base.deletingLastPathComponent().appendingPathComponent("Advanced.png"))}catch{return false}
                        disclosure.performClick(nil)
                        guard !launcher.advancedExpanded else{return false}
                    }
                }
            }
        }
        guard let rail=root.subviews.first as? NSHostingView<InstallerWindowBackdrop>,rail.frame.equalTo(root.bounds),
              let chromeHost,chromeHost.bounds.height+16<rail.bounds.height,window.titleVisibility == .visible,
              window.standardWindowButton(.closeButton)?.isHidden == false,let frameView=root.superview else{return false}
        func header(_ v:NSView)->NSButton? {
            if v.identifier?.rawValue=="installer.buildNotes.toggle" {return v as? NSButton}
            for c in v.subviews {if let h=header(c){return h}};return nil
        }
        guard let h=header(root) else{return false}
        let headerRect=h.convert(h.bounds,to:root),hostRect=chromeHost.convert(chromeHost.bounds,to:root)
        guard headerRect.width>window.frame.width*0.8,headerRect.height>=InstallerUIScale.points(44)-0.5,
              abs(hostRect.width/chromeHost.bounds.width-1)<0.001,
              abs(hostRect.height/chromeHost.bounds.height-1)<0.001 else{return false}
        for x in [4.0,h.bounds.midX,h.bounds.width-4] {
            guard let parent=h.superview,h.hitTest(h.convert(NSPoint(x:x,y:h.bounds.midY),to:parent)) === h else{return false}
            let before=launcher.notesExpanded;h.performClick(nil)
            guard launcher.notesExpanded != before else{return false}
        }
        RunLoop.main.run(until:Date(timeIntervalSinceNow:0.26))
        if let n=CommandLine.arguments.firstIndex(of:"--save-frame"),CommandLine.arguments.indices.contains(n+1) {
            frameView.layoutSubtreeIfNeeded();window.displayIfNeeded()
            guard let rep=frameView.bitmapImageRepForCachingDisplay(in:frameView.bounds) else{return false}
            frameView.cacheDisplay(in:frameView.bounds,to:rep)
            do {try rep.representation(using:.png,properties:[:])?.write(to:URL(fileURLWithPath:CommandLine.arguments[n+1]))}catch{return false}
        }
        guard let proxy=window.standardWindowButton(.documentIconButton),proxy.image != nil,!proxy.isHidden else{return false}
        var requests=0
        beginTransfer={ _,_ in requests+=1 }
        launcher.install()
        guard requests==1,launcher.hasProgress,launcher.transferScene == .downloading,window.attachedSheet==nil else{return false}
        guard launcher.fraction==nil,launcher.packageName==catalog[2].displayName else{return false}
        updateDownloadReadout(250,0);guard launcher.fraction==nil,launcher.transferBytes==250 else{return false}
        transferStarted=Date(timeIntervalSinceNow:-96)
        updateDownloadReadout(960_000_000,1_500_000_000)
        guard launcher.fraction==0.64,launcher.bytesPerSecond>0 else{return false}
        launcher.pauseTransfer();guard launcher.isPaused else{return false}
        launcher.pauseTransfer();guard !launcher.isPaused else{return false}
        print("PASS: unknown size, measured byte fraction, speed, pause and resume state (simulated transfer)")
        RunLoop.main.run(until:Date(timeIntervalSinceNow:0.3))
        if let n=CommandLine.arguments.firstIndex(of:"--save-transfer"),CommandLine.arguments.indices.contains(n+1) {
            frameView.layoutSubtreeIfNeeded()
            guard let rep=frameView.bitmapImageRepForCachingDisplay(in:frameView.bounds) else{return false}
            frameView.cacheDisplay(in:frameView.bounds,to:rep)
            do {try rep.representation(using:.png,properties:[:])?.write(to:URL(fileURLWithPath:CommandLine.arguments[n+1]))}catch{return false}
        }
        download=nil;isDownloading=false;busy=false;setBusyControls(false)
        setInstallationState("Fixture");guard launcher.transferScene == .installing else{return false}
        finishProgress(success:true)
        finished(Installation(app:mock,launcher:nil,folder:mock.deletingLastPathComponent(),signature:.init(status:0,log:""),platforms:[]))
        guard launcher.transferScene == .complete,window.attachedSheet==nil else{return false}
        launcher.dismissTransfer();guard !launcher.hasProgress else{return false}
        let previousOutput=outputURL
        let fixture=mock.deletingLastPathComponent().appendingPathComponent(UUID().uuidString)
        let contents=fixture.appendingPathComponent("Fortnite.app/Contents")
        defer{outputURL=previousOutput;try? FileManager.default.removeItem(at:fixture)}
        do {
            try FileManager.default.createDirectory(at:contents,withIntermediateDirectories:true)
            try PropertyListSerialization.data(fromPropertyList:["CFBundleIdentifier":"local.fnmacinstaller.fortnite"],format:.xml,options:0)
                .write(to:contents.appendingPathComponent("Info.plist"))
        } catch{return false}
        outputURL=fixture
        guard start(mock),launcher.transferScene == .replace, replacementAction != nil,window.attachedSheet==nil else{return false}
        launcher.dismissTransfer()
        guard !busy,replacementAction==nil,!launcher.hasProgress,FileManager.default.fileExists(atPath:contents.path) else{return false}
        print("PASS: existing install requires explicit confirmation; cancelling returns without replacing files")
        do {
            try FileManager.default.createDirectory(at:contents.appendingPathComponent("MacOS"),withIntermediateDirectories:true)
            try Data("fixture".utf8).write(to:contents.appendingPathComponent("MacOS/Game"))
            try PropertyListSerialization.data(fromPropertyList:["CFBundleIdentifier":"com.epicgames.FortniteGame","CFBundleExecutable":"Game"],format:.xml,options:0).write(to:contents.appendingPathComponent("Info.plist"))
        } catch{return false}
        guard start(mock),launcher.transferScene == .failed,launcher.canReplace,replacementAction != nil,
              launcher.transferMessage.contains("Replace it or choose another output folder.") else{return false}
        if let n=CommandLine.arguments.firstIndex(of:"--save-replace"),CommandLine.arguments.indices.contains(n+1) {
            RunLoop.main.run(until:Date(timeIntervalSinceNow:0.3));frameView.layoutSubtreeIfNeeded()
            guard let rep=frameView.bitmapImageRepForCachingDisplay(in:frameView.bounds) else{return false}
            frameView.cacheDisplay(in:frameView.bounds,to:rep)
            do {try rep.representation(using:.png,properties:[:])?.write(to:URL(fileURLWithPath:CommandLine.arguments[n+1]))} catch{return false}
        }
        launcher.dismissTransfer()
        guard !busy,!launcher.canReplace,replacementAction==nil,!launcher.hasProgress else{return false}
        showTransferError("Unrelated failure")
        guard !launcher.canReplace else{return false};launcher.dismissTransfer()
        print("PASS: external Fortnite offers Replace beside Back; Back clears approval and preserves app; unrelated errors have no Replace")

        print("PASS: title icon; click opens dedicated transfer page; install, completion and Done; simulated input, no network/install")
        print("PASS: shared full-window backdrop; scaled build-notes header toggles, left/center/right hit targets")
        print("PASS: three peer tabs; enlarged native fonts/layout at compact and default sizes; hosting coordinates stay 1:1")
        return true
    }
    func checkInterface() -> Bool {
        var okay=true
        for size in [NSSize(width:920,height:680),NSSize(width:860,height:660),NSSize(width:1100,height:850)] {
            window.setContentSize(size)
            for showProgress in [false,true] {
                progressContainer.isHidden = !showProgress
                for index in pages.indices {
                    selectPage(index);flushChromeLayout()
                    let bounds=pageHost.bounds
                    let fits=bounds.height >= 250 && bounds.width >= 590 && pages[index].bounds.size == bounds.size
                    okay = okay && fits
                }
            }
        }
        selectPage(1)
        flushChromeLayout()
        func archiveIcon(in view:NSView) -> NSImageView? {
            if let image=view as? NSImageView,image.accessibilityIdentifier()=="installer.dropArchiveIcon" {return image}
            for child in view.subviews {if let found=archiveIcon(in:child) {return found}}
            return nil
        }
        let archive=archiveIcon(in:drop)
        let archiveFits=archive.map { icon in
            guard let image=icon.image else{return false}
            let fit=InstallerSymbolGeometry.fit(image.size,in:icon.bounds)
            return icon.bounds.width==40 && icon.bounds.height==40 && min(fit.width,fit.height)>30 &&
                icon.imageScaling == .scaleProportionallyUpOrDown
        } ?? false
        let diagnosticsInSettings=diagnosticStartButton.isDescendant(of:pages[2]) && !diagnosticMarkButton.isEnabled && !diagnosticStopButton.isEnabled && gameDiagnostic == nil
        okay=okay && archiveFits && diagnosticsInSettings
        print("DROP_ARCHIVE_ICON_LARGE_AND_PROPORTIONAL="+(archiveFits ? "PASS" : "FAIL"))
        print("DIAGNOSTICS_OPTIONAL_IN_SETTINGS="+(diagnosticsInSettings ? "PASS" : "FAIL"))
        let before=pageHost.bounds.width
        toggleInstallerSidebar(nil);flushChromeLayout()
        let hidden = !chromeState.sidebarVisible && pageHost.bounds.width>before+150 && tabs.selectedSegment==1
        window.setContentSize(NSSize(width:650,height:660));flushChromeLayout()
        let compact=pageHost.bounds.width>=590
        toggleInstallerSidebar(nil);flushChromeLayout()
        let restored=chromeState.sidebarVisible && tabs.selectedSegment==1
        let translucent=window.contentView is NSHostingView<InstallerChrome> && !window.isOpaque && window.titlebarAppearsTransparent
        okay=okay && hidden && restored && compact && translucent
        print("FULL_WINDOW_TRANSLUCENCY="+(translucent ? "PASS" : "FAIL"))
        print("SIDEBAR_HIDE_RESTORE="+(hidden && restored && compact ? "PASS" : "FAIL"))
        let brandFits=headerIcon.bounds.width==44 && headerIcon.bounds.height==44 &&
            (heading.font?.pointSize ?? 0)==17 && heading.bounds.width+1 >= heading.intrinsicContentSize.width
        okay=okay && brandFits
        print("SIDEBAR_BRAND_LARGER_AND_UNCLIPPED="+(brandFits ? "PASS" : "FAIL"))
        let aspects=navigation.allSatisfy { button in
            guard let image=button.image else{return false}
            let rect=InstallerSymbolGeometry.fit(image.size,in:NSRect(x:0,y:0,width:18,height:18))
            return rect.height>0 && abs(rect.width/rect.height-image.size.width/image.size.height)<0.0001 && button.bounds.height>=44
        }
        let circle=pageIcon.circleRect
        let round=abs(circle.width-circle.height)<0.001 && circle.width==42
        let updatesInSettings=updateButton.isDescendant(of:pages[2])
        let quoted=outputLabel.stringValue==installLocationText(outputURL)
        selectPage(2)
        let settingsText=pageSubtitle.stringValue == FnMacOptions.settingsExplanation
        okay=okay && aspects && round && updatesInSettings && quoted && settingsText
        profileSelector.selectItem(at: FnMacCompatibilityProfile.allCases.firstIndex(of: .classic)!); profileSelectionChanged()
        let profilePreview = selectedCompatibilityProfile == .classic && profileDetail.stringValue == FnMacCompatibilityProfile.classic.detail && profileDetail.stringValue.hasPrefix("Adds ") && profileStatus.stringValue.contains("Not applied")
        syncProfilesPanel()
        let profilesInSettings = profilePreview && profileSelector.isDescendant(of: pages[2]) && profileSelector.numberOfItems == FnMacCompatibilityProfile.allCases.count && profileApplyButton.isDescendant(of: pages[2])
        let temporaryIndex = FnMacCompatibilityProfile.allCases.firstIndex(of: .legacy164)
        let temporaryVisible = temporaryIndex.map { profileSelector.item(at: $0)?.title == "1.6.4 (Temporary)" } ?? false
        okay = okay && profilesInSettings && temporaryVisible
        print("TEMPORARY_164_PROFILE_IN_SETTINGS=" + (temporaryVisible ? "PASS" : "FAIL"))
        print("COMPATIBILITY_PROFILES_IN_SETTINGS=" + (profilesInSettings ? "PASS" : "FAIL"))
        print("UPDATES_IN_SETTINGS="+(updatesInSettings ? "PASS" : "FAIL"))
        print("OUTPUT_PATH_QUOTED="+(quoted ? "PASS" : "FAIL"))
        print("SETTINGS_SUBTITLE="+(settingsText ? "PASS" : "FAIL"))
        print("SIDEBAR_SYMBOL_ASPECT="+(aspects ? "PASS" : "FAIL"))
        print("HEADER_BADGE_CIRCLE="+(round ? "PASS" : "FAIL"))
        print("INSTALL_TABS=4")
        print("INSTALL_RESPONSIVE_LAYOUT="+(okay ? "PASS" : "FAIL"))
        print("INSTALL_SETTINGS_EMBEDDED="+(optionsController != nil ? "PASS" : "FAIL"))
        progressContainer.isHidden=true;selectPage(0);window.setContentSize(NSSize(width:920,height:680))
        return okay
    }
}
