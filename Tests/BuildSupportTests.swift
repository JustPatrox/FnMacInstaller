import Foundation

let original = "51e4755b12a1eb06a0fc298f95ebbb8a9d74e1aa88162540066f1ed3e26fc8a9"
let corrected = "970eebb399fa3002c9d91ddcd18e66b1f7fa8a50f67773c7ff8c3f5d06b95da2"
func require(_ test: Bool, _ label: String) {
    guard test else { fatalError("FAILED: " + label) }
}
require(SupportedBuilds.accepts(original), "original build retained")
require(SupportedBuilds.accepts(corrected), "corrected build accepted")
require(SupportedBuilds.executableSHA256.count == 7, "only seven verified builds")
require(SupportedBuilds.supportedVersions == Set(["44.00","44.00.1"]),"only verified game versions")
require(SupportedBuilds.accepts(original,version:"44.00"),"original version/hash tuple accepted")
require(!SupportedBuilds.accepts(original,version:"44.00.1"),"old digest cannot masquerade as a hotfix")
let hotfixHashes=[
 "5041e9d208ccafe25e554150a26d82ec031a94811f84278812a64dc85e48253f",
 "2c5f98846ed5454c75e2f131bff76a6946448e0c2052108830f6f67d3e8a33ed",
 "16c6c66587028d689e7a96eb0e41243210ecf49d7026759ed43432a865d0567d"]
for hash in hotfixHashes {
 require(SupportedBuilds.accepts(hash,version:"44.00.1"),"verified 44.00.1 tuple accepted")
 require(!SupportedBuilds.accepts(hash,version:"44.00"),"hotfix digest cannot masquerade as old version")
 require(!SupportedBuilds.accepts(hash,version:"44.00.2"),"future version not silently accepted")
 require(!SupportedBuilds.accepts(hash,version:"44.0.1"),"no loose version matching")
}
require(!SupportedBuilds.accepts(String(repeating: "0", count: 64)), "unknown build rejected")
require(!SupportedBuilds.accepts(String(corrected.dropLast()) + "3"), "one-character change rejected")
require(!SupportedBuilds.accepts(corrected.uppercased()), "no loose matching")
require(!SupportedBuilds.accepts(""), "empty digest rejected")
require(!SupportedBuilds.accepts(corrected + "\n"), "malformed digest rejected")
require(SupportedBuilds.accepts("7b8c9c07af8f86aea1f1d7cd33c40e88b5f5c5f35ecef068f7e39b1c742f2c35"), "Tweaked fixed accepted")
require(SupportedBuilds.accepts("bf8a5766161efe3f87f2590d7fd5717829125678f42e51ad48c992447ad8b19b"), "Regular fixed accepted")
print("BUILD_SUPPORT_TESTS_OK: seven verified identities accepted; mismatched versions and unknown/malformed hashes rejected")
