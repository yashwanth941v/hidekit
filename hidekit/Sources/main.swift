import AppKit
import Carbon.HIToolbox
import Dispatch

private let finderBundleID = "com.apple.finder"
private let hideKitVersion = "2.1.9"
private let debugEnabled = ProcessInfo.processInfo.environment["HIDEKIT_DEBUG"] == "1"

private func debugLog(_ message: @autoclosure () -> String) {
    guard debugEnabled else { return }
    FileHandle.standardError.write(Data((message() + "\n").utf8))
}

private func failureLog(_ message: @autoclosure () -> String) {
    FileHandle.standardError.write(Data((message() + "\n").utf8))
}

private enum HideActions {
    private static let closeFinderWindowsSource = "tell application \"Finder\" to close every window"
    private static let closeFinderWindowsScript = NSAppleScript(
        source: closeFinderWindowsSource
    )

    static func prepare() {
        _ = closeFinderWindowsScript
    }

    private static func waitUntil(
        timeout: TimeInterval,
        interval: TimeInterval = 0.001,
        _ condition: () -> Bool
    ) -> Bool {
        if condition() { return true }
        let deadline = Date().addingTimeInterval(timeout)
        while deadline.timeIntervalSinceNow > 0 {
            RunLoop.current.run(
                mode: .default,
                before: Date().addingTimeInterval(interval)
            )
            if condition() { return true }
        }
        return condition()
    }

    private static func waitForHidden(
        _ pending: inout [NSRunningApplication],
        timeout: TimeInterval
    ) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while true {
            pending = pending.filter { !$0.isHidden }
            if pending.isEmpty { return true }
            if Date() >= deadline { return false }
            RunLoop.current.run(
                mode: .default,
                before: Date().addingTimeInterval(0.001)
            )
        }
    }

    private static func hideApp(_ app: NSRunningApplication) -> Bool {
        if app.isHidden { return true }
        let name = app.localizedName ?? app.bundleIdentifier ?? "app"
        for attempt in 0..<2 {
            _ = app.hide()
            if waitUntil(timeout: attempt == 0 ? 0.15 : 0.25, { app.isHidden }) {
                return true
            }
            if attempt == 0 {
                RunLoop.current.run(
                    mode: .default,
                    before: Date().addingTimeInterval(0.01)
                )
            }
        }
        failureLog("HideKit: could not hide \(name)")
        return false
    }

    /// Apps were already sent `hide()` together before Finder window cleanup,
    /// so wait for them once as a group and retry only the ones still visible.
    private static func finishHidingApps(_ apps: [NSRunningApplication]) -> Bool {
        var pending = apps.filter { !$0.isHidden }
        guard !pending.isEmpty else { return true }

        if waitForHidden(&pending, timeout: 0.15) { return true }
        RunLoop.current.run(
            mode: .default,
            before: Date().addingTimeInterval(0.01)
        )
        for app in pending {
            _ = app.hide()
        }
        if waitForHidden(&pending, timeout: 0.25) { return true }

        for app in pending {
            let name = app.localizedName ?? app.bundleIdentifier ?? "app"
            failureLog("HideKit: could not hide \(name)")
        }
        return false
    }

    private static func ensureFinderVisible(_ finder: NSRunningApplication) -> Bool {
        if !finder.isHidden { return true }
        for _ in 0..<2 {
            finder.unhide()
            if waitUntil(timeout: 0.25, { !finder.isHidden }) {
                return true
            }
        }
        failureLog("HideKit: Finder did not become visible")
        return false
    }

    /// Hide the frontmost app, even when it is the last visible regular app.
    @discardableResult
    static func hideFront() -> Bool {
        let workspace = NSWorkspace.shared
        guard let front = workspace.frontmostApplication else {
            failureLog("HideKit: no frontmost app")
            return false
        }

        // Launchers and menu bar apps (Raycast, Alfred, etc.) are not regular
        // apps and cannot be hidden like one. Do nothing rather than touching
        // Finder state; Karabiner leaves Command+H alone for common launchers.
        guard front.activationPolicy == .regular else {
            debugLog("frontmost app is not regular: \(front.bundleIdentifier ?? "unknown")")
            return true
        }

        func isVisibleRegular(_ app: NSRunningApplication) -> Bool {
            app.activationPolicy == .regular && !app.isHidden
        }

        // Finder cannot be hidden when it is the last visible app. If another
        // visible regular app can take focus, hide Finder normally. Otherwise
        // launch hide-all through LaunchServices so Finder's windows close
        // with HideKit's own Finder Automation permission.
        if front.bundleIdentifier == finderBundleID {
            let hasOtherVisibleApp = workspace.runningApplications.contains { app in
                app.processIdentifier != front.processIdentifier && isVisibleRegular(app)
            }
            if hasOtherVisibleApp {
                return hideApp(front)
            }
            return closeFinderWindowsViaLaunchServices()
        }

        let finder = NSRunningApplication
            .runningApplications(withBundleIdentifier: finderBundleID)
            .first

        // If Finder is visible, or is not running, the normal hide path works.
        if finder == nil || !(finder?.isHidden ?? true) {
            return hideApp(front)
        }

        // Finder is hidden. macOS refuses to hide the last visible regular app,
        // so check whether another visible regular app can take focus.
        let hasOtherVisibleApp = workspace.runningApplications.contains { app in
            app.processIdentifier != front.processIdentifier && isVisibleRegular(app)
        }

        if !hasOtherVisibleApp {
            // Unhide Finder without activating it, then wait for Finder to report
            // visible so the hide below has a fallback app and succeeds.
            guard let finder, ensureFinderVisible(finder) else { return false }
        }

        return hideApp(front)
    }

    /// Close all Finder windows by launching `HideKit hide-all` through
    /// LaunchServices, which gives macOS's Finder Automation permission to
    /// HideKit itself instead of to Karabiner's background helper.
    private static func closeFinderWindowsViaLaunchServices() -> Bool {
        let bundlePath = Bundle.main.bundlePath
        guard bundlePath.hasSuffix(".app") else {
            failureLog("HideKit: cannot locate HideKit.app bundle for Finder fallback")
            return false
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        process.arguments = ["-g", "-n", "-a", bundlePath, "--args", "hide-all"]
        do {
            try process.run()
            process.waitUntilExit()
            if process.terminationStatus != 0 {
                failureLog("HideKit: open hide-all exited with status \(process.terminationStatus)")
                return false
            }
            return true
        } catch {
            failureLog("HideKit: failed to launch hide-all for Finder fallback: \(error)")
            return false
        }
    }

    private static func activateFinder(
        _ finder: NSRunningApplication,
        workspace: NSWorkspace
    ) -> Bool {
        let isActive = {
            !finder.isHidden
                && workspace.frontmostApplication?.bundleIdentifier == finderBundleID
        }
        if isActive() { return true }
        for attempt in 0..<2 {
            if finder.isHidden {
                finder.unhide()
            }
            finder.activate(options: [])
            if waitUntil(timeout: attempt == 0 ? 0.4 : 0.25, isActive) {
                return true
            }
        }
        failureLog("HideKit: Finder did not become frontmost")
        return false
    }

    /// Close all Finder windows, bring Finder forward, and hide every other app.
    @discardableResult
    static func hideAll() -> Bool {
        let start = CFAbsoluteTimeGetCurrent()
        let workspace = NSWorkspace.shared

        guard let finder = workspace.runningApplications.first(where: {
            $0.bundleIdentifier == finderBundleID
        }) else {
            failureLog("HideKit: Finder not found")
            return false
        }

        // Compiling the AppleScript can take tens of milliseconds the first
        // time in a fresh process. Warm the compiler on a background thread
        // while Finder is being activated so closing windows isn't delayed.
        let scriptWarmupDone = DispatchSemaphore(value: 0)
        DispatchQueue.global(qos: .userInitiated).async {
            if finderHasOpenWindows(pid: finder.processIdentifier) {
                let warmup = NSAppleScript(source: closeFinderWindowsSource)
                var error: NSDictionary?
                _ = warmup?.compileAndReturnError(&error)
            }
            scriptWarmupDone.signal()
        }

        // Show and focus Finder first. Closing Finder's windows while Finder is
        // hidden, or asking other apps to hide before Finder is active, can be
        // silently dropped by macOS (the apps then stay visible and the Finder
        // window stays open). Wait briefly for Finder to come forward, then
        // close its windows and hide every other regular app.
        if !activateFinder(finder, workspace: workspace) {
            return false
        }

        // Send hide requests to every other regular app at once, instead of
        // waiting on them one after another. Their hide animations run while
        // Finder's windows are being closed below.
        let appsToHide = workspace.runningApplications.filter { app in
            app.activationPolicy == .regular
                && app.bundleIdentifier != finderBundleID
                && app.processIdentifier != finder.processIdentifier
                && !app.isHidden
        }
        for app in appsToHide {
            _ = app.hide()
        }

        var success = true
        if finderHasOpenWindows(pid: finder.processIdentifier) {
            if !closeFinderWindows(pid: finder.processIdentifier, warmupDone: scriptWarmupDone) {
                success = false
            }
        }

        if !finishHidingApps(appsToHide) {
            success = false
        }

        let elapsed = (CFAbsoluteTimeGetCurrent() - start) * 1000
        debugLog(String(
            format: "hide-all elapsed=%.2fms front=%@",
            elapsed,
            workspace.frontmostApplication?.localizedName ?? "-"
        ))
        return success
    }

    private static func finderHasOpenWindows(pid: pid_t) -> Bool {
        guard let windows = CGWindowListCopyWindowInfo(
            [.optionAll, .excludeDesktopElements],
            kCGNullWindowID
        ) as? [[CFString: Any]] else {
            return false
        }
        return windows.contains { info in
            guard let owner = info[kCGWindowOwnerPID] as? Int,
                  pid_t(owner) == pid else { return false }
            return (info[kCGWindowLayer] as? Int) == 0
        }
    }

    private static func closeFinderWindows(
        pid: pid_t,
        warmupDone: DispatchSemaphore? = nil
    ) -> Bool {
        // Wait for the background compile warmup before touching the script.
        warmupDone?.wait()
        for attempt in 0..<2 {
            let start = CFAbsoluteTimeGetCurrent()
            var error: NSDictionary?
            closeFinderWindowsScript?.executeAndReturnError(&error)
            let elapsed = (CFAbsoluteTimeGetCurrent() - start) * 1000
            if let error {
                failureLog(String(
                    format: "HideKit: close Finder windows failed after %.2fms: %@",
                    elapsed,
                    String(describing: error)
                ))
            } else {
                debugLog(String(format: "closed Finder windows in %.2fms", elapsed))
                if waitUntil(timeout: 0.15, interval: 0.005, { !finderHasOpenWindows(pid: pid) }) {
                    return true
                }
                failureLog("HideKit: Finder windows are still open after close attempt \(attempt + 1)")
            }
            if attempt == 0 {
                RunLoop.current.run(
                    mode: .default,
                    before: Date().addingTimeInterval(0.03)
                )
            }
        }
        return false
    }
}

/// A Carbon global hotkey used only by the optional standalone daemon mode.
/// Registering one needs no Accessibility permission.
private final class HotKey {
    private var ref: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private let action: () -> Void

    init(action: @escaping () -> Void) {
        self.action = action
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, _, userData in
                guard let userData else { return noErr }
                Unmanaged<HotKey>.fromOpaque(userData).takeUnretainedValue().action()
                return noErr
            },
            1,
            &eventType,
            Unmanaged.passUnretained(self).toOpaque(),
            &handler
        )
    }

    @discardableResult
    func register(keyCode: Int, modifiers: Int) -> OSStatus {
        guard ref == nil else { return noErr }
        let signature: OSType = 0x48494445 // "HIDE"
        let id = EventHotKeyID(signature: signature, id: 1)
        return RegisterEventHotKey(
            UInt32(keyCode),
            UInt32(modifiers),
            id,
            GetApplicationEventTarget(),
            0,
            &ref
        )
    }
}

private func runDaemon() -> Never {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    HideActions.prepare()

    let hotKey = HotKey { _ = HideActions.hideAll() }
    hotKey.register(keyCode: kVK_ANSI_Q, modifiers: optionKey)

    withExtendedLifetime(hotKey) {
        app.run()
    }
    exit(0)
}

private func printUsage() {
    print("""
    HideKit \(hideKitVersion) - native hide helpers for macOS

    Usage:
      HideKit hide-front              Hide the frontmost app, even the last visible app
      HideKit hide-all                Hide all other apps and close Finder windows
      HideKit daemon                  Run as an invisible Option+Q listener (no Dock or menu bar icon)
      HideKit --version               Print version
      HideKit --help                  Print this help

    Karabiner-Elements invokes hide-front and hide-all as short-lived one-shot
    commands. The daemon mode is only for users who want Option+Q without Karabiner.
    """)
}

let arguments = Array(CommandLine.arguments.dropFirst())
let command = arguments.first ?? "daemon"

switch command {
case "hide-front":
    exit(HideActions.hideFront() ? 0 : 1)
case "hide-all":
    exit(HideActions.hideAll() ? 0 : 1)
case "daemon", "serve":
    runDaemon()
case "--version", "version":
    print("HideKit \(hideKitVersion)")
    exit(0)
case "--help", "-h", "help":
    printUsage()
    exit(0)
default:
    FileHandle.standardError.write(Data("error: unknown command '\(command)'\n".utf8))
    printUsage()
    exit(64)
}
