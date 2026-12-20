#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>

NS_ASSUME_NONNULL_BEGIN

/// Thin wrapper around macOS's private CGVirtualDisplay API.
/// While this object is alive, macOS shows an extra monitor.
@interface CVDVirtualDisplay : NSObject
@property (nonatomic, readonly) CGDirectDisplayID displayID;
+ (nullable instancetype)createWithName:(NSString *)name
                                  width:(NSUInteger)width
                                 height:(NSUInteger)height
                            refreshRate:(double)refreshRate
    NS_SWIFT_NAME(make(name:width:height:refreshRate:));
@end

NS_ASSUME_NONNULL_END
