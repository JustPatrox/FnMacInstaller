import AppKit
import SwiftUI

// Adapted from FnMacAssistant ContentView and DownloadsView: native window
// material, the subtle gradient, and 0.25-second leading-move + opacity transition.
// Full attribution/license: THIRD_PARTY_NOTICES/FnMacAssistant.txt.
final class InstallerChromeState:ObservableObject {
    @Published var sidebarVisible=true
    static let sidebarAnimationDuration:Double=0.25
}

struct InstallerNativePane:NSViewRepresentable {
    let pane:NSView
    func makeNSView(context:Context) -> NSView {pane}
    func updateNSView(_ view:NSView,context:Context) {}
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
