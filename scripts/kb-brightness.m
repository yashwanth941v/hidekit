// kb-brightness - set/read the built-in keyboard backlight instantly.
//
// mac-brightnessctl uses setBrightness:forKeyboard:, which applies the
// system's 350ms manual fade. This calls the private client's
// setBrightness:fadeSpeed:commit:forKeyboard: with fade 0, so each step is
// visible immediately.
//
// Build:
//   clang -fobjc-arc -O2 -framework Foundation -o kb-brightness kb-brightness.m
//
// Usage:
//   kb-brightness get          # prints the level, 0.0000 - 1.0000
//   kb-brightness set <level>  # instantly applies a level in 0...1

#import <Foundation/Foundation.h>

@interface KeyboardBrightnessClient : NSObject
- (BOOL)setBrightness:(float)brightness
            fadeSpeed:(int)fadeSpeed
               commit:(BOOL)commit
          forKeyboard:(unsigned long long)keyboard;
- (float)brightnessForKeyboard:(unsigned long long)keyboard;
- (id)copyKeyboardBacklightIDs;
@end

static id KeyboardClient(void) {
    static id client;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSBundle *bundle = [NSBundle bundleWithPath:
            @"/System/Library/PrivateFrameworks/CoreBrightness.framework"];
        [bundle load];
        client = [[NSClassFromString(@"KeyboardBrightnessClient") alloc] init];
    });
    return client;
}

// mac-brightnessctl uses 1 and it works on Apple Silicon; the ID list is
// preferred so a machine with more than one backlight still targets the
// built-in one.
static unsigned long long KeyboardID(void) {
    NSArray *ids = [KeyboardClient() copyKeyboardBacklightIDs];
    if ([ids isKindOfClass:[NSArray class]] && ids.count > 0) {
        return [ids[0] unsignedLongLongValue];
    }
    return 1;
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        if (KeyboardClient() == nil) {
            fprintf(stderr, "kb-brightness: KeyboardBrightnessClient unavailable\n");
            return 1;
        }

        if (argc < 2 || strcmp(argv[1], "get") == 0) {
            printf("%.4f\n", [KeyboardClient() brightnessForKeyboard:KeyboardID()]);
            return 0;
        }

        if (strcmp(argv[1], "set") == 0 && argc >= 3) {
            float level = strtof(argv[2], NULL);
            if (level < 0) level = 0;
            if (level > 1) level = 1;
            [KeyboardClient() setBrightness:level
                                   fadeSpeed:0
                                      commit:YES
                                 forKeyboard:KeyboardID()];
            return 0;
        }

        fprintf(stderr, "usage: kb-brightness get | set <0...1>\n");
        return 64;
    }
}
