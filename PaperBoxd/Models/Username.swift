import Foundation

/// The backend's username rule (`internal/auth/mobile.go`): 3–50 characters of
/// a–z, 0–9, _ or -. Onboarding checks against it; Edit profile adopts it in
/// Phase 8. Foundation-only so `scripts/selfcheck.sh` can compile it.
enum Username {
    static let rule = "3–50 characters, letters, numbers, _ or -."

    static func isValid(_ s: String) -> Bool {
        s.wholeMatch(of: #/[a-z0-9_-]{3,50}/#) != nil
    }
}
