import SwiftUI

/// The process entry point. ssh runs this same binary as SSH_ASKPASS: with the marker set it answers the
/// prompt over the askpass socket and exits, before AppKit or SwiftUI ever starts.
@main
enum Launcher {
    static func main() {
        #if Sparkle
        let environment = ProcessInfo.processInfo.environment
        if environment["SHARK_ASKPASS_SOCKET"] != nil {
            exit(AskpassHelper.run(arguments: CommandLine.arguments, environment: environment))
        }
        #endif
        SharkApp.main()
    }
}
