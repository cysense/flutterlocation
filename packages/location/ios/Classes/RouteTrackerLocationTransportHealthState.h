#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface RouteTrackerLocationTransportHealthState : NSObject

@property(nonatomic, readonly, nullable) NSString *sessionToken;
@property(nonatomic, readonly) NSUInteger managerGeneration;
@property(nonatomic, readonly) NSUInteger nativeDeliverySequence;
@property(nonatomic, readonly) NSUInteger eventSequence;
@property(nonatomic, readonly) NSTimeInterval lastNativeDeliveryMonotonicMs;
@property(nonatomic, readonly) NSUInteger maximumNativeDeliveryIntervalMs;
@property(nonatomic, readonly)
    NSDictionary<NSString *, NSNumber *> *nativeDeliveryCadenceBucketCounts;
@property(nonatomic, readonly, getter=isSessionActive) BOOL sessionActive;

- (BOOL)beginSessionWithToken:(NSString *)sessionToken;
- (BOOL)matchesSessionToken:(NSString *)sessionToken
          managerGeneration:(NSUInteger)managerGeneration;
- (BOOL)endSessionWithToken:(NSString *)sessionToken
          managerGeneration:(NSUInteger)managerGeneration;
- (void)recordNativeDeliveryAtMonotonicMs:(NSTimeInterval)monotonicMs;
- (NSUInteger)advanceEventSequence;

@end

NS_ASSUME_NONNULL_END
