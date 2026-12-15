import AppKit
import SwiftUI

private func ui(_ design:CGFloat)->CGFloat {InstallerUIScale.points(design)}

// Adapted from FnMacAssistant ContentView and DownloadsView: native window
// material, the subtle gradient, and 0.25-second leading-move + opacity transition.
// Full attribution/license: THIRD_PARTY_NOTICES/FnMacAssistant.txt.
final class InstallerChromeState:ObservableObject {
    @Published var sidebarVisible=true
    static let sidebarAnimationDuration:Double=0.25
}

private final class InstallerNativePaneHost:NSView {
    let pane:NSView
    let paneWidth:NSLayoutConstraint
    init(_ pane:NSView) {
        self.pane=pane
        paneWidth=pane.widthAnchor.constraint(equalToConstant:0)
        super.init(frame:.zero)
        pane.translatesAutoresizingMaskIntoConstraints=false
        addSubview(pane)
        NSLayoutConstraint.activate([paneWidth,
            pane.leadingAnchor.constraint(equalTo:leadingAnchor),
            pane.topAnchor.constraint(equalTo:topAnchor),
            pane.bottomAnchor.constraint(equalTo:bottomAnchor)])
    }
    required init?(coder:NSCoder) {fatalError("init(coder:) has not been implemented")}
    override func setFrameSize(_ newSize:NSSize) {
        paneWidth.constant=newSize.width
        super.setFrameSize(newSize)
    }
}

struct InstallerNativePane:NSViewRepresentable {
    let pane:NSView
    func makeNSView(context:Context) -> NSView {InstallerNativePaneHost(pane)}
    func updateNSView(_ view:NSView,context:Context) {}
    func sizeThatFits(_ proposal:ProposedViewSize,nsView:NSView,context:Context)->CGSize? {
        guard let width=proposal.width,let height=proposal.height else {return nil}
        return CGSize(width:width,height:height)
    }
}

struct InstallerChrome:View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject var state:InstallerChromeState
    let sidebar:NSView
    let main:NSView
    private var content:some View {
        ZStack {
            LinearGradient(colors:colorScheme == .dark
                ? [Color.black.opacity(0.16),Color.black.opacity(0.06)]
                : [Color.white.opacity(0.42),Color.white.opacity(0.22)],
                startPoint:.topLeading,endPoint:.bottomTrailing)
                .blur(radius:12).ignoresSafeArea()
            HStack(spacing:0) {
                if state.sidebarVisible {
                    InstallerNativePane(pane:sidebar)
                        .frame(width:210)
                        .transition(.move(edge:.leading).combined(with:.opacity))
                        .zIndex(1)
                }
                Divider()
                InstallerNativePane(pane:main)
                    .frame(maxWidth:.infinity,maxHeight:.infinity)
            }
        }.frame(maxWidth:.infinity,maxHeight:.infinity)
    }
    var body:some View {
        // This is an AppKit-owned window, not a SwiftUI Window scene. Apply
        // FnMacAssistant's material to the actual hosting content background.
        content.background(colorScheme == .dark ? .ultraThickMaterial : .regularMaterial)
    }
}

struct InstallerCardSurface:View {
    var body:some View {
        RoundedRectangle(cornerRadius:14,style:.continuous)
            .fill(.ultraThinMaterial)
            .overlay(RoundedRectangle(cornerRadius:14,style:.continuous)
                .stroke(Color.gray.opacity(0.22),lineWidth:1))
            .allowsHitTesting(false)
    }
}

enum LaunchPage:Int,CaseIterable {
    case install, archive, settings
    var title:String {["Install Fortnite","Use my IPA","Settings"][rawValue]}
    var icon:String {["arrow.down.circle","shippingbox","slider.horizontal.3"][rawValue]}
}
enum TransferScene {
    case downloading, installing, replace, complete, failed, cancelled
    var title:String {switch self {
    case .downloading:return "Downloading Fortnite";case .installing:return "Installing Fortnite"
    case .replace:return "Replace Fortnite?";case .complete:return "Installation complete"
    case .failed:return "Installation didn’t finish";case .cancelled:return "Download cancelled"}}
    var icon:String {switch self {
    case .downloading:return "arrow.down.circle";case .installing:return "shippingbox";case .replace:return "arrow.triangle.2.circlepath"
    case .complete:return "checkmark.circle";case .failed:return "exclamationmark.circle";case .cancelled:return "xmark.circle"}}
}
final class LaunchModel:ObservableObject {
    @Published var transferScene:TransferScene = .downloading
    @Published var canReplace=false
    @Published var transferMessage=""
    @Published var packageName=""
    @Published var fromCatalog=false
    @Published var transferBytes:Int64=0
    @Published var expectedBytes:Int64=0
    @Published var bytesPerSecond:Double=0
    @Published var isPaused=false
    @Published var isCancelling=false
    var fraction:Double? {expectedBytes>0 ? min(1,max(0,Double(transferBytes)/Double(expectedBytes))) : nil}
    var pauseTransfer:()->Void={};var cancelTransfer:()->Void={}
    var approve:()->Void={};var dismissTransfer:()->Void={}
    var openResult:()->Void={};var revealResult:()->Void={}
    @Published var notesExpanded=false
    @Published var page=LaunchPage.install
    @Published var busy=false
    @Published var runtimeNotice:String?
    @Published var runtimeActionEnabled=false
    var runtimeAction:()->Void={}
    @Published var entries:[IPAEntry]=[]
    @Published var selection=0
    @Published var loading=true
    @Published var catalogError=false
    @Published var destination=""
    @Published var local:URL?
    @Published var localSize=""
    @Published var advancedExpanded=false
    @Published var optionalDylibs:[OptionalDylib]=[]
    @Published var dylibMessage="Add your own optional .dylib files. The base compatibility library is managed separately."
    @Published var dylibError=false
    @Published var dylibWorking=false
    var chooseDylibs:()->Void={}
    func addDylibs(_ entries:[OptionalDylib])throws {
        let next=optionalDylibs+entries
        try OptionalDylibs.validateSelection(next)
        optionalDylibs=next
    }
    func removeDylib(_ id:UUID) {
        guard !busy else {return}
        optionalDylibs.removeAll{$0.id==id}
        dylibError=false;dylibMessage=optionalDylibs.isEmpty ? "Add your own optional .dylib files. The base compatibility library is managed separately." : "Ready to include when you click Install IPA."
    }
    @Published var hasProgress=false
    var navigate:(Int)->Void={_ in};var select:(Int)->Void={_ in}
    var choose:()->Void={};var pickDestination:()->Void={};var refresh:()->Void={};var install:()->Void={}
    var stage:(URL)->Bool={_ in false}
}
private struct DesktopMaterial:NSViewRepresentable {
    func makeNSView(context:Context)->NSVisualEffectView {
        let v=NSVisualEffectView();v.material = .hudWindow;v.blendingMode = .behindWindow;v.state = .followsWindowActiveState;return v
    }
    func updateNSView(_ v:NSVisualEffectView,context:Context){}
}
// A single backing view covers the title bar and the content, with no seam.
struct InstallerWindowBackdrop:View {
    @Environment(\.accessibilityReduceTransparency) var solid
    var body:some View {
        ZStack {
            if solid {Color(white:0.125)} else {
                DesktopMaterial()
                LinearGradient(colors:[Color.purple.opacity(0.08),Color.black.opacity(0.11)],startPoint:.topLeading,endPoint:.bottomTrailing)
            }
        }.ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
    }
}
private final class NotesHeaderButton:NSButton {
    var toggle:(()->Void)?
    @objc func activate(){toggle?()}
    override func hitTest(_ point:NSPoint)->NSView? { super.hitTest(point) == nil ? nil : self }
}
private struct NotesControl:NSViewRepresentable {
    let name:String;let expanded:Bool;let toggle:()->Void
    func makeNSView(context:Context)->NSButton {
        let b=NotesHeaderButton()
        b.title="";b.isBordered=false;b.isTransparent=true;b.setButtonType(.momentaryPushIn)
        b.identifier = .init("installer.buildNotes.toggle");b.setAccessibilityIdentifier("installer.buildNotes.toggle")
        b.target=b;b.action=#selector(NotesHeaderButton.activate);b.focusRingType = .exterior
        return b
    }
    func updateNSView(_ view:NSButton,context:Context){
        (view as? NotesHeaderButton)?.toggle=toggle
        view.setAccessibilityLabel("Build notes: "+name)
        view.setAccessibilityValue(expanded ? "Expanded" : "Collapsed")
        view.toolTip=expanded ? "Hide build notes" : "Show build notes"
    }
}
private struct GlassPlate:View {
    @Environment(\.accessibilityReduceTransparency) private var solid
    var body:some View {
        let shape=RoundedRectangle(cornerRadius:ui(14),style:.continuous)
        if solid {shape.fill(Color(white:0.18))}
        else if #available(macOS 26.0,*) {Color.clear.glassEffect(.regular,in:shape)}
        else {shape.fill(.regularMaterial)}
    }
}
private struct BuildTile:View {
    let entry:IPAEntry;let selected:Bool
    static let images=["Launcher","Run","Hammer"].map{ Bundle.main.url(forResource:$0,withExtension:"jpg").flatMap{NSImage(contentsOf:$0)} }
    var variant:Int {let n=entry.name.lowercased();return n.contains("kbm") ? 2 : n.contains("tweaked") ? 1 : 0}
    var title:String {
        if variant==0 && !entry.name.lowercased().hasPrefix("fortnite-"){return entry.displayName}
        return ["Regular","Tweaked","KBM (Recommended)"][variant]
    }
    var body:some View {
        VStack(alignment:.leading,spacing:ui(0)){
            GeometryReader { g in
                ZStack(alignment:.topTrailing){
                    if let art=Self.images[variant] ?? Self.images[0] {Image(nsImage:art).resizable().scaledToFill().frame(width:g.size.width,height:g.size.height).clipped()}
                    if selected {Image(systemName:"checkmark.circle.fill").symbolRenderingMode(.palette).foregroundStyle(.white,Color(red:0.42,green:0.23,blue:0.73)).font(.system(size:ui(19),weight:.bold)).shadow(radius:ui(3)).padding(ui(7))}
                }
            }.frame(height:ui(67)).accessibilityHidden(true)
            VStack(alignment:.leading,spacing:ui(4)){
                Text(title).font(.system(size:ui(15),weight:.semibold)).lineLimit(1)
                Text(["Standard build","Additional tweaks","Keyboard & mouse"][variant]).font(InstallerUIScale.caption).foregroundStyle(.secondary)
            }.padding(ui(11))
        }.frame(maxWidth:.infinity,alignment:.leading).background(selected ? Color.purple.opacity(0.13) : Color.primary.opacity(0.045))
         .clipShape(RoundedRectangle(cornerRadius:ui(11))).overlay(RoundedRectangle(cornerRadius:ui(11)).strokeBorder(selected ? Color(red:0.73,green:0.57,blue:0.97) : .white.opacity(0.11),lineWidth:selected ? 1.6 : 0.7))
    }
}
struct LaunchShell:View {
    @ObservedObject var model:LaunchModel
    let settings:NSView
    @Namespace private var nav
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.accessibilityReduceTransparency) private var solid
    @State private var dropFocus=false
    @State private var notesHovered=false
    private let lilac=Color(red:0.76,green:0.64,blue:1)
    private let brand=Color(red:0.43,green:0.27,blue:0.74)
    private var movement:Animation? {reduce ? nil : .easeInOut(duration:0.22)}
    private var selected:IPAEntry? {model.entries.indices.contains(model.selection) ? model.entries[model.selection] : nil}
    var body: some View {
        ZStack {
            if model.hasProgress {transferPage.transition(reduce ? .identity : .opacity)} else {
            VStack(spacing:ui(0)){
                HStack(spacing:ui(0)){
                    ForEach(LaunchPage.allCases,id:\.rawValue){tab in
                        Button{withAnimation(movement){model.navigate(tab.rawValue)}}label:{
                            ZStack(alignment:.bottom){
                                Label(tab.title,systemImage:tab.icon).font(.system(size:ui(13),weight:.semibold)).foregroundColor(model.page==tab ? .white : .white.opacity(0.74)).frame(maxWidth:.infinity,maxHeight:.infinity)
                                if model.page==tab {Capsule().fill(lilac).frame(width:ui(44),height:ui(3)).matchedGeometryEffect(id:"active",in:nav).padding(.bottom,ui(4))}
                            }.contentShape(Rectangle())
                        }.buttonStyle(.plain).accessibilityAddTraits(model.page==tab ? .isSelected : [])
                        .keyboardShortcut(KeyEquivalent(Character(String(tab.rawValue+1))),modifiers:.command)
                    }
                }.animation(movement,value:model.page).frame(height:ui(45)).background {GlassPlate()}.overlay(RoundedRectangle(cornerRadius:ui(14)).strokeBorder(Color.primary.opacity(0.10),lineWidth:0.7).allowsHitTesting(false)).padding(.horizontal,ui(20)).padding(.top,ui(10)).padding(.bottom,ui(13))
                if let notice=model.runtimeNotice {
                    Button(action:model.runtimeAction) {
                        HStack(spacing:ui(8)) {
                            Image(systemName:"arrow.triangle.2.circlepath").foregroundStyle(lilac)
                            Text(notice).lineLimit(2).minimumScaleFactor(0.85)
                            Spacer(minLength:ui(4))
                            Text("Update Runtime").fontWeight(.semibold).fixedSize().foregroundStyle(lilac)
                        }.font(.system(size:ui(12))).padding(.horizontal,ui(12)).frame(maxWidth:.infinity,minHeight:ui(36))
                         .background(brand.opacity(0.23),in:RoundedRectangle(cornerRadius:ui(9))).contentShape(Rectangle())
                    }.buttonStyle(.plain).disabled(model.busy || !model.runtimeActionEnabled)
                     .accessibilityIdentifier("installer.runtime.bundled").padding(.horizontal,ui(20)).padding(.bottom,ui(8))
                }
                ZStack {
                    switch model.page {
                    case .install: catalogue
                    case .archive: archive
                    case .settings: InstallerNativePane(pane:settings).padding(.horizontal,ui(19))
                    }
                }.id(model.page).transition(reduce ? .identity : .opacity.combined(with:.offset(y:4))).animation(movement,value:model.page)
                 .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading)

                if model.page != .settings {footer}
            }}
        }.frame(maxWidth:.infinity,maxHeight:.infinity).font(InstallerUIScale.body).controlSize(.large).preferredColorScheme(.dark)
    }
    private var transferPage:some View {
        let download=model.transferScene == .downloading
        let installing=model.transferScene == .installing
        let stem=model.packageName.lowercased()
        let cover=BuildTile.images[stem.contains("kbm") ? 2 : stem.contains("tweaked") ? 1 : 0]
        let amount={ (n:Int64) in ByteCountFormatter.string(fromByteCount:n,countStyle:.file) }
        let activeTitle=model.isCancelling ? "Cancelling…" : model.isPaused ? "Download paused" : "Downloading"
        return VStack(alignment:.leading,spacing:ui(0)){
            GeometryReader {geo in
                ZStack(alignment:.leading) {
                    Color(white:0.14)
                    if let cover { Image(nsImage:cover).resizable().scaledToFill().frame(width:geo.size.width,height:geo.size.height).clipped().accessibilityHidden(true) }
                    LinearGradient(stops:[.init(color:.black.opacity(0.82),location:0),.init(color:.black.opacity(0.54),location:0.45),.init(color:.black.opacity(0.04),location:1)],startPoint:.leading,endPoint:.trailing)
                    VStack(alignment:.leading,spacing:ui(3)) {
                        Label(model.fromCatalog ? "Catalog build" : "Local IPA",systemImage:"shippingbox.fill").font(InstallerUIScale.caption.weight(.semibold))
                        Text(model.packageName.isEmpty ? "Fortnite" : model.packageName)
                            .font(.system(size:ui(25),weight:.bold)).lineLimit(2).truncationMode(.middle)
                    }.foregroundStyle(.white).padding(.horizontal,ui(24))
                }
            }.frame(height:ui(84))
            ScrollView {
                VStack(alignment:.leading,spacing:ui(13)) {
                    HStack(spacing:ui(8)) {
                        if model.fromCatalog {phase("Download",done:!download && [.replace,.installing,.complete].contains(model.transferScene),active:download);Image(systemName:"chevron.right")}
                        phase("Install",done:model.transferScene == .complete,active:installing || model.transferScene == .replace)
                        Image(systemName:"chevron.right");phase("Ready",done:model.transferScene == .complete,active:false)
                    }.font(InstallerUIScale.caption.weight(.medium)).foregroundStyle(.secondary)
                    if download {
                        HStack(alignment:.firstTextBaseline) {
                            Text(activeTitle).font(InstallerUIScale.title2.bold());Spacer()
                            if let fraction=model.fraction {Text(fraction,format:.percent.precision(.fractionLength(0))).monospacedDigit().font(.system(size:ui(29),weight:.semibold))}
                        }
                        if let fraction=model.fraction {
                            GeometryReader {g in ZStack(alignment:.leading){
                                Capsule().fill(Color.primary.opacity(0.11));Capsule().fill(LinearGradient(colors:[brand,lilac],startPoint:.leading,endPoint:.trailing)).frame(width:g.size.width*fraction)
                            }}.frame(height:ui(8)).accessibilityLabel("Download progress").accessibilityValue(Text(fraction,format:.percent))
                        } else if !model.isPaused && !model.isCancelling {ProgressView().progressViewStyle(.linear).tint(lilac)}
                        HStack {
                            Text(model.transferBytes==0 && model.expectedBytes<=0 ? "Connecting…" : amount(model.transferBytes)+(model.expectedBytes>0 ? " of "+amount(model.expectedBytes) : " downloaded"))
                            Spacer()
                            if model.bytesPerSecond>0 && !model.isPaused && !model.isCancelling {
                                Label(amount(Int64(model.bytesPerSecond))+"/s",systemImage:"arrow.down").help("Average transfer speed")
                            }
                        }.font(InstallerUIScale.callout.monospacedDigit()).foregroundStyle(.secondary)
                    } else {
                        Text(model.transferScene.title).font(InstallerUIScale.title2.bold())
                        if installing {ProgressView().progressViewStyle(.linear).tint(lilac)}
                        Text(model.transferMessage).textSelection(.enabled).fixedSize(horizontal:false,vertical:true).font(InstallerUIScale.callout).foregroundStyle(.secondary)
                    }
                }.padding(.horizontal,ui(24)).padding(.vertical,ui(17)).frame(maxWidth:.infinity,alignment:.leading)
            }
            Divider()
            HStack(spacing:ui(10)) {
                Label(model.destination,systemImage:"folder").foregroundStyle(.secondary).font(InstallerUIScale.caption)
                    .lineLimit(1).truncationMode(.middle);Spacer()
                switch model.transferScene {
                case .downloading:
                    Button(action:model.cancelTransfer){Text("Cancel")}
                    Button(action:model.pauseTransfer){Label(model.isPaused ? "Resume" : "Pause",systemImage:model.isPaused ? "play.fill" : "pause.fill")}
                       .buttonStyle(.borderedProminent).tint(brand)
                case .replace:
                    Button("Cancel",action:model.dismissTransfer)
                    Button("Replace",action:model.approve).buttonStyle(.borderedProminent).tint(brand)
                case .complete:
                    Button("Open Fortnite",action:model.openResult);Button("Open Folder",action:model.revealResult)
                    Button("Done",action:model.dismissTransfer).keyboardShortcut(.defaultAction)
                case .failed,.cancelled:
                    if model.canReplace {Button("Replace",action:model.approve).buttonStyle(.borderedProminent).tint(brand).accessibilityIdentifier("installer.transfer.replace")}
                    Button("Back",action:model.dismissTransfer)
                default:EmptyView()
                }
            }.disabled(download && model.isCancelling).padding(.horizontal,ui(24)).padding(.vertical,ui(13))
        }.frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading)
    }
    private func phase(_ title:String,done:Bool,active:Bool)->some View {
        HStack(spacing:ui(4)){
            Image(systemName:done ? "checkmark.circle.fill" : active ? "circle.inset.filled" : "circle")
            Text(title)
        }.foregroundStyle(done ? Color.mint : active ? lilac : .secondary)
    }
    private var catalogue:some View {
        ScrollViewReader { proxy in
        ScrollView {
            VStack(alignment:.leading,spacing:ui(14)) {
                HStack {Text("Choose a build").font(InstallerUIScale.title2.bold());Spacer()
                    if !model.entries.isEmpty { Text("v"+IPAEntry.latestVersion(in:model.entries)).font(InstallerUIScale.caption.monospacedDigit()).foregroundStyle(.secondary) }
                    Button(action:model.refresh){Image(systemName:"arrow.clockwise")}.help("Refresh catalog").accessibilityLabel("Refresh catalog").disabled(model.busy || model.loading)
                }
                if model.entries.isEmpty {
                    VStack(spacing:ui(10)){ if model.loading {ProgressView().controlSize(.regular)};Text(model.loading ? "Loading available builds…" : "Catalog unavailable").foregroundStyle(.secondary)
                        if !model.loading {Button("Try again",action:model.refresh)}
                    }.frame(maxWidth:.infinity,minHeight:ui(125))
                } else {
                    LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:ui(12)),count:3),spacing:ui(12)){
                        ForEach(model.entries.indices,id:\.self){ i in
                            Button{model.select(i)}label:{BuildTile(entry:model.entries[i],selected:i==model.selection)}
                              .buttonStyle(.plain).disabled(model.busy).accessibilityAddTraits(i==model.selection ? .isSelected : []).help(model.entries[i].displayName)
                        }
                    }
                    if model.catalogError {Text("Refresh failed. Showing the last loaded catalog.").font(InstallerUIScale.caption).foregroundStyle(.secondary)}
                    if let entry=selected {
                        VStack(alignment:.leading,spacing:ui(0)) {
                            ZStack {
                                HStack(spacing:ui(9)) {
                                    Image(systemName:"doc.text").foregroundStyle(lilac)
                                    Text("Build notes").font(InstallerUIScale.callout.weight(.semibold))
                                    Text(entry.displayName).font(InstallerUIScale.caption).foregroundStyle(.secondary).lineLimit(1)
                                    Spacer(minLength:ui(4))
                                    Image(systemName:"chevron.right").font(InstallerUIScale.caption.weight(.bold)).foregroundStyle(lilac)
                                        .rotationEffect(.degrees(model.notesExpanded ? 90 : 0))
                                }.padding(.horizontal,ui(13)).accessibilityHidden(true)
                                NotesControl(name:entry.displayName,expanded:model.notesExpanded) {
                                    withAnimation(movement){model.notesExpanded.toggle()}
                                }.frame(maxWidth:.infinity,maxHeight:.infinity)
                            }.frame(maxWidth:.infinity).frame(height:ui(44)).onHover{notesHovered=$0}
                            if model.notesExpanded {
                                Divider().padding(.horizontal,ui(13))
                                Text(entry.description.isEmpty ? "No notes for this build." : entry.description)
                                   .font(InstallerUIScale.callout).textSelection(.enabled).fixedSize(horizontal:false,vertical:true)
                                   .frame(maxWidth:.infinity,alignment:.leading).padding(ui(13))
                                   .transition(.opacity)
                            }
                        }.background {
                            let shape=RoundedRectangle(cornerRadius:ui(11),style:.continuous)
                            if solid {shape.fill(Color(white:0.10))}
                            else {shape.fill(.ultraThinMaterial).overlay(shape.fill(.black.opacity(notesHovered ? 0.25 : 0.35)))}
                        }.overlay(RoundedRectangle(cornerRadius:ui(11)).strokeBorder(.white.opacity(notesHovered ? 0.22 : 0.11),lineWidth:0.8).allowsHitTesting(false))
                         .id("installer.buildNotes")
                    }
                }
            }.padding(.horizontal,ui(22)).padding(.vertical,ui(4)).frame(maxWidth:.infinity,alignment:.leading)
        }.onChange(of:model.notesExpanded) { shown in
            guard shown else{return}
            DispatchQueue.main.async {withAnimation(movement){proxy.scrollTo("installer.buildNotes",anchor:.top)}}
        }
        }
    }
    private var archive:some View {
        ScrollView {
        VStack(alignment:.leading,spacing:ui(13)){
            Text("Local IPA").font(InstallerUIScale.title2.bold())
            HStack(spacing:ui(16)){
                Image(systemName:model.local == nil ? "shippingbox" : "doc.zipper").font(.system(size:ui(29),weight:.medium)).foregroundStyle(lilac)
                VStack(alignment:.leading,spacing:ui(5)){Text(model.local?.lastPathComponent ?? "Drop an IPA here").bold().lineLimit(2)
                    Text(model.local == nil ? "Or choose a file from your Mac." : model.localSize+" · Original file is preserved").font(InstallerUIScale.callout).foregroundStyle(.secondary)}
                Spacer();Button(model.local == nil ? "Choose IPA…" : "Change…",action:model.choose).disabled(model.busy)
            }.padding(ui(18)).frame(maxWidth:.infinity,minHeight:ui(78)).background(lilac.opacity(dropFocus ? 0.18 : 0.055),in:RoundedRectangle(cornerRadius:ui(12)))
              .overlay(RoundedRectangle(cornerRadius:ui(12)).strokeBorder(lilac.opacity(dropFocus ? 1 : 0.48),style:StrokeStyle(lineWidth:1,dash:[5,4])))
              .dropDestination(for:URL.self){ urls,_ in urls.count==1 && model.stage(urls[0]) } isTargeted:{dropFocus=$0 && !model.busy}
            Text("Choosing a file won’t start the installation.").font(InstallerUIScale.caption).foregroundStyle(.secondary)
            VStack(alignment:.leading,spacing:ui(8)) {
                InstallerDisclosureHeader(title:"Advanced",expanded:$model.advancedExpanded,identifier:"installer.archive.advanced")
                    .frame(maxWidth:.infinity).frame(height:ui(32))
                if model.advancedExpanded {optionalDylibs}
            }.animation(movement,value:model.advancedExpanded)
        }.padding(.horizontal,ui(22)).padding(.vertical,ui(4))
        }
    }
    private var optionalDylibs:some View {
        VStack(alignment:.leading,spacing:ui(10)) {
            HStack(spacing:ui(10)) {
                Label("Optional dylibs",systemImage:"puzzlepiece.extension").fontWeight(.semibold)
                    .help("Up to eight ARM64 dylibs, included only with this IPA installation. Original local files are preserved.")
                Spacer()
                Button("Add dylibs…",action:model.chooseDylibs).accessibilityIdentifier("installer.dylibs.add")
                if model.dylibWorking {ProgressView().controlSize(.small).frame(width:ui(16),height:ui(16))}
            }.disabled(model.busy)
            if !model.optionalDylibs.isEmpty {
                ForEach(model.optionalDylibs) {entry in
                    HStack(spacing:ui(10)) {
                        Image(systemName:"doc.badge.gearshape").foregroundStyle(lilac)
                        VStack(alignment:.leading,spacing:ui(2)) {
                            Text(entry.name).font(InstallerUIScale.callout.weight(.medium)).lineLimit(1).truncationMode(.middle)
                            Text(entry.sizeText+" · "+entry.source).font(InstallerUIScale.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button {model.removeDylib(entry.id)} label: {Image(systemName:"xmark.circle.fill")}
                            .buttonStyle(.plain).foregroundStyle(.secondary).disabled(model.busy)
                            .accessibilityLabel("Remove "+entry.name)
                    }.padding(ui(8)).background(.primary.opacity(0.04),in:RoundedRectangle(cornerRadius:ui(7)))
                }
            }
            Text(model.dylibMessage).font(InstallerUIScale.caption)
                .foregroundColor(model.dylibError ? .orange : .secondary).fixedSize(horizontal:false,vertical:true)
        }.padding(ui(13)).background(.primary.opacity(0.035),in:RoundedRectangle(cornerRadius:ui(12)))
            .overlay(RoundedRectangle(cornerRadius:ui(12)).strokeBorder(.gray.opacity(0.22),lineWidth:0.7))
    }
    private var footer:some View {
        VStack(spacing:ui(0)){Divider();HStack(spacing:ui(10)){
            Image(systemName:"folder").foregroundStyle(lilac)
            VStack(alignment:.leading,spacing:ui(2)){Text("Install to").font(InstallerUIScale.caption).foregroundStyle(.secondary);Text(model.destination).font(InstallerUIScale.callout.weight(.medium)).lineLimit(1).truncationMode(.middle)}
            Button("Change…",action:model.pickDestination).controlSize(.regular).disabled(model.busy)
            Spacer()
            Button(action:model.install){Label(model.page == .install ? "Download & Install" : "Install IPA",systemImage:"arrow.down.circle.fill").fontWeight(.semibold).padding(.horizontal,ui(14)).frame(height:ui(33)).foregroundStyle(.white).background(brand,in:RoundedRectangle(cornerRadius:ui(8))).contentShape(Rectangle())}
              .buttonStyle(.plain).opacity(model.busy || (model.page == .install ? selected == nil : model.local == nil) ? 0.45 : 1).disabled(model.busy || (model.page == .install ? selected == nil : model.local == nil))
        }.padding(.horizontal,ui(22)).padding(.vertical,ui(13))}
    }
}
