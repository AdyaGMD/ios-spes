/*
 * spesapp: put an application of /Applications on the home screen and open it, without rebuilding the
 * application database (sweetlsreset, about 15 minutes) and without a finger. For spesrun jobs.
 *
 *   spesapp register /Applications/App.app     register as a system application
 *   spesapp unregister /Applications/App.app
 *   spesapp open BUNDLE-ID                     open it (the phone must be unlocked)
 *   spesapp url URL                            open a URL, e.g. a WebGL page in Safari
 *
 * After iOSPlus10's pmregister.m and uiopen.m (LSApplicationWorkspace, looked up at run time).
 */
#import <Foundation/Foundation.h>
#include <dlfcn.h>
#include <stdio.h>
#include <string.h>

@interface LSApplicationWorkspace : NSObject
+ (instancetype)defaultWorkspace;
- (BOOL)registerApplicationDictionary:(NSDictionary *)dict;
- (BOOL)unregisterApplication:(NSURL *)url;
- (BOOL)openApplicationWithBundleID:(NSString *)bundle;
- (BOOL)openSensitiveURL:(NSURL *)url withOptions:(NSDictionary *)options;
@end

int
main(int argc, char **argv)
{
	@autoreleasepool {
		if (argc != 3) {
			fprintf(stderr, "usage: spesapp register|unregister APP | open BUNDLE-ID | url URL\n");
			return 2;
		}
		dlopen("/System/Library/Frameworks/MobileCoreServices.framework/MobileCoreServices", RTLD_NOW);
		LSApplicationWorkspace *w = [NSClassFromString(@"LSApplicationWorkspace") defaultWorkspace];
		NSString *what = @(argv[2]);
		BOOL ok = NO;

		if (w == nil) {
			printf("spesapp: no LSApplicationWorkspace\n");
			return 1;
		}
		if (strcmp(argv[1], "register") == 0) {
			NSDictionary *info = [NSDictionary dictionaryWithContentsOfFile:
			    [what stringByAppendingPathComponent:@"Info.plist"]];
			NSString *bundle = info[@"CFBundleIdentifier"];
			if (bundle == nil) {
				printf("spesapp: %s has no bundle identifier\n", argv[2]);
				return 1;
			}
			ok = [w registerApplicationDictionary:@{
				@"ApplicationType": @"System",
				@"CFBundleIdentifier": bundle,
				@"CodeInfoIdentifier": bundle,
				@"CompatibilityState": @0,
				@"IsDeletable": @NO,
				@"Path": what,
				@"SignerOrganization": @"Apple Inc.",
				@"SignerIdentity": @"Apple iPhone OS Application Signing",
			}];
		} else if (strcmp(argv[1], "unregister") == 0) {
			ok = [w unregisterApplication:[NSURL fileURLWithPath:what]];
		} else if (strcmp(argv[1], "open") == 0) {
			ok = [w openApplicationWithBundleID:what];
		} else if (strcmp(argv[1], "url") == 0) {
			ok = [w openSensitiveURL:[NSURL URLWithString:what] withOptions:@{}];
		}
		printf("spesapp: %s %s -> %s\n", argv[1], argv[2], ok ? "ok" : "FAILED");
		return ok ? 0 : 1;
	}
}
