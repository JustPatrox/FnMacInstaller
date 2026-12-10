import Foundation

// Exact identities of unprepared executables verified against local test inputs.
// This is an allowlist, not a fuzzy instruction fingerprint. Game/tweak code is
// supplied by the IPA; this installer does not implement its upstream fixes.
enum SupportedBuilds {
    static let hashesByVersion: [String:Set<String>] = ["44.00":[
        // Original Fortnite 44.00 KBM IPA.
        "51e4755b12a1eb06a0fc298f95ebbb8a9d74e1aa88162540066f1ed3e26fc8a9",
        // Fortnite-44.00_KBM_fixed.ipa supplied on 2026-12-07.
        "970eebb399fa3002c9d91ddcd18e66b1f7fa8a50f67773c7ff8c3f5d06b95da2",
        // Supplied Fortnite 44.00 Tweaked fixed and Regular fixed archives.
        "7b8c9c07af8f86aea1f1d7cd33c40e88b5f5c5f35ecef068f7e39b1c742f2c35",
        "bf8a5766161efe3f87f2590d7fd5717829125678f42e51ad48c992447ad8b19b"
    ],"44.00.1":[
        // Catalog Fortnite-44.00.1_KBM.ipa, verified on 2026-12-09.
        "5041e9d208ccafe25e554150a26d82ec031a94811f84278812a64dc85e48253f",
        // Catalog Fortnite-44.00.1.ipa (Regular) and Tweaked counterpart.
        "2c5f98846ed5454c75e2f131bff76a6946448e0c2052108830f6f67d3e8a33ed",
        "16c6c66587028d689e7a96eb0e41243210ecf49d7026759ed43432a865d0567d"
    ]]

    static var executableSHA256: Set<String> { Set(hashesByVersion.values.flatMap { $0 }) }
    static var supportedVersions: Set<String> { Set(hashesByVersion.filter { !$0.value.isEmpty }.keys) }
    static var versionDescription: String { supportedVersions.sorted { $0.compare($1,options:.numeric) == .orderedAscending }.joined(separator:", ") }

    static func accepts(_ sha256: String) -> Bool {
        executableSHA256.contains(sha256)
    }
    static func accepts(_ sha256:String,version:String) -> Bool {
        hashesByVersion[version]?.contains(sha256) == true
    }
}
