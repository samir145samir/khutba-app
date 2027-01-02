#import "Fingers.h"

// Not public in XCTest, but there for years (WebDriverAgent uses it too). Only for this test.
@protocol FingerPath
- (id)initForTouchAtPoint:(CGPoint)point offset:(double)offset;
- (void)moveToPoint:(CGPoint)point atOffset:(double)offset;
- (void)liftUpAtOffset:(double)offset;
@end
@protocol FingerEvent
- (id)initWithName:(NSString *)name interfaceOrientation:(NSInteger)orientation;
- (void)addPointerEventPath:(id)path;
- (BOOL)synthesizeWithError:(NSError **)error;
@end

BOOL flick(NSArray<NSArray<NSNumber *> *> *swipes, double every) {
  Class path = NSClassFromString(@"XCPointerEventPath"), event = NSClassFromString(@"XCSynthesizedEventRecord");
  if (!path || ![event instancesRespondToSelector:@selector(synthesizeWithError:)]) return NO;
  id<FingerEvent> all = [(id<FingerEvent>)[event alloc] initWithName:@"flicks" interfaceOrientation:UIInterfaceOrientationPortrait];
  double start = 0;
  for (NSArray<NSNumber *> *s in swipes) {
    double x = s[0].doubleValue, from = s[1].doubleValue, to = s[2].doubleValue;
    id<FingerPath> finger = [(id<FingerPath>)[path alloc] initForTouchAtPoint:CGPointMake(x, from) offset:start];
    // 9 steps in 0.15 seconds, like a screen that reports 60 times a second.
    for (int i = 1; i <= 9; i++) [finger moveToPoint:CGPointMake(x, from + (to - from) * i / 9) atOffset:start + i / 60.0];
    [finger liftUpAtOffset:start + 9.5 / 60];
    [all addPointerEventPath:finger];
    start += every;
  }
  NSError *error = nil;
  BOOL done = [all synthesizeWithError:&error];
  if (!done) NSLog(@"flicks: %@", error);
  return done;
}
