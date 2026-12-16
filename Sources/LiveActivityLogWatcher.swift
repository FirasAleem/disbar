import Foundation

/// Streams the public unified log so Disbar reacts the moment macOS starts a Protection Override
/// Live Activity or re-shows its fallback menu bar icon, instead of waiting for a timer.
final class LiveActivityLogWatcher {
    private var process: Process?
    private var buffer = Data()
    private let onEvent: () -> Void
    private var shouldRun = false

    init(onEvent: @escaping () -> Void) { self.onEvent = onEvent }

    func start() {
        shouldRun = true
        guard process == nil else { return }
        let p = Process()
        // `log` block-buffers its output into a pipe, so events arrived seconds late. Running it under
        // a pseudo-terminal (via `script`) makes it line-buffered.
        p.executableURL = URL(fileURLWithPath: "/usr/bin/script")
        p.standardInput = FileHandle.nullDevice
        p.arguments = [
            "-q", "/dev/null", "/usr/bin/log",
            "stream", "--style", "compact", "--level", "default", "--predicate",
            #"(process == "MenuBarAgent" AND category == "liveActivities" AND eventMessage CONTAINS "active") OR (process == "AXVisualSupportAgent" AND eventMessage CONTAINS "Showing the menu extra")"#
        ]
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = FileHandle.nullDevice
        pipe.fileHandleForReading.readabilityHandler = { [weak self] h in
            let data = h.availableData
            guard let self, !data.isEmpty else { return }
            self.buffer.append(data)
            while let nl = self.buffer.firstIndex(of: 0x0A) {
                let line = String(decoding: self.buffer[..<nl], as: UTF8.self)
                self.buffer.removeSubrange(...nl)
                // Ignore the stream header and "dismissed" states.
                if line.contains(": active") || line.contains("Showing the menu extra") {
                    self.onEvent()
                }
            }
        }
        p.terminationHandler = { [weak self] _ in
            DispatchQueue.main.async {
                guard let self else { return }
                self.process = nil
                if self.shouldRun {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2) { if self.shouldRun { self.start() } }
                }
            }
        }
        do { try p.run(); process = p } catch { process = nil }
    }

    func stop() {
        shouldRun = false
        process?.terminate()
        process = nil
    }
}
