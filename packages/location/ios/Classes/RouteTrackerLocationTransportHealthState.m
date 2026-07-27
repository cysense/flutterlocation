#import "RouteTrackerLocationTransportHealthState.h"

@interface RouteTrackerLocationTransportHealthState ()
@property(nonatomic, readwrite, nullable) NSString *sessionToken;
@property(nonatomic, readwrite) NSUInteger managerGeneration;
@property(nonatomic, readwrite) NSUInteger nativeDeliverySequence;
@property(nonatomic, readwrite) NSUInteger eventSequence;
@property(nonatomic, readwrite) NSTimeInterval lastNativeDeliveryMonotonicMs;
@property(nonatomic, readwrite) NSUInteger maximumNativeDeliveryIntervalMs;
@property(nonatomic, readwrite)
    NSMutableDictionary<NSString *, NSNumber *>
        *mutableNativeDeliveryCadenceBucketCounts;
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
  self.maximumNativeDeliveryIntervalMs = 0;
  self.mutableNativeDeliveryCadenceBucketCounts =
      [[NSMutableDictionary alloc] init];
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
  if (self.lastNativeDeliveryMonotonicMs > 0 &&
      monotonicMs >= self.lastNativeDeliveryMonotonicMs) {
    NSTimeInterval interval = monotonicMs - self.lastNativeDeliveryMonotonicMs;
    NSUInteger intervalMs = (NSUInteger)(interval + 0.5);
    self.maximumNativeDeliveryIntervalMs =
        MAX(self.maximumNativeDeliveryIntervalMs, intervalMs);
    NSString *bucket = [self cadenceBucketForIntervalMs:intervalMs];
    NSUInteger count =
        [self.mutableNativeDeliveryCadenceBucketCounts[bucket]
            unsignedIntegerValue];
    self.mutableNativeDeliveryCadenceBucketCounts[bucket] = @(count + 1);
  }
  self.nativeDeliverySequence += 1;
  self.lastNativeDeliveryMonotonicMs = monotonicMs;
}

- (NSDictionary<NSString *, NSNumber *> *)nativeDeliveryCadenceBucketCounts {
  return [self.mutableNativeDeliveryCadenceBucketCounts copy] ?: @{};
}

- (NSString *)cadenceBucketForIntervalMs:(NSUInteger)intervalMs {
  if (intervalMs <= 1000) {
    return @"le1000ms";
  }
  if (intervalMs <= 2000) {
    return @"le2000ms";
  }
  if (intervalMs <= 5000) {
    return @"le5000ms";
  }
  if (intervalMs <= 10000) {
    return @"le10000ms";
  }
  if (intervalMs <= 30000) {
    return @"le30000ms";
  }
  return @"gt30000ms";
}

- (NSUInteger)advanceEventSequence {
  self.eventSequence += 1;
  return self.eventSequence;
}

@end
