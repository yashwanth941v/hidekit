#import <AppKit/AppKit.h>

static NSString *const kFinderBundleID = @"com.apple.finder";

int main(void) {
    @autoreleasepool {
        NSWorkspace *workspace = NSWorkspace.sharedWorkspace;
        NSRunningApplication *front = workspace.frontmostApplication;
        if (front == nil) {
            return 0;
        }

        // Finder has no other fallback app. Only hide it when another visible
        // regular app can take focus.
        if ([front.bundleIdentifier isEqualToString:kFinderBundleID]) {
            for (NSRunningApplication *app in workspace.runningApplications) {
                if (app.processIdentifier == front.processIdentifier) {
                    continue;
                }
                if (app.activationPolicy == NSApplicationActivationPolicyRegular && !app.isHidden) {
                    [front hide];
                    break;
                }
            }
            return 0;
        }

        NSRunningApplication *finder =
            [NSRunningApplication runningApplicationsWithBundleIdentifier:kFinderBundleID].firstObject;

        // If Finder is visible, or is not running, the normal hide path works.
        if (finder == nil || !finder.isHidden) {
            [front hide];
            return 0;
        }

        // Finder is hidden. macOS refuses to hide the last visible regular app,
        // so check whether another visible regular app can take focus.
        BOOL hasOtherVisibleApp = NO;
        pid_t frontPID = front.processIdentifier;
        for (NSRunningApplication *app in workspace.runningApplications) {
            if (app.processIdentifier == frontPID) {
                continue;
            }
            if (app.activationPolicy == NSApplicationActivationPolicyRegular && !app.isHidden) {
                hasOtherVisibleApp = YES;
                break;
            }
        }

        if (!hasOtherVisibleApp) {
            // Unhide Finder without activating it, then wait for Finder to report
            // visible so the hide below has a fallback app and succeeds.
            [finder unhide];
            NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:0.25];
            while (finder.isHidden && [deadline timeIntervalSinceNow] > 0) {
                [[NSRunLoop currentRunLoop] runMode:NSDefaultRunLoopMode
                                         beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.0005]];
            }
        }

        [front hide];
    }
    return 0;
}
