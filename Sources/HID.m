#import "HID.h"
#import <IOKit/hidsystem/IOHIDEventSystemClient.h>
#import <IOKit/hidsystem/IOHIDServiceClient.h>
#import <xpc/xpc.h>

// Only service properties. Never open devices for input or register for key events.
static id prop(IOHIDServiceClientRef s,NSString *name) {
    return CFBridgingRelease(IOHIDServiceClientCopyProperty(s,(__bridge CFStringRef)name));
}
static NSString *kindOf(IOHIDServiceClientRef s) {
    if (![prop(s,@"Transport") isEqual:@"Bluetooth Low Energy"]) return nil;
    if (IOHIDServiceClientConformsTo(s,1,6) && [prop(s,@"VendorID") isEqual:@14] &&
        [prop(s,@"ProductID") isEqual:@13330] && [prop(s,@"Product") isEqual:@"KEYRON Scout 5.0 "]) return @"keyboard";
    if (IOHIDServiceClientConformsTo(s,1,2) && [prop(s,@"VendorID") isEqual:@12994] &&
        [prop(s,@"ProductID") isEqual:@18] && [prop(s,@"Product") isEqual:@"KRN WM-T08-1"]) return @"mouse";
    return nil;
}
static NSDictionary *fields(NSString *kind) {
    if ([kind isEqual:@"mouse"]) return @{@"pointer":@"HIDMouseAcceleration",@"wheel":@"HIDMouseScrollAcceleration",@"buttons":@"HIDPointerButtonMode"};
    return @{@"interval":@"HIDKeyRepeat",@"delay":@"HIDInitialKeyRepeat",@"mapping":@"UserKeyMapping"};
}
static NSString *const src=@"HIDKeyboardModifierMappingSrc", *const dst=@"HIDKeyboardModifierMappingDst";
static const long long page=0x700000000LL;
static NSDictionary *readMap(IOHIDServiceClientRef s) {
    NSMutableDictionary *map=[NSMutableDictionary dictionary];
    for (NSDictionary *entry in prop(s,@"UserKeyMapping")) {
        if (![entry isKindOfClass:NSDictionary.class] || !entry[src] || !entry[dst]) return nil;
        long long a=[entry[src] longLongValue]-page,b=[entry[dst] longLongValue]-page;
        if (a<0 || a>255 || map[@(a).stringValue]) return nil;
        if (b<0 || b>255) {
            b=[entry[dst] longLongValue];
            if ((b >> 32) != 0xC) return nil;
        }
        map[@(a).stringValue]=@(b);
    }
    return map;
}
static NSArray *buildMap(NSDictionary *mapping) {
    NSMutableArray *array=[NSMutableArray array];
    for (NSString *code in [mapping.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
        long long b=[mapping[code] longLongValue];
        [array addObject:@{src:@(page+code.intValue),dst:@(b>255 ? b : page+b)}];
    }
    return array;
}
static void visit(void (^body)(NSString *,IOHIDServiceClientRef,NSNumber *)) {
    IOHIDEventSystemClientRef client=IOHIDEventSystemClientCreateSimpleClient(NULL);
    if (!client) return;
    NSArray *services=CFBridgingRelease(IOHIDEventSystemClientCopyServices(client));
    for(id item in services) {
        IOHIDServiceClientRef s=(__bridge IOHIDServiceClientRef)item;
        NSString *kind=kindOf(s);
        if (!kind) continue;
        NSNumber *rid=(__bridge NSNumber*)IOHIDServiceClientGetRegistryID(s);
        if (rid) body(kind,s,rid);
    }
    CFRelease(client);
}
NSDictionary *KDRead(void) {
    NSMutableDictionary *out=[NSMutableDictionary dictionary];
    visit(^(NSString *kind,IOHIDServiceClientRef s,NSNumber *rid){
        if (out[kind]) {out[kind]=@{@"duplicate":@YES};return;}
        NSMutableDictionary *record=[@{@"id":rid} mutableCopy];
        NSDictionary *items=fields(kind);
        for(NSString *field in items) {
            if ([field isEqual:@"mapping"]) {
                record[field]=readMap(s);
                if([prop(s,@"HIDKeyboardModifierMappingPairs") count]) record[@"custom"]=@YES;
            } else record[field]=prop(s,items[field]);
        }
        out[kind]=record;
    });
    return out;
}
BOOL KDSet(NSString *kind,NSNumber *rid,NSString *field,id value) {
    __block BOOL ok=NO;
    NSString *name=fields(kind)[field];
    if (!name) return NO;
    visit(^(NSString *found,IOHIDServiceClientRef s,NSNumber *ident){
        if (![found isEqual:kind] || ![ident isEqual:rid]) return;
        BOOL map=[field isEqual:@"mapping"];
        if (map && [prop(s,@"HIDKeyboardModifierMappingPairs") count]) return;
        id raw=map ? buildMap(value) : value;
        IOHIDServiceClientSetProperty(s,(__bridge CFStringRef)name,(__bridge CFTypeRef)raw);
        id read=map ? readMap(s) : prop(s,name);
        ok=[read isEqual:value];
    });
    return ok;
}

// A login or a matching IOKit service wakes this process. No polling daemon.
static unsigned generation;
static int pending;
static void schedule(int (^action)(int),int mask) {
    pending |= mask;
    unsigned stamp=++generation;
    dispatch_queue_t q=dispatch_get_main_queue();
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,220*NSEC_PER_MSEC),q,^{
        if(stamp==generation) action(pending);
    });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,1450*NSEC_PER_MSEC),q,^{
        if(stamp==generation) exit(action(pending));
    });
}
void KDOnConnect(int (^action)(int)) {
    xpc_set_event_stream_handler("com.apple.iokit.matching",dispatch_get_main_queue(),^(xpc_object_t e){
        const char *name=xpc_dictionary_get_string(e,XPC_EVENT_KEY_NAME);
        if(name) schedule(action,!strcmp(name,"MouseConnected")?1:2);
    });
    // RunAtLoad also needs to cover services that were present before login.
    schedule(action,0);
    dispatch_main();
}

// Do not transform mouse events when there is a second external pointing device.
static BOOL soleDevice(int usage, NSString *kind) {
    IOHIDEventSystemClientRef client=IOHIDEventSystemClientCreateSimpleClient(NULL);
    if (!client) return NO;
    NSArray *services=CFBridgingRelease(IOHIDEventSystemClientCopyServices(client));
    NSUInteger n=0, matched=0;
    for(id item in services) {
        IOHIDServiceClientRef s=(__bridge IOHIDServiceClientRef)item;
        if(!IOHIDServiceClientConformsTo(s,1,usage) || [prop(s,@"Built-In") boolValue]) continue;
        // The paired KRN mouse also declares a secondary keyboard collection.
        if(usage==6 && [kindOf(s) isEqual:@"mouse"] && [prop(s,@"PrimaryUsage") isEqual:@2]) continue;
        n++;
        if ([kindOf(s) isEqual:kind]) matched++;
    }
    CFRelease(client);
    return n==1 && matched==1;
}

BOOL KDSoleMouse(void) {return soleDevice(2,@"mouse");}
BOOL KDSoleScout(void) {return soleDevice(6,@"keyboard");}
