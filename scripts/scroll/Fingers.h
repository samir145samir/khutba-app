#import <XCTest/XCTest.h>

/// Several quick swipes in a row, `every` seconds apart. XCTest's own swipes wait until the page stands still.
/// Each entry: [x, y at the start, y at the end] in points. NO when this Xcode cannot do it.
BOOL flick(NSArray<NSArray<NSNumber *> *> *swipes, double every);
