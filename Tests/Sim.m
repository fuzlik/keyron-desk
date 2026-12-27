#import "Sim.h"
static NSMutableDictionary *devices;
static NSString *reject;
void KDTestSetDevice(NSString *name,NSDictionary *fields){
    if (!devices) devices=[NSMutableDictionary dictionary];
    devices[name]=[fields mutableCopy];
}
void KDTestFail(NSString *field) {reject=field;}
NSDictionary *KDRead(void) {return [[NSDictionary alloc] initWithDictionary:devices copyItems:YES];}
BOOL KDSet(NSString *kind,NSNumber *ident,NSString *field,id value){
    if ([field isEqual:reject]){reject=nil;return NO;}
    if (![devices[kind][@"id"] isEqual:ident])return NO;
    devices[kind][field]=value;
    return YES;
}
void KDOnConnect(int (^apply)(int mask)) {}
BOOL KDSoleMouse(void){return YES;}
BOOL KDSoleScout(void){return YES;}
