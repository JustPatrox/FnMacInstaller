import Foundation
let target = URL(fileURLWithPath: CommandLine.arguments[1])
let template = URL(fileURLWithPath: CommandLine.arguments[2])
try CompatibilityRuntime.enable(in: target, from: template)
guard CompatibilityRuntime.supportsProfiles(target) else { fatalError("Capability not installed") }
print("INSTALLED_GAME_COPY_PROFILE_SUPPORT=PASS")
