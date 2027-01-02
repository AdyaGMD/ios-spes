/*
 * speswifi: keep iOS Wi-Fi automatically associated on boot and wake to a known WPA network
 * already saved in iOS (using CFEqual on SSID inside the process; never prints SSIDs, BSSIDs,
 * MACs, or keys). Respects the user's Wi-Fi toggle (AllowEnable).
 *
 *   speswifi status        print manager/device/known-network metadata
 *   speswifi join          if not associated, retry scan (EBUSY=16) or associate known WPA net
 *   speswifi watch         background daemon: sleep 45s at boot, then reconnect whenever detached
 */
#import <CoreFoundation/CoreFoundation.h>
#import <Foundation/Foundation.h>
#include <dlfcn.h>
#include <stdarg.h>
#include <stdio.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

typedef CFTypeRef WiFiManagerClientRef;
typedef CFTypeRef WiFiDeviceClientRef;
typedef CFTypeRef WiFiNetworkRef;
typedef void (*ScanCallback)(WiFiDeviceClientRef dev, CFArrayRef results, int error, void *token);
typedef void (*AssocCallback)(WiFiDeviceClientRef dev, WiFiNetworkRef net, CFDictionaryRef info, int error, void *token);

static WiFiManagerClientRef (*pCreate)(CFAllocatorRef, int);
static void (*pSchedule)(WiFiManagerClientRef, CFRunLoopRef, CFStringRef);
static CFArrayRef (*pCopyDevices)(WiFiManagerClientRef);
static CFArrayRef (*pCopyNetworks)(WiFiManagerClientRef);
static CFTypeRef (*pManagerCopyProp)(WiFiManagerClientRef, CFStringRef);
static WiFiNetworkRef (*pDevCopyCurrent)(WiFiDeviceClientRef);
static CFStringRef (*pDevGetName)(WiFiDeviceClientRef);
static int (*pDevScanAsync)(WiFiDeviceClientRef, CFDictionaryRef, ScanCallback, void *);
static int (*pDevAssocAsync)(WiFiDeviceClientRef, WiFiNetworkRef, AssocCallback, void *);
static CFStringRef (*pNetGetSSID)(WiFiNetworkRef);
static CFTypeRef (*pNetGetProp)(WiFiNetworkRef, CFStringRef);
static Boolean (*pNetIsHidden)(WiFiNetworkRef);
static Boolean (*pNetIsWPA)(WiFiNetworkRef);
static Boolean (*pNetIsWEP)(WiFiNetworkRef);
static Boolean (*pNetIsCaptive)(WiFiNetworkRef);
static int (*pNetGetRSSI)(WiFiNetworkRef);

static const char *LOG_PATH = "/private/var/tmp/speswifi.log";
static FILE *g_log;

static void wlog(const char *fmt, ...) {
    va_list ap;
    va_start(ap, fmt);
    char buf[512];
    vsnprintf(buf, sizeof(buf), fmt, ap);
    va_end(ap);
    printf("%s\n", buf);
    fflush(stdout);
    if (g_log) {
        struct stat st;
        if (stat(LOG_PATH, &st) == 0 && st.st_size > 32768) {
            freopen(LOG_PATH, "w", g_log);
        }
        fprintf(g_log, "%s\n", buf);
        fflush(g_log);
    }
}

struct JoinCtx {
    CFArrayRef known;
    int done;
    int assoc_err;
};

static int wifi_allowed(WiFiManagerClientRef mgr) {
    if (!pManagerCopyProp) return 1;
    CFTypeRef pwr = pManagerCopyProp(mgr, CFSTR("AllowEnable"));
    int allow = 1;
    if (pwr) {
        if (CFGetTypeID(pwr) == CFNumberGetTypeID()) {
            CFNumberGetValue(pwr, kCFNumberIntType, &allow);
        } else if (CFGetTypeID(pwr) == CFBooleanGetTypeID()) {
            allow = CFBooleanGetValue(pwr) ? 1 : 0;
        }
        CFRelease(pwr);
    }
    return allow;
}

static int match_known_index(CFArrayRef known, WiFiNetworkRef cand) {
    if (!known || !cand) return -1;
    CFStringRef s = pNetGetSSID ? pNetGetSSID(cand) : NULL;
    if (!s) return -1;
    CFIndex n = CFArrayGetCount(known);
    for (CFIndex i = 0; i < n; i++) {
        WiFiNetworkRef kn = CFArrayGetValueAtIndex(known, i);
        CFStringRef ks = pNetGetSSID ? pNetGetSSID(kn) : NULL;
        if (ks && CFEqual(ks, s)) return (int)i;
    }
    return -1;
}

static void on_assoc(WiFiDeviceClientRef dev, WiFiNetworkRef net, CFDictionaryRef info, int error, void *tok) {
    (void)dev; (void)net; (void)info;
    struct JoinCtx *ctx = tok;
    ctx->assoc_err = error;
    wlog("speswifi: associate callback error=%d", error);
    ctx->done = 1;
    CFRunLoopStop(CFRunLoopGetCurrent());
}

static void on_scan(WiFiDeviceClientRef dev, CFArrayRef results, int error, void *tok) {
    struct JoinCtx *ctx = tok;
    wlog("speswifi: scan callback error=%d results=%ld", error, results ? (long)CFArrayGetCount(results) : -1);
    if (error != 0 || !results) {
        ctx->done = 1;
        CFRunLoopStop(CFRunLoopGetCurrent());
        return;
    }
    CFIndex n = CFArrayGetCount(results);
    WiFiNetworkRef best = NULL;
    int best_idx = -1;
    int best_rssi = -200;
    for (CFIndex i = 0; i < n; i++) {
        WiFiNetworkRef cand = CFArrayGetValueAtIndex(results, i);
        int ki = match_known_index(ctx->known, cand);
        if (ki < 0) continue;
        int rssi = -100;
        if (pNetGetProp) {
            CFTypeRef rv = pNetGetProp(cand, CFSTR("RSSI"));
            if (rv && CFGetTypeID(rv) == CFNumberGetTypeID()) CFNumberGetValue(rv, kCFNumberIntType, &rssi);
        } else if (pNetGetRSSI) {
            rssi = pNetGetRSSI(cand);
        }
        if (best == NULL || rssi > best_rssi) {
            best = cand;
            best_idx = ki;
            best_rssi = rssi;
        }
    }
    if (!best || !pDevAssocAsync) {
        ctx->done = 1;
        CFRunLoopStop(CFRunLoopGetCurrent());
        return;
    }
    wlog("speswifi: associating to scanned known[%d] (rssi=%d)", best_idx, best_rssi);
    int rc = pDevAssocAsync(dev, best, on_assoc, ctx);
    if (rc != 0) {
        wlog("speswifi: scan associate rc=%d", rc);
        ctx->done = 1;
        CFRunLoopStop(CFRunLoopGetCurrent());
    }
}

static int try_join_once(WiFiManagerClientRef mgr, WiFiDeviceClientRef dev, int quiet_if_up) {
    if (!wifi_allowed(mgr)) {
        if (!quiet_if_up) wlog("speswifi: Wi-Fi disabled by user (AllowEnable=0)");
        return 1;
    }
    WiFiNetworkRef cur = pDevCopyCurrent ? pDevCopyCurrent(dev) : NULL;
    if (cur) {
        if (!quiet_if_up) wlog("speswifi: current=ASSOCIATED");
        CFRelease(cur);
        return 0;
    }
    CFArrayRef known = pCopyNetworks(mgr);
    CFIndex nk = known ? CFArrayGetCount(known) : 0;
    if (nk == 0) {
        if (known) CFRelease(known);
        return -1;
    }
    int wpa_idx = -1;
    for (CFIndex i = 0; i < nk; i++) {
        WiFiNetworkRef kn = CFArrayGetValueAtIndex(known, i);
        CFTypeRef ajd = pNetGetProp ? pNetGetProp(kn, CFSTR("AutoJoinDisabled")) : NULL;
        int disabled = 0;
        if (ajd && CFGetTypeID(ajd) == CFBooleanGetTypeID()) disabled = CFBooleanGetValue(ajd);
        if (ajd && CFGetTypeID(ajd) == CFNumberGetTypeID()) CFNumberGetValue(ajd, kCFNumberIntType, &disabled);
        if (disabled) continue;
        if (wpa_idx < 0 && pNetIsWPA && pNetIsWPA(kn)) wpa_idx = (int)i;
    }
    struct JoinCtx ctx = { .known = known, .done = 0, .assoc_err = -999 };
    if (wpa_idx >= 0 && pDevAssocAsync) {
        WiFiNetworkRef target = CFArrayGetValueAtIndex(known, wpa_idx);
        wlog("speswifi: direct associate known[%d]", wpa_idx);
        int rc = pDevAssocAsync(dev, target, on_assoc, &ctx);
        if (rc == 0) {
            CFRunLoopRunInMode(kCFRunLoopDefaultMode, 15.0, false);
            if (ctx.assoc_err == 0) {
                CFRelease(known);
                return 0;
            }
        } else {
            wlog("speswifi: direct associate rc=%d", rc);
        }
    }
    if (pDevScanAsync) {
        int rc = -1;
        for (int attempt = 0; attempt < 15; attempt++) {
            ctx.done = 0;
            ctx.assoc_err = -999;
            rc = pDevScanAsync(dev, (__bridge CFDictionaryRef)@{}, on_scan, &ctx);
            if (rc != 16) break;
            usleep(500000);
        }
        if (rc == 0) {
            CFRunLoopRunInMode(kCFRunLoopDefaultMode, 20.0, false);
        } else {
            wlog("speswifi: scan rc=%d", rc);
        }
    }
    CFRelease(known);
    return ctx.assoc_err;
}

int main(int argc, char **argv) {
    @autoreleasepool {
        g_log = fopen(LOG_PATH, "a");
        const char *mode = (argc >= 2) ? argv[1] : "status";
        wlog("speswifi: start mode=%s", mode);
        if (strcmp(mode, "watch") == 0) {
            sleep(45); /* let wifid, Keychain, and radio come up after boot */
        }
        void *h = dlopen("/System/Library/PrivateFrameworks/MobileWiFi.framework/MobileWiFi", RTLD_NOW);
        if (!h) {
            wlog("speswifi: dlopen MobileWiFi failed");
            return 1;
        }
        pCreate = dlsym(h, "WiFiManagerClientCreate");
        pSchedule = dlsym(h, "WiFiManagerClientScheduleWithRunLoop");
        pCopyDevices = dlsym(h, "WiFiManagerClientCopyDevices");
        pCopyNetworks = dlsym(h, "WiFiManagerClientCopyNetworks");
        pManagerCopyProp = dlsym(h, "WiFiManagerClientCopyProperty");
        pDevCopyCurrent = dlsym(h, "WiFiDeviceClientCopyCurrentNetwork");
        pDevGetName = dlsym(h, "WiFiDeviceClientGetInterfaceName");
        pDevScanAsync = dlsym(h, "WiFiDeviceClientScanAsync");
        pDevAssocAsync = dlsym(h, "WiFiDeviceClientAssociateAsync");
        pNetGetSSID = dlsym(h, "WiFiNetworkGetSSID");
        pNetGetProp = dlsym(h, "WiFiNetworkGetProperty");
        pNetIsHidden = dlsym(h, "WiFiNetworkIsHidden");
        pNetIsWPA = dlsym(h, "WiFiNetworkIsWPA");
        pNetIsWEP = dlsym(h, "WiFiNetworkIsWEP");
        pNetIsCaptive = dlsym(h, "WiFiNetworkIsCaptive");
        pNetGetRSSI = dlsym(h, "WiFiNetworkGetRSSI");
        if (!pCreate || !pCopyDevices || !pCopyNetworks) {
            wlog("speswifi: missing core symbols");
            return 1;
        }
        WiFiManagerClientRef mgr = pCreate(kCFAllocatorDefault, 0);
        if (!mgr) {
            wlog("speswifi: WiFiManagerClientCreate returned NULL");
            return 1;
        }
        if (pSchedule) pSchedule(mgr, CFRunLoopGetCurrent(), kCFRunLoopDefaultMode);
        CFArrayRef devs = NULL;
        for (int i = 0; i < 30; i++) {
            devs = pCopyDevices(mgr);
            if (devs && CFArrayGetCount(devs) > 0) break;
            if (devs) { CFRelease(devs); devs = NULL; }
            sleep(2);
        }
        if (!devs || CFArrayGetCount(devs) == 0) {
            wlog("speswifi: no wifi device");
            CFRelease(mgr);
            return 1;
        }
        WiFiDeviceClientRef dev = CFArrayGetValueAtIndex(devs, 0);
        if (strcmp(mode, "watch") == 0) {
            int was_up = 0;
            for (;;) {
                int rc = try_join_once(mgr, dev, 1);
                if (rc == 0 && !was_up) {
                    wlog("speswifi: connected");
                    was_up = 1;
                } else if (rc != 0) {
                    was_up = 0;
                }
                sleep(rc == 0 ? 15 : 8);
            }
        } else if (strcmp(mode, "join") == 0) {
            try_join_once(mgr, dev, 0);
        } else {
            WiFiNetworkRef cur = pDevCopyCurrent ? pDevCopyCurrent(dev) : NULL;
            wlog("speswifi: current=%s allow=%d", cur ? "ASSOCIATED" : "none", wifi_allowed(mgr));
            if (cur) CFRelease(cur);
        }
        CFRelease(devs);
        CFRelease(mgr);
        return 0;
    }
}
