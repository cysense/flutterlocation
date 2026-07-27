#import "LocationPlugin.h"

#ifdef COCOAPODS
@import CoreLocation;
#else
#import <CoreLocation/CoreLocation.h>
#endif

#import "RouteTrackerLocationTransportHealthState.h"

@class LocationPlugin;

@interface RouteTrackerLocationTransportHealthStreamHandler
    : NSObject <FlutterStreamHandler>
- (instancetype)initWithPlugin:(LocationPlugin *)plugin;
@end

@interface LocationPlugin () <FlutterStreamHandler, CLLocationManagerDelegate>
@property(strong, nonatomic) CLLocationManager *clLocationManager;
@property(copy, nonatomic) FlutterResult flutterResult;
@property(assign, nonatomic) BOOL locationWanted;
@property(assign, nonatomic) BOOL permissionWanted;
// Needed to prevent instant firing of the previous known location
@property(assign, nonatomic) int waitNextLocation;

@property(copy, nonatomic) FlutterEventSink flutterEventSink;
@property(assign, nonatomic) BOOL flutterListening;
@property(assign, nonatomic) BOOL hasInit;
@property(assign, nonatomic) BOOL applicationHasLocationBackgroundMode;
@property(strong, nonatomic)
    RouteTrackerLocationTransportHealthState *transportHealthState;
@property(strong, nonatomic)
    RouteTrackerLocationTransportHealthStreamHandler
        *transportHealthStreamHandler;
@property(copy, nonatomic) FlutterEventSink transportHealthEventSink;
@property(assign, nonatomic) BOOL transportHealthListening;
@property(assign, nonatomic) CLAuthorizationStatus lastAuthorizationStatus;
@property(assign, nonatomic) BOOL hasLastAuthorizationStatus;
- (void)emitTransportHealthEventType:(NSString *)eventType
                              reason:(NSString *)reason
                         clErrorCode:(nullable NSNumber *)clErrorCode;
#ifdef DEBUG
@property(assign, nonatomic) NSUInteger routeTrackerDelegateUpdateCount;
@property(assign, nonatomic) NSUInteger routeTrackerEventSinkEmitCount;
@property(assign, nonatomic) NSUInteger routeTrackerEventSinkReturnCount;
@property(assign, nonatomic) NSUInteger routeTrackerStreamListenCount;
@property(assign, nonatomic) NSUInteger routeTrackerStreamCancelCount;
#endif
@end

@interface RouteTrackerLocationTransportHealthStreamHandler ()
@property(weak, nonatomic) LocationPlugin *plugin;
@end


@implementation RouteTrackerLocationTransportHealthStreamHandler

- (instancetype)initWithPlugin:(LocationPlugin *)plugin {
  self = [super init];
  if (self) {
    self.plugin = plugin;
  }
  return self;
}

- (FlutterError *)onListenWithArguments:(id)arguments
                              eventSink:(FlutterEventSink)events {
  LocationPlugin *plugin = self.plugin;
  plugin.transportHealthEventSink = events;
  plugin.transportHealthListening = YES;
  [plugin emitTransportHealthEventType:@"snapshot"
                                reason:@"listenerAttached"
                           clErrorCode:nil];
  return nil;
}

- (FlutterError *)onCancelWithArguments:(id)arguments {
  LocationPlugin *plugin = self.plugin;
  plugin.transportHealthListening = NO;
  plugin.transportHealthEventSink = nil;
  return nil;
}

@end

@implementation LocationPlugin

#ifdef DEBUG
- (BOOL)routeTrackerAllowsBackgroundLocationUpdates {
  if (@available(iOS 9.0, *)) {
    return self.clLocationManager.allowsBackgroundLocationUpdates;
  }
  return NO;
}
#endif

+ (void)registerWithRegistrar:(NSObject<FlutterPluginRegistrar> *)registrar {
  FlutterMethodChannel *channel =
      [FlutterMethodChannel methodChannelWithName:@"lyokone/location"
                                  binaryMessenger:registrar.messenger];
  FlutterEventChannel *stream =
      [FlutterEventChannel eventChannelWithName:@"lyokone/locationstream"
                                binaryMessenger:registrar.messenger];
  FlutterEventChannel *transportHealthStream = [FlutterEventChannel
      eventChannelWithName:@"lyokone/locationtransporthealth"
           binaryMessenger:registrar.messenger];

  LocationPlugin *instance = [[LocationPlugin alloc] init];
  instance.transportHealthStreamHandler =
      [[RouteTrackerLocationTransportHealthStreamHandler alloc]
          initWithPlugin:instance];
  [registrar addMethodCallDelegate:instance channel:channel];
  [stream setStreamHandler:instance];
  [transportHealthStream
      setStreamHandler:instance.transportHealthStreamHandler];
}

- (instancetype)init {
  self = [super init];

  if (self) {
    self.locationWanted = NO;
    self.permissionWanted = NO;
    self.flutterListening = NO;
    self.waitNextLocation = 2;
    self.hasInit = NO;
    self.transportHealthState =
        [[RouteTrackerLocationTransportHealthState alloc] init];
    self.transportHealthListening = NO;
    self.hasLastAuthorizationStatus = NO;
  }
  return self;
}

- (void)initLocation {
  if (!(self.hasInit)) {
    self.hasInit = YES;

    NSArray *backgroundModes =
        [NSBundle.mainBundle objectForInfoDictionaryKey:@"UIBackgroundModes"];
    self.applicationHasLocationBackgroundMode =
        [backgroundModes containsObject:@"location"];

    self.clLocationManager = [[CLLocationManager alloc] init];
    self.clLocationManager.delegate = self;
    self.clLocationManager.desiredAccuracy = kCLLocationAccuracyBest;
    self.clLocationManager.pausesLocationUpdatesAutomatically = true;
  }
}

- (NSTimeInterval)transportHealthMonotonicMs {
  return NSProcessInfo.processInfo.systemUptime * 1000.0;
}

- (NSString *)transportHealthAuthorizationReason:
    (CLAuthorizationStatus)status {
  switch (status) {
  case kCLAuthorizationStatusAuthorizedAlways:
    return @"authorizedAlways";
  case kCLAuthorizationStatusAuthorizedWhenInUse:
    return @"authorizedWhenInUse";
  case kCLAuthorizationStatusDenied:
    return @"denied";
  case kCLAuthorizationStatusRestricted:
    return @"restricted";
  case kCLAuthorizationStatusNotDetermined:
    return @"notDetermined";
  }
  return @"unknown";
}

- (BOOL)transportHealthAllowsBackgroundLocationUpdates {
  if (@available(iOS 9.0, *)) {
    return self.clLocationManager.allowsBackgroundLocationUpdates;
  }
  return NO;
}

- (NSDictionary<NSString *, id> *)transportHealthSnapshotWithStatus:
    (NSString *)status {
  CLAuthorizationStatus authorizationStatus =
      [CLLocationManager authorizationStatus];
  return @{
    @"schemaVersion" : @2,
    @"status" : status,
    @"managerGeneration" :
        @(self.transportHealthState.managerGeneration),
    @"nativeDeliverySequence" :
        @(self.transportHealthState.nativeDeliverySequence),
    @"eventSequence" : @(self.transportHealthState.eventSequence),
    @"lastNativeDeliveryMonotonicMs" :
        @(self.transportHealthState.lastNativeDeliveryMonotonicMs),
    @"maximumNativeDeliveryIntervalMs" :
        @(self.transportHealthState.maximumNativeDeliveryIntervalMs),
    @"nativeDeliveryCadenceBucketCounts" :
        self.transportHealthState.nativeDeliveryCadenceBucketCounts,
    @"observedMonotonicMs" : @([self transportHealthMonotonicMs]),
    @"sessionActive" : @(self.transportHealthState.isSessionActive),
    @"coordinateStreamListening" : @(self.flutterListening),
    @"transportHealthListening" : @(self.transportHealthListening),
    @"locationServicesEnabled" :
        @([CLLocationManager locationServicesEnabled]),
    @"authorizationStatus" : @(authorizationStatus),
    @"authorizationReason" :
        [self transportHealthAuthorizationReason:authorizationStatus],
    @"allowsBackgroundLocationUpdates" :
        @([self transportHealthAllowsBackgroundLocationUpdates]),
    @"pausesLocationUpdatesAutomatically" :
        @(self.clLocationManager.pausesLocationUpdatesAutomatically),
    @"applicationState" : @(UIApplication.sharedApplication.applicationState),
  };
}

- (void)emitTransportHealthEventType:(NSString *)eventType
                              reason:(NSString *)reason
                         clErrorCode:(NSNumber *)clErrorCode {
  if (!self.transportHealthListening || self.transportHealthEventSink == nil) {
    return;
  }
  NSMutableDictionary<NSString *, id> *event =
      [[self transportHealthSnapshotWithStatus:@"event"] mutableCopy];
  event[@"eventType"] = eventType;
  event[@"reason"] = reason;
  event[@"eventSequence"] =
      @([self.transportHealthState advanceEventSequence]);
  if (clErrorCode != nil) {
    event[@"clErrorCode"] = clErrorCode;
  }
  self.transportHealthEventSink(event);
}

- (NSDictionary<NSString *, id> *)transportHealthStaleResult {
  return @{
    @"status" : @"stale",
    @"managerGeneration" :
        @(self.transportHealthState.managerGeneration),
  };
}

- (BOOL)transportHealthArguments:(id)arguments
                    sessionToken:(NSString *_Nullable *_Nonnull)sessionToken
               managerGeneration:(NSUInteger *)managerGeneration {
  if (![arguments isKindOfClass:[NSDictionary class]]) {
    return NO;
  }
  NSDictionary *dictionary = (NSDictionary *)arguments;
  id tokenValue = dictionary[@"sessionToken"];
  id generationValue = dictionary[@"managerGeneration"];
  if (![tokenValue isKindOfClass:[NSString class]] ||
      ![generationValue isKindOfClass:[NSNumber class]]) {
    return NO;
  }
  *sessionToken = (NSString *)tokenValue;
  *managerGeneration = [(NSNumber *)generationValue unsignedIntegerValue];
  return ((NSString *)tokenValue).length > 0 && *managerGeneration > 0;
}

- (void)handleMethodCall:(FlutterMethodCall *)call
                  result:(FlutterResult)result {
  [self initLocation];
  if ([call.method isEqualToString:@"beginTransportHealthSession"]) {
    if (self.transportHealthState.isSessionActive) {
      result(@{
        @"status" : @"conflict",
        @"managerGeneration" :
            @(self.transportHealthState.managerGeneration),
      });
      return;
    }
    if (![CLLocationManager locationServicesEnabled] ||
        ![self isPermissionGranted]) {
      result(@{
        @"status" : @"actionRequired",
        @"reason" : ![CLLocationManager locationServicesEnabled]
            ? @"locationServicesDisabled"
            : @"authorizationRequired",
      });
      return;
    }
    if (!self.flutterListening) {
      result(@{ @"status" : @"notListening" });
      return;
    }
    NSString *sessionToken = NSUUID.UUID.UUIDString;
    if (![self.transportHealthState beginSessionWithToken:sessionToken]) {
      result(@{ @"status" : @"conflict" });
      return;
    }
    [self emitTransportHealthEventType:@"sessionStarted"
                                reason:@"recordingAuthorityBound"
                           clErrorCode:nil];
    result(@{
      @"status" : @"started",
      @"sessionToken" : sessionToken,
      @"managerGeneration" :
          @(self.transportHealthState.managerGeneration),
    });
  } else if ([call.method isEqualToString:@"endTransportHealthSession"]) {
    NSString *sessionToken = nil;
    NSUInteger managerGeneration = 0;
    if (![self transportHealthArguments:call.arguments
                           sessionToken:&sessionToken
                      managerGeneration:&managerGeneration] ||
        ![self.transportHealthState endSessionWithToken:sessionToken
                                      managerGeneration:managerGeneration]) {
      result([self transportHealthStaleResult]);
      return;
    }
    [self emitTransportHealthEventType:@"sessionEnded"
                                reason:@"recordingAuthorityReleased"
                           clErrorCode:nil];
    result(@{
      @"status" : @"ended",
      @"managerGeneration" : @(managerGeneration),
    });
  } else if ([call.method
                 isEqualToString:@"reassertTransportHealthSession"]) {
    NSString *sessionToken = nil;
    NSUInteger managerGeneration = 0;
    if (![self transportHealthArguments:call.arguments
                           sessionToken:&sessionToken
                      managerGeneration:&managerGeneration] ||
        ![self.transportHealthState matchesSessionToken:sessionToken
                                     managerGeneration:managerGeneration]) {
      result([self transportHealthStaleResult]);
      return;
    }
    if (![CLLocationManager locationServicesEnabled] ||
        ![self isPermissionGranted]) {
      NSString *reason = ![CLLocationManager locationServicesEnabled]
          ? @"locationServicesDisabled"
          : @"authorizationRequired";
      [self emitTransportHealthEventType:@"actionRequired"
                                  reason:reason
                             clErrorCode:nil];
      result(@{ @"status" : @"actionRequired", @"reason" : reason });
      return;
    }
    if (!self.flutterListening) {
      result(@{ @"status" : @"notListening" });
      return;
    }
    [self.clLocationManager startUpdatingLocation];
    [self emitTransportHealthEventType:@"reasserted"
                                reason:@"exactSessionReassert"
                           clErrorCode:nil];
    result(@{
      @"status" : @"reasserted",
      @"managerGeneration" : @(managerGeneration),
    });
  } else if ([call.method isEqualToString:@"getTransportHealthSnapshot"]) {
    NSString *sessionToken = nil;
    NSUInteger managerGeneration = 0;
    if (![self transportHealthArguments:call.arguments
                           sessionToken:&sessionToken
                      managerGeneration:&managerGeneration] ||
        ![self.transportHealthState matchesSessionToken:sessionToken
                                     managerGeneration:managerGeneration]) {
      result([self transportHealthSnapshotWithStatus:@"stale"]);
      return;
    }
    result([self transportHealthSnapshotWithStatus:@"active"]);
#ifdef DEBUG
  } else if ([call.method
                 isEqualToString:@"debugSimulateTransportHealthPause"]) {
    NSString *sessionToken = nil;
    NSUInteger managerGeneration = 0;
    if (![self transportHealthArguments:call.arguments
                           sessionToken:&sessionToken
                      managerGeneration:&managerGeneration] ||
        ![self.transportHealthState matchesSessionToken:sessionToken
                                     managerGeneration:managerGeneration]) {
      result([self transportHealthStaleResult]);
      return;
    }
    if (!self.flutterListening || !self.transportHealthListening) {
      result(@{
        @"status" : @"notListening",
        @"managerGeneration" : @(managerGeneration),
      });
      return;
    }
    [self locationManagerDidPauseLocationUpdates:self.clLocationManager];
    result(@{
      @"status" : @"emitted",
      @"managerGeneration" : @(managerGeneration),
    });
#endif
  } else if ([call.method isEqualToString:@"changeSettings"]) {
#ifdef DEBUG
    NSLog(@"[Location] changeSettings(%@)", call.arguments);
#endif
    if ([CLLocationManager locationServicesEnabled]) {
      CLLocationAccuracy reducedAccuracy = kCLLocationAccuracyHundredMeters;
      if (@available(iOS 14, *)) {
        reducedAccuracy = kCLLocationAccuracyReduced;
      }
      NSDictionary *dictionary = @{
        @"0" : @(kCLLocationAccuracyKilometer),
        @"1" : @(kCLLocationAccuracyHundredMeters),
        @"2" : @(kCLLocationAccuracyNearestTenMeters),
        @"3" : @(kCLLocationAccuracyBest),
        @"4" : @(kCLLocationAccuracyBestForNavigation),
        @"5" : @(reducedAccuracy)
      };

      self.clLocationManager.desiredAccuracy =
          [dictionary[call.arguments[@"accuracy"]] doubleValue];
      double distanceFilter = [call.arguments[@"distanceFilter"] doubleValue];
      if (distanceFilter == 0) {
        distanceFilter = kCLDistanceFilterNone;
      }
      self.clLocationManager.distanceFilter = distanceFilter;
      self.clLocationManager.pausesLocationUpdatesAutomatically =
          [call.arguments[@"pausesLocationUpdatesAutomatically"] boolValue];
      result(@1);
    }
  } else if ([call.method isEqualToString:@"isBackgroundModeEnabled"]) {
    if (self.applicationHasLocationBackgroundMode) {
      if (@available(iOS 9.0, *)) {
        result(self.clLocationManager.allowsBackgroundLocationUpdates ? @1
                                                                      : @0);
      }
      result(@0);
    }
  } else if ([call.method isEqualToString:@"enableBackgroundMode"]) {
    BOOL enable = [call.arguments[@"enable"] boolValue];
    if (self.applicationHasLocationBackgroundMode) {
      if (@available(iOS 9.0, *)) {
        self.clLocationManager.allowsBackgroundLocationUpdates = enable;
      }
      if (@available(iOS 11.0, *)) {
        self.clLocationManager.showsBackgroundLocationIndicator = enable;
      }
#ifdef DEBUG
      NSLog(@"[RouteTrackerLocationDiagnostics] background_mode enable=%d "
             "allowsBackground=%d applicationState=%ld",
            enable, [self routeTrackerAllowsBackgroundLocationUpdates],
            (long)UIApplication.sharedApplication.applicationState);
#endif
      result(enable ? @1 : @0);
    } else {
      result(@0);
    }
  } else if ([call.method isEqualToString:@"getLocation"]) {
    if (![CLLocationManager locationServicesEnabled]) {
      result([FlutterError
          errorWithCode:@"SERVICE_STATUS_DISABLED"
                message:@"Failed to get location. Location services disabled"
                details:nil]);
      return;
    }
    if ([CLLocationManager authorizationStatus] ==
        kCLAuthorizationStatusDenied) {
      // Location services are requested but user has denied
      NSString *message =
          @"The user explicitly denied the use of location services for this "
           "app or location services are currently disabled in Settings.";
      result([FlutterError errorWithCode:@"PERMISSION_DENIED"
                                 message:message
                                 details:nil]);
      return;
    }

    self.flutterResult = result;
    self.locationWanted = YES;

    if ([self isPermissionGranted]) {
      [self.clLocationManager startUpdatingLocation];
    } else {
      [self requestPermission];
      if ([self isPermissionGranted]) {
        [self.clLocationManager startUpdatingLocation];
      }
    }
  } else if ([call.method isEqualToString:@"hasPermission"]) {
    if ([self isPermissionGranted]) {
      result([self isHighAccuracyPermitted] ? @1 : @3);
    } else {
      result(@0);
    }
  } else if ([call.method isEqualToString:@"requestPermission"]) {
    if ([self isPermissionGranted]) {
      result([self isHighAccuracyPermitted] ? @1 : @3);
    } else if ([CLLocationManager authorizationStatus] ==
               kCLAuthorizationStatusNotDetermined) {
      self.flutterResult = result;
      self.permissionWanted = YES;
      [self requestPermission];
    } else {
      result(@2);
    }
  } else if ([call.method isEqualToString:@"serviceEnabled"]) {
    if ([CLLocationManager locationServicesEnabled]) {
      result(@1);
    } else {
      result(@0);
    }
  } else if ([call.method isEqualToString:@"requestService"]) {
    if ([CLLocationManager locationServicesEnabled]) {
      result(@1);
    } else {
#if TARGET_OS_OSX
      NSAlert *alert = [[NSAlert alloc] init];
      [alert setMessageText:@"Location is Disabled"];
      [alert setInformativeText:
                 @"To use location, go to your System Preferences > Security & "
                 @"Privacy > Privacy > Location Services."];
      [alert addButtonWithTitle:@"Open"];
      [alert addButtonWithTitle:@"Cancel"];
      [alert beginSheetModalForWindow:NSApplication.sharedApplication.mainWindow
                    completionHandler:^(NSModalResponse returnCode) {
                      if (returnCode == NSAlertFirstButtonReturn) {
                        NSString *urlString =
                            @"x-apple.systempreferences:com.apple.preference."
                            @"security?Privacy_LocationServices";
                        [[NSWorkspace sharedWorkspace]
                            openURL:[NSURL URLWithString:urlString]];
                      }
                    }];
#else
      UIAlertView *alert = [[UIAlertView alloc]
              initWithTitle:@"Location is Disabled"
                    message:@"To use location, go to your Settings App > "
                            @"Privacy > Location Services."
                   delegate:self
          cancelButtonTitle:@"Cancel"
          otherButtonTitles:nil];
      [alert show];
#endif
      result(@0);
    }
  } else {
    result(FlutterMethodNotImplemented);
  }
}

- (void)requestPermission {
#if TARGET_OS_OSX
  if ([[NSBundle mainBundle]
          objectForInfoDictionaryKey:@"NSLocationWhenInUseUsageDescription"] !=
      nil) {
    if (@available(macOS 10.15, *)) {
      [self.clLocationManager requestAlwaysAuthorization];
    }
  }
#else
  if ([[NSBundle mainBundle]
          objectForInfoDictionaryKey:@"NSLocationWhenInUseUsageDescription"] !=
      nil) {
    [self.clLocationManager requestWhenInUseAuthorization];
  } else if ([[NSBundle mainBundle] objectForInfoDictionaryKey:
                                        @"NSLocationAlwaysUsageDescription"] !=
             nil) {
    [self.clLocationManager requestAlwaysAuthorization];
  }
#endif
  else {
    [NSException
         raise:NSInternalInconsistencyException
        format:@"To use location in iOS8 and above you need to define either "
                "NSLocationWhenInUseUsageDescription or "
                "NSLocationAlwaysUsageDescription in the app "
                "bundle's Info.plist file"];
  }
}

- (BOOL)isHighAccuracyPermitted {
#if __IPHONE_14_0
  if (@available(iOS 14.0, *)) {
    CLAccuracyAuthorization accuracy =
        [self.clLocationManager accuracyAuthorization];
    if (accuracy == CLAccuracyAuthorizationReducedAccuracy) {
      return NO;
    }
  }
#endif
  return YES;
}

- (BOOL)isPermissionGranted {
  BOOL isPermissionGranted = NO;
  CLAuthorizationStatus status = [CLLocationManager authorizationStatus];

#if TARGET_OS_OSX
  if (status == kCLAuthorizationStatusAuthorized) {
    // Location services are available
    isPermissionGranted = YES;
  } else if (@available(macOS 10.12, *)) {
    if (status == kCLAuthorizationStatusAuthorizedAlways) {
      // Location services are available
      isPermissionGranted = YES;
    }
  }
#else // if TARGET_OS_IOS
  if (status == kCLAuthorizationStatusAuthorizedWhenInUse ||
      status == kCLAuthorizationStatusAuthorizedAlways) {
    // Location services are available
    isPermissionGranted = YES;
  }
#endif
  else if (status == kCLAuthorizationStatusDenied ||
           status == kCLAuthorizationStatusRestricted) {
    // Location services are requested but user has denied / the app is
    // restricted from getting location
    isPermissionGranted = NO;
  } else if (status == kCLAuthorizationStatusNotDetermined) {
    // Location services never requested / the user still haven't decide
    isPermissionGranted = NO;
  } else {
    isPermissionGranted = NO;
  }

  return isPermissionGranted;
}

- (FlutterError *)onListenWithArguments:(id)arguments
                              eventSink:(FlutterEventSink)events {
  self.flutterEventSink = events;
  self.flutterListening = YES;

#ifdef DEBUG
  self.routeTrackerStreamListenCount += 1;
  NSLog(@"[RouteTrackerLocationDiagnostics] stream_listen count=%lu "
         "applicationState=%ld listening=%d sink=%d allowsBackground=%d",
        (unsigned long)self.routeTrackerStreamListenCount,
        (long)UIApplication.sharedApplication.applicationState,
        self.flutterListening, self.flutterEventSink != nil,
        [self routeTrackerAllowsBackgroundLocationUpdates]);
#endif

  if ([self isPermissionGranted]) {
    [self.clLocationManager startUpdatingLocation];
  } else {
    [self requestPermission];
  }

  return nil;
}

- (FlutterError *)onCancelWithArguments:(id)arguments {
#ifdef DEBUG
  self.routeTrackerStreamCancelCount += 1;
  NSLog(@"[RouteTrackerLocationDiagnostics] stream_cancel count=%lu "
         "delegateCount=%lu emitCount=%lu returnCount=%lu "
         "applicationState=%ld listening=%d sink=%d allowsBackground=%d",
        (unsigned long)self.routeTrackerStreamCancelCount,
        (unsigned long)self.routeTrackerDelegateUpdateCount,
        (unsigned long)self.routeTrackerEventSinkEmitCount,
        (unsigned long)self.routeTrackerEventSinkReturnCount,
        (long)UIApplication.sharedApplication.applicationState,
        self.flutterListening, self.flutterEventSink != nil,
        [self routeTrackerAllowsBackgroundLocationUpdates]);
#endif
  self.flutterListening = NO;
  [self.clLocationManager stopUpdatingLocation];
  return nil;
}

#pragma mark - CLLocationManagerDelegate Methods

- (void)locationManager:(CLLocationManager *)manager
     didUpdateLocations:(NSArray<CLLocation *> *)locations {
  [self.transportHealthState
      recordNativeDeliveryAtMonotonicMs:[self transportHealthMonotonicMs]];
#ifdef DEBUG
  self.routeTrackerDelegateUpdateCount += 1;
  NSLog(@"[RouteTrackerLocationDiagnostics] delegate_update count=%lu "
         "batchCount=%lu applicationState=%ld listening=%d sink=%d "
         "allowsBackground=%d waitNext=%d",
        (unsigned long)self.routeTrackerDelegateUpdateCount,
        (unsigned long)locations.count,
        (long)UIApplication.sharedApplication.applicationState,
        self.flutterListening, self.flutterEventSink != nil,
        [self routeTrackerAllowsBackgroundLocationUpdates],
        self.waitNextLocation);
#endif
  if (self.waitNextLocation > 0) {
    self.waitNextLocation -= 1;
    return;
  }
  CLLocation *location = locations.lastObject;

  NSTimeInterval timeInSeconds = [location.timestamp timeIntervalSince1970];
  BOOL superiorToIos10 =
      [UIDevice currentDevice].systemVersion.floatValue >= 10;
  NSDictionary<NSString *, NSNumber *> *coordinatesDict = @{
    @"latitude" : @(location.coordinate.latitude),
    @"longitude" : @(location.coordinate.longitude),
    @"accuracy" : @(location.horizontalAccuracy),
    @"verticalAccuracy" : @(location.verticalAccuracy),
    @"altitude" : @(location.altitude),
    @"speed" : @(location.speed),
    @"speed_accuracy" : superiorToIos10 ? @(location.speedAccuracy) : @0.0,
    @"heading" : @(location.course),
    @"time" :
        @(((double)timeInSeconds) * 1000.0) // in milliseconds since the epoch
  };

  if (self.locationWanted) {
    self.locationWanted = NO;
    self.flutterResult(coordinatesDict);
  }
  if (self.flutterListening) {
#ifdef DEBUG
    self.routeTrackerEventSinkEmitCount += 1;
    NSLog(@"[RouteTrackerLocationDiagnostics] event_sink_emit count=%lu "
           "delegateCount=%lu applicationState=%ld",
          (unsigned long)self.routeTrackerEventSinkEmitCount,
          (unsigned long)self.routeTrackerDelegateUpdateCount,
          (long)UIApplication.sharedApplication.applicationState);
#endif
    self.flutterEventSink(coordinatesDict);
#ifdef DEBUG
    self.routeTrackerEventSinkReturnCount += 1;
    NSLog(@"[RouteTrackerLocationDiagnostics] event_sink_return count=%lu "
           "delegateCount=%lu applicationState=%ld",
          (unsigned long)self.routeTrackerEventSinkReturnCount,
          (unsigned long)self.routeTrackerDelegateUpdateCount,
          (long)UIApplication.sharedApplication.applicationState);
#endif
  } else {
#ifdef DEBUG
    NSLog(@"[RouteTrackerLocationDiagnostics] stream_inactive_stop "
           "delegateCount=%lu emitCount=%lu returnCount=%lu "
           "applicationState=%ld sink=%d allowsBackground=%d",
          (unsigned long)self.routeTrackerDelegateUpdateCount,
          (unsigned long)self.routeTrackerEventSinkEmitCount,
          (unsigned long)self.routeTrackerEventSinkReturnCount,
          (long)UIApplication.sharedApplication.applicationState,
          self.flutterEventSink != nil,
          [self routeTrackerAllowsBackgroundLocationUpdates]);
#endif
    [self.clLocationManager stopUpdatingLocation];
    self.waitNextLocation = 2;
  }
}

- (void)locationManager:(CLLocationManager *)manager
       didFailWithError:(NSError *)error {
  NSString *eventType = @"nativeError";
  NSString *reason = [NSString stringWithFormat:@"clError_%ld",
                                                (long)error.code];
  if ([error.domain isEqualToString:kCLErrorDomain]) {
    switch ((CLError)error.code) {
    case kCLErrorLocationUnknown:
      eventType = @"transientError";
      reason = @"locationUnknown";
      break;
    case kCLErrorDenied:
      eventType = @"actionRequired";
      reason = @"denied";
      break;
    case kCLErrorNetwork:
      eventType = @"transientError";
      reason = @"network";
      break;
    default:
      break;
    }
  }
  [self emitTransportHealthEventType:eventType
                              reason:reason
                         clErrorCode:@(error.code)];
}

- (void)locationManagerDidPauseLocationUpdates:(CLLocationManager *)manager {
  [self emitTransportHealthEventType:@"paused"
                              reason:@"automaticPause"
                         clErrorCode:nil];
}

- (void)locationManagerDidResumeLocationUpdates:(CLLocationManager *)manager {
  [self emitTransportHealthEventType:@"resumed"
                              reason:@"automaticResume"
                         clErrorCode:nil];
}

- (void)locationManager:(CLLocationManager *)manager
    didChangeAuthorizationStatus:(CLAuthorizationStatus)status {
  if (!self.hasLastAuthorizationStatus ||
      self.lastAuthorizationStatus != status) {
    self.hasLastAuthorizationStatus = YES;
    self.lastAuthorizationStatus = status;
    NSString *eventType =
        status == kCLAuthorizationStatusDenied ||
                status == kCLAuthorizationStatusRestricted
            ? @"actionRequired"
            : @"authorization";
    [self emitTransportHealthEventType:eventType
                                reason:[self
                                           transportHealthAuthorizationReason:
                                               status]
                           clErrorCode:nil];
  }
  if (status == kCLAuthorizationStatusDenied) {
    if (self.permissionWanted) {
      self.permissionWanted = NO;
      self.flutterResult(@0);
    }
  }
#if TARGET_OS_OSX
  else if (status == kCLAuthorizationStatusAuthorized) {
    if (self.permissionWanted) {
      self.permissionWanted = NO;
      self.flutterResult(@1);
    }

    if (self.locationWanted || self.flutterListening) {
      [self.clLocationManager startUpdatingLocation];
    }
  } else if (@available(macOS 10.12, *)) {
    if (status == kCLAuthorizationStatusAuthorizedAlways) {
      if (self.permissionWanted) {
        self.permissionWanted = NO;
        self.flutterResult(@1);
      }

      if (self.locationWanted || self.flutterListening) {
        [self.clLocationManager startUpdatingLocation];
      }
    }
  }
#else // if TARGET_OS_IOS
  else if (status == kCLAuthorizationStatusAuthorizedWhenInUse ||
           status == kCLAuthorizationStatusAuthorizedAlways) {
    if (self.permissionWanted) {
      self.permissionWanted = NO;
      self.flutterResult([self isHighAccuracyPermitted] ? @1 : @3);
    }

    if (self.locationWanted || self.flutterListening) {
      [self.clLocationManager startUpdatingLocation];
    }
  }
#endif
}

#if __IPHONE_OS_VERSION_MAX_ALLOWED >= 140000
- (void)locationManagerDidChangeAuthorization:(CLLocationManager *)manager
    API_AVAILABLE(ios(14.0)) {
  [self locationManager:manager
      didChangeAuthorizationStatus:manager.authorizationStatus];
}
#endif

@end
