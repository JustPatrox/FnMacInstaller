import SwiftUI
import AppKit

struct AssetUpdateView:View {
    @ObservedObject var manager:AssetUpdateAssistant
    let busy:()->Bool
    @State private var showFolders=false
    var body:some View {
        VStack(spacing:0) {
            ScrollView {
                VStack(alignment:.leading,spacing:16) {
                    Label("Update Assets",systemImage:"arrow.triangle.2.circlepath.circle.fill")
                        .font(.system(size:25,weight:.bold))
                    Text("Download requested game resources into this Fortnite installation.")
                        .foregroundStyle(.secondary)
                    GroupBox {
                        VStack(alignment:.leading,spacing:10) {
                            Text("Overview").bold()
                            Text("This assistant reads Fortnite’s download requests, closes only the selected Fortnite, downloads the resource batch, then places it in its game-data folder.")
                            Text("Base game update: click Start Update and leave Fortnite alone while requests are collected.")
                            Text("Game mode install: click Start Update, choose the mode in Fortnite, then click Download.")
                            Label("After Fortnite closes, leave it closed until the assistant says Batch ready. Then reopen it and click Download so the game can verify and finish installation.",systemImage:"exclamationmark.triangle.fill")
                                .foregroundStyle(.orange)
                            Text("ESP-CON-000 may also indicate a network or service problem. This assistant handles resource downloads requested by the game, not every connection error.")
                                .font(.caption).foregroundStyle(.secondary)
                            Text("Based on FnMacAssistant’s Update Assistant by Isacucho / Altermine.")
                                .font(.caption).foregroundStyle(.secondary)
                        }.frame(maxWidth:.infinity,alignment:.leading).padding(8)
                    }
                    GroupBox {
                        VStack(alignment:.leading,spacing:0) {
                            Button {
                                withAnimation(.easeInOut(duration:0.18)){showFolders.toggle()}
                            } label: {
                                HStack(spacing:8) {
                                    Image(systemName:showFolders ? "chevron.down":"chevron.right").frame(width:14)
                                    Text("Installation & data folders").fontWeight(.semibold)
                                    Spacer(minLength:0)
                                }.frame(maxWidth:.infinity,minHeight:40,alignment:.leading)
                                    .contentShape(Rectangle())
                            }.buttonStyle(.plain)
                                .accessibilityIdentifier("assets.folderDisclosure")
                                .accessibilityLabel("Installation and data folders")
                                .accessibilityValue(showFolders ? "Expanded":"Collapsed")
                            if showFolders {
                            VStack(alignment:.leading,spacing:10) {
                                HStack {
                                    Text("Fortnite application").bold();Spacer()
                                    Button("Choose…"){manager.chooseApp()}.disabled(manager.running)
                                }
                                Text(manager.app.path).font(.caption).textSelection(.enabled)
                                HStack {
                                    Text("Game data").bold();Spacer()
                                    Button("Detect"){manager.detect()}.disabled(manager.running)
                                    Button("Choose folder…"){manager.chooseData()}.disabled(manager.running)
                                }
                                Text(manager.root?.path ?? "Not selected").font(.caption).textSelection(.enabled)
                            }.padding(.top,8).padding(.bottom,8)
                            }
                        }.padding(8)
                    }
                }.padding(20)
            }
            Divider()
            VStack(alignment:.leading,spacing:10) {
                HStack {
                    if manager.running {
                        Button("Stop"){manager.stop()}
                        if manager.total>0 {Button(manager.paused ? "Resume":"Pause"){manager.togglePause()}}
                    } else {
                        Button("Start Update"){
                            manager.start()
                            if manager.root==nil {showFolders=true}
                        }.buttonStyle(.borderedProminent).tint(.purple)
                        Button("Open Fortnite"){manager.openGame()}
                    }
                    Spacer()
                    Toggle("Show console logs",isOn:$manager.showConsole).toggleStyle(.checkbox)
                }
                Text(manager.status).font(.system(size:12,weight:.medium)).textSelection(.enabled).fixedSize(horizontal:false,vertical:true)
                if manager.total>0 {
                    ProgressView(value:Double(manager.downloaded),total:Double(manager.total)).tint(.purple)
                    Text(ByteCountFormatter.string(fromByteCount:manager.downloaded,countStyle:.file)+" of "+ByteCountFormatter.string(fromByteCount:manager.total,countStyle:.file)).font(.caption)
                } else if manager.running {ProgressView().controlSize(.small)}
                if manager.showConsole {
                    ScrollView {Text(manager.log).font(.system(size:11,design:.monospaced)).frame(maxWidth:.infinity,alignment:.leading).textSelection(.enabled)}
                        .frame(height:100).padding(8).background(.black.opacity(0.15)).clipShape(RoundedRectangle(cornerRadius:8))
                }
            }.padding(20)
        }.onAppear{
            manager.installationBusy=busy
            if manager.root==nil {manager.detect(prompt:false)}
            showFolders=manager.root==nil
        }
    }
}
