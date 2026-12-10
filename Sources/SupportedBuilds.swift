// Exact identities of the user-supplied, unprepared executables tested locally.
// This is an allowlist, not a fuzzy instruction fingerprint. Game/tweak code is
// supplied by the IPA; this installer does not implement its upstream fixes.
enum SupportedBuilds {
    static let executableSHA256: Set<String> = [
        // Original Fortnite 44.00 KBM IPA.
        "51e4755b12a1eb06a0fc298f95ebbb8a9d74e1aa88162540066f1ed3e26fc8a9",
        // Fortnite-44.00_KBM_fixed.ipa supplied on 2026-12-07.
        "970eebb399fa3002c9d91ddcd18e66b1f7fa8a50f67773c7ff8c3f5d06b95da2",
        // Supplied Fortnite 44.00 Tweaked fixed and Regular fixed archives.
        "7b8c9c07af8f86aea1f1d7cd33c40e88b5f5c5f35ecef068f7e39b1c742f2c35",
        "bf8a5766161efe3f87f2590d7fd5717829125678f42e51ad48c992447ad8b19b"
    ]

    static func accepts(_ sha256: String) -> Bool {
        executableSHA256.contains(sha256)
    }
}
