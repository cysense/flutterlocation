import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:location/location.dart';

class FakeEventChannel extends EventChannel {
  FakeEventChannel(this.stream) : super('test/locationtransporthealth');

  final Stream<dynamic> stream;

  @override
  Stream<dynamic> receiveBroadcastStream([dynamic arguments]) => stream;
}

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const methodChannel = MethodChannel('test/location');
  late StreamController<dynamic> eventController;
  late LocationTransportHealth transportHealth;
  final calls = <MethodCall>[];

  setUp(() {
    eventController = StreamController<dynamic>.broadcast();
    transportHealth = LocationTransportHealth.withChannels(
      methodChannel,
      FakeEventChannel(eventController.stream),
    );
    calls.clear();
    binding.defaultBinaryMessenger.setMockMethodCallHandler(methodChannel, (
      call,
    ) async {
      calls.add(call);
      return switch (call.method) {
        'beginTransportHealthSession' => <String, dynamic>{
            'status': 'started',
            'sessionToken': 'session-a',
            'managerGeneration': 7,
          },
        'endTransportHealthSession' => <String, dynamic>{
            'status': 'ended',
            'managerGeneration': 7,
          },
        'reassertTransportHealthSession' => <String, dynamic>{
            'status': 'reasserted',
            'managerGeneration': 7,
          },
        'getTransportHealthSnapshot' => _snapshotMap(),
        'debugSimulateTransportHealthPause' => <String, dynamic>{
            'status': 'emitted',
            'managerGeneration': 7,
          },
        _ => throw MissingPluginException(call.method),
      };
    });
  });

  tearDown(() async {
    await eventController.close();
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      methodChannel,
      null,
    );
  });

  test('begin returns an exact native session identity', () async {
    final result = await transportHealth.beginSession();

    expect(result.status, LocationTransportHealthBeginStatus.started);
    expect(result.session?.sessionToken, 'session-a');
    expect(result.session?.managerGeneration, 7);
    expect(calls, <Matcher>[
      isMethodCall('beginTransportHealthSession', arguments: null),
    ]);
  });

  test('end and reassert carry both token and generation', () async {
    const session = LocationTransportHealthSession(
      sessionToken: 'session-a',
      managerGeneration: 7,
    );

    final reasserted = await transportHealth.reassert(session);
    final ended = await transportHealth.endSession(session);

    expect(reasserted.status, LocationTransportHealthCommandStatus.reasserted);
    expect(ended.status, LocationTransportHealthCommandStatus.ended);
    expect(calls, <Matcher>[
      isMethodCall(
        'reassertTransportHealthSession',
        arguments: session.toArguments(),
      ),
      isMethodCall(
        'endTransportHealthSession',
        arguments: session.toArguments(),
      ),
    ]);
  });

  test('snapshot preserves native and bridge observations', () async {
    const session = LocationTransportHealthSession(
      sessionToken: 'session-a',
      managerGeneration: 7,
    );

    final snapshot = await transportHealth.snapshot(session);

    expect(snapshot.status, LocationTransportHealthSnapshotStatus.active);
    expect(snapshot.managerGeneration, 7);
    expect(snapshot.nativeDeliverySequence, 23);
    expect(snapshot.lastNativeDeliveryMonotonicMs, 1200.5);
    expect(snapshot.maximumNativeDeliveryIntervalMs, 2100);
    expect(snapshot.nativeDeliveryCadenceBucketCounts, <String, int>{
      'le1000ms': 18,
      'le5000ms': 4,
    });
    expect(snapshot.coordinateStreamListening, isTrue);
    expect(snapshot.allowsBackgroundLocationUpdates, isTrue);
    expect(snapshot.pausesLocationUpdatesAutomatically, isFalse);
    expect(snapshot.platform, 'android');
    expect(snapshot.startedServiceActive, isTrue);
    expect(snapshot.foregroundServiceActive, isTrue);
    expect(snapshot.serviceGeneration, 7);
    expect(snapshot.serviceStartId, 41);
    expect(snapshot.boundClientCount, 1);
    expect(snapshot.locationRequestActive, isTrue);
    expect(snapshot.serviceLifecycleEventCounts, <String, int>{
      'foregroundPromoted': 1,
      'locationRequestStarted': 1,
    });
  });

  test('debug pause stimulus carries the exact native session', () async {
    const session = LocationTransportHealthSession(
      sessionToken: 'session-a',
      managerGeneration: 7,
    );

    final result = await transportHealth.debugSimulateAutomaticPause(session);

    expect(
      result.status,
      LocationTransportHealthDebugStimulusStatus.emitted,
    );
    expect(result.managerGeneration, 7);
    expect(calls, <Matcher>[
      isMethodCall(
        'debugSimulateTransportHealthPause',
        arguments: session.toArguments(),
      ),
    ]);
  });

  test('missing debug pause stimulus stays typed as unsupported', () async {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(
      methodChannel,
      (call) async => throw MissingPluginException(call.method),
    );

    final result = await transportHealth.debugSimulateAutomaticPause(
      const LocationTransportHealthSession(
        sessionToken: 'session-a',
        managerGeneration: 7,
      ),
    );

    expect(
      result.status,
      LocationTransportHealthDebugStimulusStatus.unsupported,
    );
  });

  test(
    'state events are typed without terminating coordinate delivery',
    () async {
      final eventFuture = transportHealth.events.first;
      eventController.add(<String, dynamic>{
        ..._snapshotMap(),
        'status': 'event',
        'eventType': 'transientError',
        'reason': 'locationUnknown',
        'clErrorCode': 0,
      });

      final event = await eventFuture;

      expect(event.type, LocationTransportHealthEventType.transientError);
      expect(event.reason, 'locationUnknown');
      expect(event.clErrorCode, 0);
      expect(event.snapshot.nativeDeliverySequence, 23);
    },
  );

  test('unknown native values stay typed and non-destructive', () {
    final begin = LocationTransportHealthBeginResult.fromMap(<String, dynamic>{
      'status': 'futureStatus',
    });
    final command = LocationTransportHealthCommandResult.fromMap(
      <String, dynamic>{'status': 'futureStatus'},
    );
    final event = LocationTransportHealthEvent.fromMap(<String, dynamic>{
      ..._snapshotMap(),
      'eventType': 'futureEvent',
      'reason': 'futureReason',
    });

    expect(begin.status, LocationTransportHealthBeginStatus.unknown);
    expect(command.status, LocationTransportHealthCommandStatus.unknown);
    expect(event.type, LocationTransportHealthEventType.unknown);
  });

  test('Android service lifecycle events remain typed observations', () async {
    final eventFuture = transportHealth.events.first;
    eventController.add(<String, dynamic>{
      ..._snapshotMap(),
      'status': 'event',
      'eventType': 'serviceLifecycle',
      'reason': 'clientUnbound',
    });

    final event = await eventFuture;

    expect(event.type, LocationTransportHealthEventType.serviceLifecycle);
    expect(event.reason, 'clientUnbound');
    expect(event.snapshot.foregroundServiceActive, isTrue);
  });
}

Map<String, dynamic> _snapshotMap() => <String, dynamic>{
      'schemaVersion': 3,
      'platform': 'android',
      'status': 'active',
      'managerGeneration': 7,
      'nativeDeliverySequence': 23,
      'eventSequence': 4,
      'lastNativeDeliveryMonotonicMs': 1200.5,
      'maximumNativeDeliveryIntervalMs': 2100,
      'nativeDeliveryCadenceBucketCounts': <String, int>{
        'le1000ms': 18,
        'le5000ms': 4,
      },
      'observedMonotonicMs': 1250.5,
      'sessionActive': true,
      'coordinateStreamListening': true,
      'transportHealthListening': true,
      'locationServicesEnabled': true,
      'authorizationStatus': 4,
      'authorizationReason': 'authorizedAlways',
      'allowsBackgroundLocationUpdates': true,
      'pausesLocationUpdatesAutomatically': false,
      'applicationState': 2,
      'startedServiceActive': true,
      'foregroundServiceActive': true,
      'serviceGeneration': 7,
      'serviceStartId': 41,
      'boundClientCount': 1,
      'locationRequestActive': true,
      'serviceLifecycleEventCounts': <String, int>{
        'foregroundPromoted': 1,
        'locationRequestStarted': 1,
      },
    };
