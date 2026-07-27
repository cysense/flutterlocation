#import "RouteTrackerLocationTransportHealthState.h"

@interface RouteTrackerLocationTransportHealthState ()
@property(nonatomic, readwrite, nullable) NSString *sessionToken;
@property(nonatomic, readwrite) NSUInteger managerGeneration;
@property(nonatomic, readwrite) NSUInteger nativeDeliverySequence;
@property(nonatomic, readwrite) NSUInteger eventSequence;
@property(nonatomic, readwrite) NSTimeInterval lastNativeDeliveryMonotonicMs;
@end

@implementation RouteTrackerLocationTransportHealthState

- (BOOL)isSessionActive {
  return self.sessionToken != nil;
}

- (BOOL)beginSessionWithToken:(NSString *)sessionToken {
  if (self.isSessionActive || sessionToken.length == 0) {
    return NO;
  }
  self.managerGeneration += 1;
  self.sessionToken = [sessionToken copy];
  self.nativeDeliverySequence = 0;
  self.eventSequence = 0;
  self.lastNativeDeliveryMonotonicMs = 0;
  return YES;
}

- (BOOL)matchesSessionToken:(NSString *)sessionToken
          managerGeneration:(NSUInteger)managerGeneration {
  return self.isSessionActive &&
         self.managerGeneration == managerGeneration &&
         [self.sessionToken isEqualToString:sessionToken];
}

- (BOOL)endSessionWithToken:(NSString *)sessionToken
          managerGeneration:(NSUInteger)managerGeneration {
  if (![self matchesSessionToken:sessionToken
               managerGeneration:managerGeneration]) {
    return NO;
  }
  self.sessionToken = nil;
  return YES;
}

- (void)recordNativeDeliveryAtMonotonicMs:(NSTimeInterval)monotonicMs {
  if (!self.isSessionActive) {
    return;
  }
  self.nativeDeliverySequence += 1;
  self.lastNativeDeliveryMonotonicMs = monotonicMs;
}

- (NSUInteger)advanceEventSequence {
  self.eventSequence += 1;
  return self.eventSequence;
}

@end
