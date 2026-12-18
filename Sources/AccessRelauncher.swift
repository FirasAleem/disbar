import AppKit

/// Brings Disbar back if macOS quits it while someone is turning on Full Disk Access (issue #19).
///
/// Opening the Full Disk Access settings starts a small helper that waits for Disbar to exit and then
/// opens it again on the Allow Access step. Quitting Disbar from its own window or menu, logging out,
/// or getting access stops the helper first, so it only relaunches Disbar after an outside quit,
/// such as macOS applying the new permission.
@MainActor
enum AccessRelauncher {
    /// Passed to the reopened Disbar so setup resumes at Allow Access.
    static let resumeArgument = "--resume-access"

    static var isResuming: Bool { CommandLine.arguments.contains(resumeArgument) }

    private static var helper: Process?

    static func arm() {
        guard helper?.isRunning != true else { return }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = [
            "-c",
            #"while /bin/kill -0 "$1" 2>/dev/null; do /bin/sleep 1; done; /bin/sleep 1; exec /usr/bin/open "$2" --args "$3""#,
            "disbar-relaunch", String(getpid()), Bundle.main.bundlePath, resumeArgument,
        ]
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            helper = process
        } catch {
            helper = nil
        }
    }

    static func disarm() {
        if let helper, helper.isRunning { helper.terminate() }
        helper = nil
    }

    /// Called from applicationShouldTerminate. A quit from Disbar's own UI has no Apple Event, or one
    /// Disbar sent itself; anything else (another app asking Disbar to quit) keeps the helper armed.
    static func handleTermination() {
        guard let event = NSAppleEventManager.shared().currentAppleEvent,
              let sender = event.attributeDescriptor(forKeyword: AEKeyword(keySenderPIDAttr))?.int32Value,
              sender != getpid() else {
            disarm()
            return
        }
    }
}
