#import <Foundation/Foundation.h>
NS_ASSUME_NONNULL_BEGIN
NSDictionary<NSString *,NSDictionary *> *KDRead(void);
BOOL KDSet(NSString *kind, NSNumber *rid, NSString *field, id value);
void KDOnConnect(int (^apply)(int mask));
NS_ASSUME_NONNULL_END
BOOL KDSoleMouse(void);
BOOL KDSoleScout(void);
