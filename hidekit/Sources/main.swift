import AppKit
import Carbon.HIToolbox

private let finderBundleID = "com.apple.finder"
private let hideKitVersion = "2.1.4"
private let debugEnabled = ProcessInfo.processInfo.environment["HIDEKIT_DEBUG"] == "1"

private func debugLog(_ message: @autoclosure () -> String) {
    guard debugEnabled else { return }
    FileHandle.standardError.write(Data((message() + "\n").utf8))
}

private enum HideActions {
    private static let closeFinderWindowsScript = NSAppleScript(
        source: "tell application \"Finder\" to close every window"
    )

    static func prepare() {
        _ = closeFinderWindowsScript
    }

    /// Hide the frontmost app, even when it is the last visible regular app.
    static func hideFront() {
        let workspace = NSWorkspace.shared
        guard let front = workspace.frontmostApplication else { return }

        // Launchers and menu bar apps (Raycast, Alfred, etc.) are not regular
        // apps and cannot be hidden like one. Do nothing rather than touching
        // Finder state; Karabiner leaves Command+H alone for common launchers.
        guard front.activationPolicy == .regular else {
            debugLog("frontmost app is not regular: \(front.bundleIdentifier ?? "unknown")")
            return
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
                front.hide()
            } else {
                closeFinderWindows()
            }
            return
        }

        let finder = NSRunningApplication
            .runningApplications(withBundleIdentifier: finderBundleID)
            .first

        // If Finder is visible, or is not running, the normal hide path works.
        if finder == nil || !(finder?.isHidden ?? true) {
            front.hide()
            return
        }

        // Finder is hidden. macOS refuses to hide the last visible regular app,
        // so check whether another visible regular app can take focus.
        let hasOtherVisibleApp = workspace.runningApplications.contains { app in
            app.processIdentifier != front.processIdentifier && isVisibleRegular(app)
        }

        if !hasOtherVisibleApp {
            // Unhide Finder without activating it, then wait for Finder to report
            // visible so the hide below has a fallback app and succeeds.
            finder?.unhide()
            let deadline = Date().addingTimeInterval(0.25)
            while (finder?.isHidden ?? false) && deadline.timeIntervalSinceNow > 0 {
                RunLoop.current.run(
                    mode: .default,
                    before: Date().addingTimeInterval(0.0005)
                )
            }
        }

        front.hide()
    }

    /// Close all Finder windows by launching `HideKit hide-all` through
    /// LaunchServices, which gives macOS's Finder Automation permission to
    /// HideKit itself instead of to Karabiner's background helper.
    private static func closeFinderWindows() {
        let bundlePath = Bundle.main.bundlePath
        guard bundlePath.hasSuffix(".app") else {
            debugLog("cannot locate HideKit.app bundle for Finder fallback")
            return
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        process.arguments = ["-g", "-n", "-a", bundlePath, "--args", "hide-all"]
        do {
            try process.run()
            process.waitUntilExit()
            if process.terminationStatus != 0 {
                debugLog("open hide-all exited with status \(process.terminationStatus)")
            }
        } catch {
            debugLog("failed to launch hide-all for Finder fallback: \(error)")
        }
    }

    /// Close all Finder windows, bring Finder forward, and hide every other app.
    static func hideAll() {
        let start = CFAbsoluteTimeGetCurrent()
        let workspace = NSWorkspace.shared

        guard let finder = workspace.runningApplications.first(where: {
            $0.bundleIdentifier == finderBundleID
        }) else {
            debugLog("Finder not found")
            return
        }

        // Show and focus Finder first. Closing Finder's windows while Finder is
        // hidden, or asking other apps to hide before Finder is active, can be
        // silently dropped by macOS (the apps then stay visible and the Finder
        // window stays open). Wait briefly for Finder to come forward, then
        // close its windows and hide every other regular app.
        if finder.isHidden {
            finder.unhide()
        }
        finder.activate(options: [])
        let activationDeadline = Date().addingTimeInterval(0.4)
        while (finder.isHidden
            || workspace.frontmostApplication?.bundleIdentifier != finderBundleID)
            && activationDeadline.timeIntervalSinceNow > 0
        {
            RunLoop.current.run(
                mode: .default,
                before: Date().addingTimeInterval(0.001)
            )
        }

        if finderHasOpenWindows(pid: finder.processIdentifier) {
            closeFinderWindows(pid: finder.processIdentifier)
        }

        for app in workspace.runningApplications {
            guard app.activationPolicy == .regular else { continue }
            guard app.bundleIdentifier != finderBundleID else { continue }
            if !app.isHidden {
                app.hide()
            }
        }

        let elapsed = (CFAbsoluteTimeGetCurrent() - start) * 1000
        debugLog(String(
            format: "hide-all elapsed=%.2fms front=%@",
            elapsed,
            workspace.frontmostApplication?.localizedName ?? "-"
        ))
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

    private static func closeFinderWindows(pid: pid_t) {
        let start = CFAbsoluteTimeGetCurrent()
        var error: NSDictionary?
        closeFinderWindowsScript?.executeAndReturnError(&error)
        let elapsed = (CFAbsoluteTimeGetCurrent() - start) * 1000
        if let error {
            debugLog(String(
                format: "close Finder windows failed after %.2fms: %@",
                elapsed,
                String(describing: error)
            ))
        } else {
            debugLog(String(format: "closed Finder windows in %.2fms", elapsed))
        }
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

    let hotKey = HotKey { HideActions.hideAll() }
    hotKey.register(keyCode: kVK_ANSI_Z, modifiers: optionKey)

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
      HideKit hide-all                Close Finder windows, bring Finder forward, hide other apps
      HideKit daemon                  Run as an invisible Option+Z listener (no Dock or menu bar icon)
      HideKit --version               Print version
      HideKit --help                  Print this help

    Karabiner-Elements invokes hide-front and hide-all as short-lived one-shot
    commands. The daemon mode is only for users who want Option+Z without Karabiner.
    """)
}

let arguments = Array(CommandLine.arguments.dropFirst())
let command = arguments.first ?? "daemon"

switch command {
case "hide-front":
    HideActions.hideFront()
    exit(0)
case "hide-all":
    HideActions.hideAll()
    exit(0)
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
