import AppKit
import Foundation

/// Event-driven background monitor that detects macOS wallpaper, Space, display,
/// wake, and Light/Dark appearance changes with near-zero idle CPU usage.
@MainActor
public final class WallpaperMonitor {
    public enum TriggerReason: String, Sendable {
        case storeFileChanged = "Wallpaper Store Updated"
        case systemNotification = "System Wallpaper Notification"
        case activeSpaceChanged = "Active Space Changed"
        case screenParametersChanged = "Display Changed"
        case appearanceChanged = "Appearance Changed"
        case systemWake = "Wake From Sleep"
        case periodicCheck = "Scheduled Check"
    }

    private var onTrigger: ((TriggerReason) -> Void)?
    private var directoryWatcher: DispatchSourceFileSystemObject?
    private var fileWatcher: DispatchSourceFileSystemObject?
    private var watchedDirFD: Int32 = -1
    private var watchedFileFD: Int32 = -1
    private var debounceTask: Task<Void, Never>?
    private var pollTimer: Timer?
    private var distributedObservers: [NSObjectProtocol] = []
    private var workspaceObservers: [NSObjectProtocol] = []
    private var defaultObservers: [NSObjectProtocol] = []
    private var isRunning = false
    private var pollingInterval: TimeInterval = 5

    public init() {}

    deinit {
        if watchedDirFD >= 0 { close(watchedDirFD) }
        if watchedFileFD >= 0 { close(watchedFileFD) }
    }

    public func start(
        pollingInterval: TimeInterval,
        onChange: @escaping @MainActor (TriggerReason) -> Void
    ) {
        stop()
        self.onTrigger = onChange
        self.pollingInterval = pollingInterval
        self.isRunning = true

        setupStoreDirectoryWatcher()
        setupIndexPlistFileWatcher()
        setupNotificationObservers()
        configurePollingTimer(interval: pollingInterval)
    }

    public func updatePollingInterval(_ interval: TimeInterval) {
        self.pollingInterval = interval
        guard isRunning else { return }
        configurePollingTimer(interval: interval)
    }

    public func stop() {
        isRunning = false
        debounceTask?.cancel()
        debounceTask = nil

        pollTimer?.invalidate()
        pollTimer = nil

        tearDownDirectoryWatcher()
        tearDownFileWatcher()

        let distCenter = DistributedNotificationCenter.default()
        for obs in distributedObservers { distCenter.removeObserver(obs) }
        distributedObservers.removeAll()

        let wsCenter = NSWorkspace.shared.notificationCenter
        for obs in workspaceObservers { wsCenter.removeObserver(obs) }
        workspaceObservers.removeAll()

        let defCenter = NotificationCenter.default
        for obs in defaultObservers { defCenter.removeObserver(obs) }
        defaultObservers.removeAll()

        onTrigger = nil
    }

    // MARK: - Private Setup

    private func setupStoreDirectoryWatcher() {
        tearDownDirectoryWatcher()

        let path = WallpaperStoreParser.defaultStoreDirectoryURL.path
        guard FileManager.default.fileExists(atPath: path) else { return }

        let fd = open(path, O_EVTONLY)
        guard fd >= 0 else { return }
        watchedDirFD = fd

        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .extend, .rename, .delete, .attrib],
            queue: DispatchQueue.global(qos: .utility)
        )

        source.setEventHandler { [weak self] in
            let flags = source.data
            Task { @MainActor [weak self] in
                guard let self, self.isRunning else { return }
                self.scheduleDebouncedTrigger(.storeFileChanged)
                // Re-arm Index.plist file watcher in case macOS atomically replaced the file
                self.setupIndexPlistFileWatcher()
                if flags.contains(.delete) || flags.contains(.rename) {
                    try? await Task.sleep(for: .seconds(1))
                    if self.isRunning {
                        self.setupStoreDirectoryWatcher()
                        self.setupIndexPlistFileWatcher()
                    }
                }
            }
        }

        source.setCancelHandler { [fd] in
            close(fd)
        }

        directoryWatcher = source
        source.resume()
    }

    private func setupIndexPlistFileWatcher() {
        tearDownFileWatcher()

        let path = WallpaperStoreParser.defaultIndexPlistURL.path
        guard FileManager.default.fileExists(atPath: path) else { return }

        let fd = open(path, O_EVTONLY)
        guard fd >= 0 else { return }
        watchedFileFD = fd

        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .extend, .rename, .delete, .attrib],
            queue: DispatchQueue.global(qos: .utility)
        )

        source.setEventHandler { [weak self] in
            let flags = source.data
            Task { @MainActor [weak self] in
                guard let self, self.isRunning else { return }
                self.scheduleDebouncedTrigger(.storeFileChanged)
                if flags.contains(.delete) || flags.contains(.rename) {
                    try? await Task.sleep(for: .milliseconds(300))
                    if self.isRunning {
                        self.setupIndexPlistFileWatcher()
                    }
                }
            }
        }

        source.setCancelHandler { [fd] in
            close(fd)
        }

        fileWatcher = source
        source.resume()
    }

    private func tearDownDirectoryWatcher() {
        if let watcher = directoryWatcher {
            directoryWatcher = nil
            watchedDirFD = -1
            watcher.cancel()
        } else if watchedDirFD >= 0 {
            close(watchedDirFD)
            watchedDirFD = -1
        }
    }

    private func tearDownFileWatcher() {
        if let watcher = fileWatcher {
            fileWatcher = nil
            watchedFileFD = -1
            watcher.cancel()
        } else if watchedFileFD >= 0 {
            close(watchedFileFD)
            watchedFileFD = -1
        }
    }

    private func setupNotificationObservers() {
        let distCenter = DistributedNotificationCenter.default()

        let desktopObs = distCenter.addObserver(
            forName: Notification.Name("com.apple.desktop"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.scheduleDebouncedTrigger(.systemNotification)
            }
        }
        distributedObservers.append(desktopObs)

        let wallpaperChangedObs = distCenter.addObserver(
            forName: Notification.Name("com.apple.wallpaper.changed"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.scheduleDebouncedTrigger(.systemNotification)
            }
        }
        distributedObservers.append(wallpaperChangedObs)

        let themeObs = distCenter.addObserver(
            forName: Notification.Name("AppleInterfaceThemeChangedNotification"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.scheduleDebouncedTrigger(.appearanceChanged)
            }
        }
        distributedObservers.append(themeObs)

        let wsCenter = NSWorkspace.shared.notificationCenter
        let spaceObs = wsCenter.addObserver(
            forName: NSWorkspace.activeSpaceDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.scheduleDebouncedTrigger(.activeSpaceChanged)
            }
        }
        workspaceObservers.append(spaceObs)

        let wakeObs = wsCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.scheduleDebouncedTrigger(.systemWake)
            }
        }
        workspaceObservers.append(wakeObs)

        let screenObs = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.scheduleDebouncedTrigger(.screenParametersChanged)
            }
        }
        defaultObservers.append(screenObs)
    }

    private func configurePollingTimer(interval: TimeInterval) {
        pollTimer?.invalidate()
        pollTimer = nil

        guard interval >= 3 else { return }

        let timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.isRunning else { return }
                self.onTrigger?(.periodicCheck)
            }
        }
        timer.tolerance = min(2.0, interval * 0.2)
        pollTimer = timer
    }

    private func scheduleDebouncedTrigger(_ reason: TriggerReason) {
        debounceTask?.cancel()
        debounceTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled, let self, self.isRunning else { return }
            self.onTrigger?(reason)
        }
    }
}
