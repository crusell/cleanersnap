import Foundation
import SnapCore

extension SystemTiling {
    /// Stage Manager arranges windows itself, so nothing is tiled then.
    static var isStageManagerOn: Bool {
        (CFPreferencesCopyAppValue("GloballyEnabled" as CFString, "com.apple.WindowManager" as CFString) as? NSNumber)?.boolValue == true
    }

    /// Reads the settings as they are now. CleanerSnap never changes them.
    static func current() -> SystemTiling {
        let domain = "com.apple.WindowManager" as CFString
        CFPreferencesAppSynchronize(domain)
        return SystemTiling(ignored: UserDefaults.standard.bool(forKey: "IgnoreSystemTiling")) {
            (CFPreferencesCopyAppValue($0 as CFString, domain) as? NSNumber)?.boolValue
        }
    }
}
