import AppKit
import Carbon.HIToolbox

private let hotKeySignature: OSType = 0x48494445 // "HIDE"

/// A Carbon global hotkey. Registering one needs no Accessibility permission.
final class HotKey {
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
        let id = EventHotKeyID(signature: hotKeySignature, id: 1)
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

private enum HideAll {
    private static let finderBundleID = "com.apple.finder"
    private static let debug = ProcessInfo.processInfo.environment["HIDEALL_DEBUG"] == "1"
    private static let closeFinderWindowsScript = NSAppleScript(
        source: "tell application \"Finder\" to close every window"
    )

    static func log(_ message: @autoclosure () -> String) {
        guard debug else { return }
        FileHandle.standardError.write(Data((message() + "\n").utf8))
    }

    static func prepare() {
        _ = closeFinderWindowsScript
    }

    static func run() {
        let start = CFAbsoluteTimeGetCurrent()
        let workspace = NSWorkspace.shared

        guard let finder = workspace.runningApplications.first(where: {
            $0.bundleIdentifier == finderBundleID
        }) else {
            log("Finder not found")
            return
        }

        if finderHasOpenWindows(pid: finder.processIdentifier) {
            closeFinderWindows(pid: finder.processIdentifier)
        }

        if finder.isHidden {
            finder.unhide()
        }
        finder.activate(options: [])

        NSApp.hideOtherApplications(nil)

        let elapsed = (CFAbsoluteTimeGetCurrent() - start) * 1000
        log(String(
            format: "elapsed=%.2fms front=%@",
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
            log(String(format: "close Finder windows failed after %.2fms: %@", elapsed, String(describing: error)))
        } else {
            log(String(format: "closed Finder windows in %.2fms", elapsed))
        }
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
HideAll.prepare()

let hotKey = HotKey { HideAll.run() }
hotKey.register(keyCode: kVK_ANSI_Z, modifiers: optionKey)

withExtendedLifetime(hotKey) {
    app.run()
}
