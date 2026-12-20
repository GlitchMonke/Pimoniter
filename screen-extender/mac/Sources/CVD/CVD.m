#import "CVD.h"

// Private CoreGraphics classes. Declared here only so the compiler knows the
// selectors; the classes are looked up at runtime with NSClassFromString.
@interface CGVirtualDisplayMode : NSObject
- (instancetype)initWithWidth:(NSUInteger)width height:(NSUInteger)height refreshRate:(double)refreshRate;
@end

@interface CGVirtualDisplaySettings : NSObject
@property (nonatomic) unsigned int hiDPI;
@property (nonatomic, strong) NSArray *modes;
@end

@interface CGVirtualDisplayDescriptor : NSObject
@property (nonatomic, strong) dispatch_queue_t queue;
@property (nonatomic, strong) NSString *name;
@property (nonatomic) unsigned int maxPixelsWide;
@property (nonatomic) unsigned int maxPixelsHigh;
@property (nonatomic) CGSize sizeInMillimeters;
@property (nonatomic) unsigned int productID;
@property (nonatomic) unsigned int vendorID;
@property (nonatomic) unsigned int serialNum;
@end

@interface CGVirtualDisplay : NSObject
@property (nonatomic, readonly) unsigned int displayID;
- (instancetype)initWithDescriptor:(CGVirtualDisplayDescriptor *)descriptor;
- (BOOL)applySettings:(CGVirtualDisplaySettings *)settings;
@end

@implementation CVDVirtualDisplay {
    CGVirtualDisplay *_display;
}

+ (nullable instancetype)createWithName:(NSString *)name
                                  width:(NSUInteger)width
                                 height:(NSUInteger)height
                            refreshRate:(double)refreshRate {
    Class descClass = NSClassFromString(@"CGVirtualDisplayDescriptor");
    Class dispClass = NSClassFromString(@"CGVirtualDisplay");
    Class setClass  = NSClassFromString(@"CGVirtualDisplaySettings");
    Class modeClass = NSClassFromString(@"CGVirtualDisplayMode");
    if (!descClass || !dispClass || !setClass || !modeClass) return nil;

    CGVirtualDisplayDescriptor *desc = [[descClass alloc] init];
    desc.queue = dispatch_get_main_queue();
    desc.name = name;
    desc.maxPixelsWide = (unsigned int)width;
    desc.maxPixelsHigh = (unsigned int)height;
    desc.sizeInMillimeters = CGSizeMake(width * 25.4 / 110.0, height * 25.4 / 110.0);
    desc.vendorID = 0x3456;
    desc.productID = 0x1234;
    desc.serialNum = 0x0001;

    CGVirtualDisplay *display = [[dispClass alloc] initWithDescriptor:desc];
    if (!display) return nil;

    CGVirtualDisplaySettings *settings = [[setClass alloc] init];
    settings.hiDPI = 0;
    settings.modes = @[ [[modeClass alloc] initWithWidth:width height:height refreshRate:refreshRate] ];
    if (![display applySettings:settings]) return nil;

    CVDVirtualDisplay *wrapper = [[CVDVirtualDisplay alloc] init];
    wrapper->_display = display;
    return wrapper;
}

- (CGDirectDisplayID)displayID {
    return _display.displayID;
}

@end
