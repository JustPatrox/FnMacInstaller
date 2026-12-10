import Foundation

func expect(_ value:Bool,_ name:String) {guard value else{print(name+"=FAIL");exit(1)};print(name+"=PASS")}
func put(_ value:UInt32,_ data:inout Data,_ at:Int) {for i in 0..<4 {data[at+i]=UInt8(truncatingIfNeeded:value >> (i*8))}}
func text(_ value:String,_ data:inout Data,_ at:Int) {data.replaceSubrange(at..<at+value.utf8.count,with:value.utf8)}
let constant="RequiredEntitlements".data(using:.utf16LittleEndian)!+Data([0,0])
func fixture()->Data {
 var d=Data(count:1024)
 for (at,value): (Int,UInt32) in [(0,0xfeedfacf),(4,0x100000c),(8,0),(12,2),(16,3),(20,200),
    (32,0x19),(36,152),(92,5),(96,1),(144,128),(152,512),
    (184,0x32),(188,24),(192,2),(208,0x2c),(212,24),(224,0)] {put(value,&d,at)}
 text("__TEXT",&d,40);text("__ustring",&d,104);text("__TEXT",&d,120)
 d.replaceSubrange(560..<560+constant.count,with:constant)
 return d
}
let good=fixture()
try ExperimentalIPA.check(good,memoryOffset:560,constantLength:constant.count)
expect(true,"EXPERIMENTAL_STRUCTURE_VALID")
for version in ["44.00","44.00.1","99.99.1","100.10.2.3"] {expect(ExperimentalIPA.validVersion(version),"NUMERIC_FUTURE_VERSION_"+version)}
for version in ["","44","44.00\n","44.00.1junk","../../44.00","44.00.1.2.3",String(repeating:"1",count:40)+".0"] {
 expect(!ExperimentalIPA.validVersion(version),"INVALID_VERSION_REJECTED")
}
func reject(_ name:String,_ change:(inout Data)->Void,offset:Int=560,length:Int?=nil) {
 var data=good;change(&data);let original=data
 do {try ExperimentalIPA.check(data,memoryOffset:offset,constantLength:length ?? constant.count);expect(false,name)}
 catch {expect(data==original,name)}
}
reject("ENCRYPTION_STILL_REJECTED",{put(1,&$0,224)})
reject("WRONG_CPU_STILL_REJECTED",{put(0x1000007,&$0,4)})
reject("ARM64E_STILL_REJECTED",{put(2,&$0,8)})
reject("WRONG_FILETYPE_REJECTED",{put(6,&$0,12)})
reject("ALREADY_CATALYST_REJECTED",{put(6,&$0,192)})
reject("SIMULATOR_REJECTED",{put(7,&$0,192)})
reject("TRUNCATED_HEADER_REJECTED",{$0=Data($0.prefix(20))})
reject("LOAD_COMMAND_OVERFLOW_REJECTED",{put(0xfffffff8,&$0,36)})
reject("UNALIGNED_COMMAND_REJECTED",{put(151,&$0,36)})
reject("TOOL_TABLE_OVERFLOW_REJECTED",{put(1000,&$0,204)})
reject("MISSING_IOS_PLATFORM_REJECTED",{put(0,&$0,184)})
reject("WRITABLE_MEMORY_LOCATION_REJECTED",{put(7,&$0,92)})
reject("WRONG_SECTION_REJECTED",{text("__cstring",&$0,104)})
reject("SECTION_COUNT_OVERFLOW_REJECTED",{put(2,&$0,96)})
reject("SECTION_RANGE_OVERFLOW_REJECTED",{put(0xffffffff,&$0,144)})
reject("CONSTANT_OUTSIDE_SECTION_REJECTED",{_ in},offset:800)
reject("ODD_UTF16_ALIGNMENT_REJECTED",{_ in},offset:561)
reject("CONSTANT_RANGE_OVERFLOW_REJECTED",{_ in},length:Int.max)
let receipt=BuildValidationReceipt(version:"99.99.1",sha256:String(repeating:"a",count:64),tested:false)
expect(receipt.report.contains("EXPERIMENTAL") && receipt.report.contains("not validated"),"UNTESTED_REPORT_NOT_LABELLED_VERIFIED")
print("EXPERIMENTAL_IPA_TESTS=PASS")
