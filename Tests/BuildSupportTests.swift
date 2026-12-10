import Foundation

let original = "51e4755b12a1eb06a0fc298f95ebbb8a9d74e1aa88162540066f1ed3e26fc8a9"
let corrected = "970eebb399fa3002c9d91ddcd18e66b1f7fa8a50f67773c7ff8c3f5d06b95da2"
func require(_ test: Bool, _ label: String) {
    guard test else { fatalError("FAILED: " + label) }
}
require(SupportedBuilds.accepts(original), "original build retained")
require(SupportedBuilds.accepts(corrected), "corrected build accepted")
require(SupportedBuilds.executableSHA256.count == 4, "only four verified builds")
require(!SupportedBuilds.accepts(String(repeating: "0", count: 64)), "unknown build rejected")
require(!SupportedBuilds.accepts(String(corrected.dropLast()) + "3"), "one-character change rejected")
require(!SupportedBuilds.accepts(corrected.uppercased()), "no loose matching")
require(!SupportedBuilds.accepts(""), "empty digest rejected")
require(!SupportedBuilds.accepts(corrected + "\n"), "malformed digest rejected")
require(SupportedBuilds.accepts("7b8c9c07af8f86aea1f1d7cd33c40e88b5f5c5f35ecef068f7e39b1c742f2c35"), "Tweaked fixed accepted")
require(SupportedBuilds.accepts("bf8a5766161efe3f87f2590d7fd5717829125678f42e51ad48c992447ad8b19b"), "Regular fixed accepted")
print("BUILD_SUPPORT_TESTS_OK: four verified identities accepted; unknown/malformed hashes rejected")
