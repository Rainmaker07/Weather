import Foundation

/// The build's screenshots open the app on particular screens. None of this is in the TestFlight build.
enum LaunchArgument {
    static func isSet(_ name: String) -> Bool {
        #if DEBUG
        ProcessInfo.processInfo.arguments.contains(name)
        #else
        false
        #endif
    }

    static func value(_ name: String) -> String? {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        guard let i = arguments.firstIndex(of: name), arguments.indices.contains(i + 1) else { return nil }
        return arguments[i + 1]
        #else
        nil
        #endif
    }
}
