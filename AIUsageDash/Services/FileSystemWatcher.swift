import Foundation

/// Near-realtime change detection for a local path, built on a kqueue-backed
/// `DispatchSource`. Used to react to Cursor writing `state.vscdb-wal` and to
/// Claude Code appending `usage_log.jsonl` without polling on a timer.
///
/// Watches the *containing directory* rather than a single file: WAL checkpoints
/// delete and recreate `-wal`, which would invalidate a file-level descriptor.
/// A directory descriptor stays valid across that churn, and directory-write
/// events fire when any contained file is modified.
///
/// Events are debounced — a burst of WAL writes collapses into one callback.
final class FileSystemWatcher {
    private let directory: URL
    private let debounce: TimeInterval
    private let onChange: @Sendable () -> Void

    private let queue = DispatchQueue(label: "com.aiusagedash.fswatch", qos: .utility)
    private var source: DispatchSourceFileSystemObject?
    private var fd: Int32 = -1
    private var pending: DispatchWorkItem?

    init(directory: URL, debounce: TimeInterval = 0.75, onChange: @escaping @Sendable () -> Void) {
        self.directory = directory
        self.debounce = debounce
        self.onChange = onChange
    }

    deinit { stop() }

    func start() {
        queue.async { [weak self] in self?.arm() }
    }

    func stop() {
        queue.async { [weak self] in self?.disarm() }
    }

    // MARK: - Internals (always on `queue`)

    private func arm() {
        disarm()
        fd = open(directory.path, O_EVTONLY)
        guard fd >= 0 else { return }

        let src = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd, eventMask: [.write, .delete, .rename], queue: queue)

        src.setEventHandler { [weak self] in
            guard let self else { return }
            // If the directory itself was replaced, re-establish the watch.
            let flags = src.data
            if flags.contains(.delete) || flags.contains(.rename) {
                self.arm()
            }
            self.scheduleCallback()
        }
        src.setCancelHandler { [weak self] in
            guard let self, self.fd >= 0 else { return }
            close(self.fd)
            self.fd = -1
        }
        source = src
        src.resume()
    }

    private func disarm() {
        pending?.cancel()
        pending = nil
        source?.cancel()
        source = nil
    }

    private func scheduleCallback() {
        pending?.cancel()
        let work = DispatchWorkItem { [onChange] in onChange() }
        pending = work
        queue.asyncAfter(deadline: .now() + debounce, execute: work)
    }
}
