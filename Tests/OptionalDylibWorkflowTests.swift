import AppKit
import Foundation

func workflowCheck(_ value:Bool,_ name:String) {
    print(name+"="+(value ? "PASS" : "FAIL"))
    if !value {exit(1)}
}
func workflowRejects(_ name:String,_ work:()throws->Void) {
    do {try work();workflowCheck(false,name)} catch {workflowCheck(true,name)}
}
func workflowWait(_ done:()->Bool) {
    let deadline=Date(timeIntervalSinceNow:8)
    while !done(),Date()<deadline {RunLoop.main.run(until:Date(timeIntervalSinceNow:0.02))}
    workflowCheck(done(),"ASYNC_OPERATION_FINISHED")
}

let testRoot=URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
let fixtureDylib=testRoot.appendingPathComponent("Fixture.dylib")
let fixtureData=try Data(contentsOf:fixtureDylib)

_ = NSApplication.shared
NSApp.setActivationPolicy(.prohibited)
let controller=AppDelegate()
controller.buildInterface()
workflowCheck(!controller.launcher.advancedExpanded,"ADVANCED_COLLAPSED_BY_DEFAULT")
controller.selectPage(1)
let dummyIPA=testRoot.appendingPathComponent("Local.ipa")
try Data("PK\u{03}\u{04}fixture".utf8).write(to:dummyIPA)
workflowCheck(controller.stageArchive(dummyIPA),"IPA_CAN_BE_STAGED")
controller.selectPage(0);controller.selectPage(1)
RunLoop.main.run(until:Date(timeIntervalSinceNow:0.1))
workflowCheck(controller.launcher.optionalDylibs.isEmpty && !controller.busy && !controller.launcher.hasProgress,"NO_AUTOMATIC_DYLIB_SELECTION_OR_IPA_INSTALLATION")
controller.stageOptionalDylibs([fixtureDylib])
controller.stageOptionalDylibs([fixtureDylib])
workflowWait{!controller.launcher.dylibWorking}
workflowCheck(controller.launcher.optionalDylibs.count==1 && !controller.launcher.hasProgress && controller.resultURL==nil,"LOCAL_DYLIB_ADDED_ONCE_WITHOUT_INSTALLING")
workflowCheck(!controller.launcher.dylibError && !controller.busy,"CONTROLS_REENABLED_AFTER_LOCAL_SELECTION")
let selectedID=controller.launcher.optionalDylibs[0].id
controller.launcher.advancedExpanded=false
controller.launcher.advancedExpanded=true
workflowCheck(controller.launcher.local==dummyIPA && controller.launcher.optionalDylibs[0].id==selectedID && !controller.busy && !controller.launcher.hasProgress,"ADVANCED_DISCLOSURE_PRESERVES_IPA_AND_DYLIB_SELECTION_WITHOUT_INSTALLING")
let invalid=testRoot.appendingPathComponent("Invalid.dylib")
try Data("not a dynamic library".utf8).write(to:invalid)
controller.stageOptionalDylibs([invalid])
workflowWait{!controller.launcher.dylibWorking}
workflowCheck(controller.launcher.dylibError && controller.launcher.optionalDylibs.count==1 && controller.launcher.optionalDylibs[0].id==selectedID,"INVALID_FILE_PRESERVES_SELECTION")
controller.stageOptionalDylibs([fixtureDylib])
workflowWait{!controller.launcher.dylibWorking}
workflowCheck(controller.launcher.dylibError && controller.launcher.optionalDylibs.count==1 && !controller.busy,"DUPLICATE_LOCAL_FILE_REJECTED_WITHOUT_DAMAGING_SELECTION")
let second=testRoot.appendingPathComponent("Second.dylib")
try fixtureData.write(to:second)
controller.stageOptionalDylibs([second,invalid])
workflowWait{!controller.launcher.dylibWorking}
workflowCheck(controller.launcher.dylibError && controller.launcher.optionalDylibs.count==1,"FAILED_BATCH_IS_ATOMIC")
controller.launcher.removeDylib(selectedID)
workflowCheck(controller.launcher.optionalDylibs.isEmpty && !controller.busy,"OPTIONAL_DYLIB_CAN_BE_REMOVED")
controller.window.orderOut(nil)

let fakeApp=testRoot.appendingPathComponent("Prepared.app",isDirectory:true)
try FileManager.default.createDirectory(at:fakeApp,withIntermediateDirectories:true)
try FileManager.default.copyItem(at:testRoot.appendingPathComponent("Game"),to:fakeApp.appendingPathComponent("Game"))
try PropertyListSerialization.data(fromPropertyList:["CFBundleIdentifier":"local.fnmacfixture.game","CFBundleExecutable":"Game","CFBundlePackageType":"APPL","CFBundleName":"Fixture"],format:.xml,options:0).write(to:fakeApp.appendingPathComponent("Info.plist"))
let localEntry=try OptionalDylibs.read(fixtureDylib)
var baseRequests=[URL]()
try Compatibility.prepare(fakeApp,scratch:testRoot,optionalDylibs:[localEntry],bypassFetcher:{url,limit in
    baseRequests.append(url)
    let bytes:Data
    if url==BypassDownload.checksumURL {bytes=Data((ReleaseUpdater.hash(fixtureData)+"  "+BypassDownload.name+"\n").utf8)}
    else if url==BypassDownload.dylibURL {bytes=fixtureData}
    else {throw UpdateFailure(message:"Unexpected fixture URL")}
    workflowCheck(bytes.count<=limit,"BASE_FIXTURE_RESPONSE_WITHIN_LIMIT")
    return bytes
})
workflowCheck(baseRequests==[BypassDownload.checksumURL,BypassDownload.dylibURL],"BASE_LIBRARY_FETCH_SEPARATE_FROM_OPTIONAL_SELECTION")
let baseLibrary=fakeApp.appendingPathComponent("Frameworks/"+Compatibility.bypassLinkedName)
let optionalLibrary=fakeApp.appendingPathComponent("Frameworks/FnMacOptional/Fixture.dylib")
workflowCheck(baseLibrary != optionalLibrary && FileManager.default.fileExists(atPath:baseLibrary.path) && FileManager.default.fileExists(atPath:optionalLibrary.path),"BASE_AND_USER_OPTIONAL_LIBRARIES_INSTALLED_SEPARATELY")
let executableData=try Data(contentsOf:fakeApp.appendingPathComponent("Game"))
let dependencies=try AdapterLoader.dependencies(AdapterLoader.commands(executableData))
workflowCheck(dependencies.contains("@executable_path/Frameworks/FnMacOptional/Fixture.dylib") && AdapterLoader.paths.allSatisfy(dependencies.contains),"PREPARATION_LINKS_OPTIONAL_AND_EXISTING_ADAPTER_DEPENDENCIES")
let verified=try Installer.command("/usr/bin/codesign",["--verify","--deep","--strict",fakeApp.path],log:testRoot.appendingPathComponent("verify.log"))
workflowCheck(verified.status==0,"PREPARED_APP_DEEP_STRICT_SIGNATURE")
workflowCheck(try Data(contentsOf:fixtureDylib)==fixtureData,"PREPARATION_PRESERVES_SOURCE_DYLIB")
let report=try String(contentsOf:fakeApp.appendingPathComponent("FnMacInstaller-REPORT.txt"),encoding:.utf8)
workflowCheck(report.contains(localEntry.sha256),"REPORT_RECORDS_SELECTED_DYLIB_HASH")
workflowCheck(report.contains("Base compatibility library:") && report.contains("managed independently of user-selected optional dylibs"),"REPORT_SEPARATES_BASE_AND_OPTIONAL_LIBRARIES")
print("ALL_OPTIONAL_DYLIB_WORKFLOW_TESTS_PASSED")
