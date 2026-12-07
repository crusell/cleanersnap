import Foundation
import SnapCore

extension SystemTiling {
    /// Reads the settings as they are now. CleanerSnap never changes them.
    static func current() -> SystemTiling {
        let domain = "com.apple.WindowManager" as CFString
        CFPreferencesAppSynchronize(domain)
        return SystemTiling(ignored: UserDefaults.standard.bool(forKey: "IgnoreSystemTiling")) {
            (CFPreferencesCopyAppValue($0 as CFString, domain) as? NSNumber)?.boolValue
        }
    }
}
