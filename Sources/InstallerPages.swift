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
        window=NSWindow(contentRect:NSRect(x:0,y:0,width:920,height:680),
            styleMask:[.titled,.closable,.miniaturizable,.resizable],backing:.buffered,defer:false)
        window.title="FnMacInstaller";window.isReleasedWhenClosed=false;window.delegate=self
        window.contentMinSize=NSSize(width:860,height:660);window.center()
        window.styleMask.insert(.fullSizeContentView)
        window.titlebarAppearsTransparent=true
        window.isOpaque=false;window.backgroundColor = .clear
        window.toolbarStyle = .unifiedCompact
        let sidebar=NSView(),main=NSView()
        chromeMainPane=main
        let content=NSHostingView(rootView:InstallerChrome(state:chromeState,sidebar:sidebar,main:main))
        content.sizingOptions=[]
        chromeHost=content;window.contentView=content
        let toolbar=NSToolbar(identifier:"FnMacInstaller.Navigation")
        toolbar.delegate=self;toolbar.displayMode = .iconOnly;toolbar.allowsUserCustomization=false
        toolbar.autosavesConfiguration=false;installerToolbar=toolbar;window.toolbar=toolbar
        if let url=Bundle.main.url(forResource:"fnmaclogo",withExtension:"png") {headerIcon.image=NSImage(contentsOf:url)}
        headerIcon.imageScaling = .scaleProportionallyUpOrDown
        headerIcon.heightAnchor.constraint(equalToConstant:44).isActive=true
        headerIcon.widthAnchor.constraint(equalToConstant:44).isActive=true
        heading.font = .systemFont(ofSize:17,weight:.bold)
        let brand=row([headerIcon,heading]);heading.setContentCompressionResistancePriority(.defaultLow,for:.horizontal)
        let nav=vertical([],spacing:8)
        for (n,title) in ["Install Fortnite","Use your IPA","Settings"].enumerated() {
            let button=InstallerSidebarButton(title:title,target:self,action:#selector(navigationChanged(_:)))
            button.tag=n;button.isBordered=false;button.setButtonType(.pushOnPushOff)
            button.image=InstallerSidebarSymbols.image(InstallerSidebarSymbols.names[n]);button.imagePosition = .imageLeading
            button.alignment = .left;button.font = .systemFont(ofSize:14,weight:.medium)
            button.heightAnchor.constraint(equalToConstant:44).isActive=true
            button.setAccessibilityIdentifier("installer.page.\(n)")
            navigation.append(button);nav.addArrangedSubview(button)
            button.widthAnchor.constraint(equalTo:nav.widthAnchor).isActive=true
        }
        let brandAndNav=vertical([brand,nav],spacing:28);pinTop(brandAndNav,in:sidebar,inset:12)
        pageHeading.font = .systemFont(ofSize:27,weight:.bold)
        pageSubtitle.font = .systemFont(ofSize:12);pageSubtitle.textColor = .secondaryLabelColor
        let icon=pageIcon
        icon.setAccessibilityLabel("Page icon")
        icon.widthAnchor.constraint(equalToConstant:42).isActive=true
        icon.heightAnchor.constraint(equalTo:icon.widthAnchor).isActive=true
        let headerText=vertical([pageHeading,pageSubtitle],spacing:4)
        let header=row([icon,headerText])
        headerText.widthAnchor.constraint(equalTo:header.widthAnchor,constant:-52).isActive=true
        pages=[downloadPage(),ownIPAPage(),settingsPage()]
        for page in pages {pin(page,in:pageHost);page.isHidden=true}
        outputButton.title="Change…";outputButton.target=self;outputButton.action=#selector(pickOutput);outputButton.bezelStyle = .rounded
        outputButton.controlSize = .small
        outputLabel.stringValue=installLocationText(outputURL);outputLabel.font = .systemFont(ofSize:12)
        outputLabel.lineBreakMode = .byTruncatingMiddle;outputLabel.maximumNumberOfLines=1
        outputLabel.setContentCompressionResistancePriority(.defaultLow,for:.horizontal)
        let locationIcon=NSImageView();locationIcon.image=NSImage(systemSymbolName:"folder",accessibilityDescription:"Install location")
        locationIcon.contentTintColor = .secondaryLabelColor
        let location=row([locationIcon,outputLabel,NSView(),outputButton])
        pin(location,in:destinationContainer)
        pin(progressCard(),in:progressContainer);progressContainer.isHidden=true
        let notice=label("It is recommended to keep VSync enabled in Fortnite. Turning it off may cause stuttering or unstable FPS.",size:11)
        notice.textColor = .secondaryLabelColor;notice.setAccessibilityIdentifier("installer.vsyncDisclaimer")
        pin(notice,in:noticeContainer)
        let body=vertical([header,pageHost,destinationContainer,progressContainer,noticeContainer],spacing:20)
        pin(body,in:main,inset:28)
        pageHost.heightAnchor.constraint(greaterThanOrEqualToConstant:270).isActive=true
        selectPage(0)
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
    func settingsPage() -> NSView {
        let controller=OptionsWindowController(embedded:true,leadingView:profilesPanel(),additionalView:vertical([diagnosticsPanel(),updatesPanel()]),onReset:{ [weak self] in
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
        guard pages.indices.contains(index) else {return}
        tabs.selectedSegment=index
        if index == 2 && !busy { syncProfilesPanel() }
        pageIcon.drawDownloadArrow=index == 0
        pageIcon.symbol=NSImage(systemSymbolName:["arrow.down.to.line","shippingbox.fill","gearshape.fill"][index],accessibilityDescription:nil)
        for (n,button) in navigation.enumerated() {button.state=n == index ? .on : .off}
        pageHeading.stringValue=["Install Fortnite","Use your own IPA","Settings"][index]
        pageSubtitle.stringValue=["Choose a version. We’ll download it and take care of the installation.",
            "Install from a file you already have on your Mac.",FnMacOptions.settingsExplanation][index]
        destinationContainer.isHidden=index == 2;noticeContainer.isHidden=index == 2
        for (n,page) in pages.enumerated() {page.isHidden=n != index}
    }
    @objc func refreshCatalogClicked() {refreshCatalog()}
    func refreshCatalog() {
        guard catalogRequest == nil,!busy else{return}
        refreshButton.isEnabled=false;catalogStatus.stringValue="Refreshing IPA catalog…"
        let request=IPATransfer(maximum:1024*1024,progress:{_,_ in}) { [weak self] result in
            guard let self else{return};self.catalogRequest=nil;self.refreshButton.isEnabled = !self.busy
            do {
                let temporary=try result.get();defer{temporary.cleanup()}
                let entries=try IPAEntry.decode(Data(contentsOf:temporary.file))
                let previous=self.selectedEntry?.name
                self.catalog=entries;self.catalogVersion.stringValue=self.latestVersion(in:entries);self.catalogSelector.removeAllItems()
                for entry in entries {
                    self.catalogSelector.addItem(withTitle:entry.displayName)
                    self.catalogSelector.lastItem?.toolTip=entry.description
                }
                if let n=entries.firstIndex(where:{$0.name==previous}) {self.catalogSelector.selectItem(at:n)}
                self.catalogSelector.isEnabled = !self.busy;self.downloadButton.isEnabled = !self.busy
                self.catalogStatus.stringValue="Choose a version below. Temporary downloads are deleted after installation."
                self.catalogSelectionChanged()
            } catch {
                self.catalogStatus.stringValue="Could not refresh the catalog. Check your connection and try Refresh."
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
        guard let entry=selectedEntry else {return}
        let title=NSAttributedString(string:entry.displayName+"\n\n",attributes:[.font:NSFont.systemFont(ofSize:15,weight:.semibold),.foregroundColor:NSColor.labelColor])
        let text=NSMutableAttributedString(attributedString:title)
        text.append(NSAttributedString(string:entry.description,attributes:[.font:NSFont.systemFont(ofSize:13),.foregroundColor:NSColor.labelColor]))
        catalogDescription.textStorage?.setAttributedString(text);catalogDescription.scrollToBeginningOfDocument(nil)
    }
    func setBusyControls(_ value:Bool) {
        choose.isEnabled = !value;drop.enabled = !value;outputButton.isEnabled = !value
        downloadButton.isEnabled = !value && !catalog.isEmpty;catalogSelector.isEnabled = !value && !catalog.isEmpty
        refreshButton.isEnabled = !value && catalogRequest == nil;updateButton.isEnabled = !value && !checkingUpdates
        profileSelector.isEnabled = !value; profileApplyButton.isEnabled = !value && !checkingUpdates; profileLocateButton?.isEnabled = !value
    }
    @objc func downloadSelected() {
        guard !busy,let entry=selectedEntry else{return}
        busy=true;isDownloading=true;cancelled=false;paused=false;transferStarted=Date();clearButton.isHidden=true
        progressContainer.isHidden=false;transferBadge.textColor = .systemPurple
        setBusyControls(true);pauseButton.isHidden=false;cancelButton.isHidden=false
        pauseButton.isEnabled=true;cancelButton.isEnabled=true;pauseButton.title="Pause"
        transferTitle.stringValue=entry.displayName;transferBadge.stringValue="Downloading"
        progressBar.reset();transferDetail.stringValue="Connecting…"
        status.stringValue="Downloading to a private temporary folder…"
        download=IPATransfer(maximum:5*1024*1024*1024,progress:{[weak self] bytes,total in
            guard let self,!self.cancelled else{return}
            self.progressBar.setDownloadProgress(received:bytes,total:total)
            let formatter=ByteCountFormatter();formatter.countStyle = .file
            let amount=formatter.string(fromByteCount:bytes)
            let rate=formatter.string(fromByteCount:Int64(Double(bytes)/max(1,Date().timeIntervalSince(self.transferStarted))))
            if total > 0 {
                let percent=self.progressBar.boundedValue
                self.transferDetail.stringValue=amount+" / "+formatter.string(fromByteCount:total)+String(format:" • %.1f%% • ",percent)+rate+"/s"
            } else {self.transferDetail.stringValue=amount+" downloaded • "+rate+"/s"}
        },completion:{[weak self] result in
            guard let self else{return};self.download=nil;self.isDownloading=false
            self.pauseButton.isHidden=true;self.cancelButton.isHidden=true
            self.busy=false;self.setBusyControls(false)
            switch result {
            case .success(let file):
                guard !self.cancelled else{file.cleanup();self.finishProgress(success:false);return}
                self.downloaded=file
                if !self.start(file.file) {file.cleanup();self.downloaded=nil;self.finishProgress(success:false)}
            case .failure(let error):
                self.finishProgress(success:false)
                self.transferBadge.stringValue=self.cancelled ? "Cancelled" : "Failed"
                self.transferDetail.stringValue=self.cancelled ? "Temporary download removed." : error.localizedDescription
                self.status.stringValue=self.cancelled ? "Download cancelled." : "Download did not complete."
            }
        })
        download?.start(entry.downloadURL)
    }
    @objc func toggleDownloadPause() {
        guard isDownloading,!cancelled else{return};paused.toggle();download?.setPaused(paused);progressBar.setPaused(paused)
        pauseButton.title=paused ? "Resume" : "Pause";transferBadge.stringValue=paused ? "Paused" : "Downloading"
        transferBadge.textColor=paused ? .systemOrange : .systemPurple
    }
    @objc func cancelDownload() {
        guard isDownloading else{return};cancelled=true;pauseButton.isEnabled=false;cancelButton.isEnabled=false
        transferBadge.stringValue="Cancelling…";download?.cancel()
    }
    func setInstallationState(_ title:String) {
        setBusyControls(true);progressContainer.isHidden=false;clearButton.isHidden=true;transferBadge.textColor = .systemPurple
        if downloaded == nil {transferTitle.stringValue=title}
        transferBadge.stringValue="Installing";progressBar.setPaused(false);progressBar.isIndeterminate=true;progressBar.startAnimation(nil)
        transferDetail.stringValue="Preparing the IPA…";pauseButton.isHidden=true;cancelButton.isHidden=true
    }
    @objc func clearProgress() {guard !busy else{return};progressContainer.isHidden=true;window.contentView?.layoutSubtreeIfNeeded()}
    func finishProgress(success:Bool) {
        clearButton.isHidden=false
        progressBar.stopAnimation(nil);progressBar.isIndeterminate=false;progressBar.doubleValue=success ? 100 : 0
        transferBadge.stringValue=success ? "Completed" : "Not installed"
        transferBadge.textColor=success ? .systemGreen : .secondaryLabelColor
        transferDetail.stringValue=success ? "Ready to play. The temporary download has been removed." : "No new installation was committed."
        setBusyControls(false)
    }
    func windowShouldClose(_ sender:NSWindow) -> Bool {
        guard busy else{catalogRequest?.cancel();return true}
        if isDownloading {
            let alert=NSAlert();alert.messageText="Cancel the download and close?"
            alert.informativeText="The temporary IPA will be removed."
            alert.addButton(withTitle:"Keep Downloading");alert.addButton(withTitle:"Cancel Download")
            if alert.runModal() == .alertSecondButtonReturn {cancelDownload()}
        } else {alert("Installation in progress","Please wait for installation to finish before closing.")}
        return false
    }
    func applicationShouldTerminate(_ sender:NSApplication) -> NSApplication.TerminateReply {
        if busy { _=windowShouldClose(window);return .terminateCancel }
        catalogRequest?.cancel();downloaded?.cleanup();return .terminateNow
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
        print("INSTALL_TABS=3")
        print("INSTALL_RESPONSIVE_LAYOUT="+(okay ? "PASS" : "FAIL"))
        print("INSTALL_SETTINGS_EMBEDDED="+(optionsController != nil ? "PASS" : "FAIL"))
        progressContainer.isHidden=true;selectPage(0);window.setContentSize(NSSize(width:920,height:680))
        return okay
    }
}
