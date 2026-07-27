#import <Foundation/Foundation.h>

#import "../Classes/RouteTrackerLocationTransportHealthState.h"

static void Assert(BOOL condition, NSString *message) {
  if (!condition) {
    NSLog(@"Assertion failed: %@", message);
    exit(1);
  }
}

int main(void) {
  @autoreleasepool {
    RouteTrackerLocationTransportHealthState *state =
        [[RouteTrackerLocationTransportHealthState alloc] init];

    Assert(!state.isSessionActive, @"new state must be inactive");
    Assert([state beginSessionWithToken:@"session-a"],
           @"first session must start");
    Assert(state.managerGeneration == 1, @"first generation must be one");
    Assert(![state beginSessionWithToken:@"session-b"],
           @"active session must not be replaced");

    [state recordNativeDeliveryAtMonotonicMs:1250.5];
    [state recordNativeDeliveryAtMonotonicMs:2250.5];
    [state recordNativeDeliveryAtMonotonicMs:5450.5];
    [state recordNativeDeliveryAtMonotonicMs:37450.5];
    Assert(state.nativeDeliverySequence == 4,
           @"native deliveries must be counted within the session");
    Assert(state.lastNativeDeliveryMonotonicMs == 37450.5,
           @"latest native delivery time must be retained");
    Assert(state.maximumNativeDeliveryIntervalMs == 32000,
           @"maximum native interval must be retained");
    Assert([state.nativeDeliveryCadenceBucketCounts[@"le1000ms"]
               unsignedIntegerValue] == 1,
           @"one-second interval must use the first bucket");
    Assert([state.nativeDeliveryCadenceBucketCounts[@"le5000ms"]
               unsignedIntegerValue] == 1,
           @"multi-second interval must use its bounded bucket");
    Assert([state.nativeDeliveryCadenceBucketCounts[@"gt30000ms"]
               unsignedIntegerValue] == 1,
           @"long interval must use the overflow bucket");
    Assert([state advanceEventSequence] == 1,
           @"event sequence must start at one");

    Assert(![state endSessionWithToken:@"wrong"
                     managerGeneration:1],
           @"wrong token must be stale");
    Assert(![state endSessionWithToken:@"session-a"
                     managerGeneration:2],
           @"wrong generation must be stale");
    Assert([state endSessionWithToken:@"session-a"
                    managerGeneration:1],
           @"exact session must end");
    Assert(!state.isSessionActive,
           @"exact end must invalidate before later commands");
    Assert(![state matchesSessionToken:@"session-a"
                       managerGeneration:1],
           @"ended session must reject a late command");

    [state recordNativeDeliveryAtMonotonicMs:1400.5];
    Assert(state.nativeDeliverySequence == 4,
           @"inactive deliveries must not mutate session evidence");

    Assert([state beginSessionWithToken:@"session-b"],
           @"next session must start");
    Assert(state.managerGeneration == 2,
           @"next session must use a new generation");
    Assert(state.nativeDeliverySequence == 0,
           @"next session must not inherit delivery counters");
    Assert(state.eventSequence == 0,
           @"next session must not inherit event counters");
    Assert(state.maximumNativeDeliveryIntervalMs == 0,
           @"next session must not inherit maximum cadence");
    Assert(state.nativeDeliveryCadenceBucketCounts.count == 0,
           @"next session must not inherit cadence buckets");
  }
  return 0;
}
