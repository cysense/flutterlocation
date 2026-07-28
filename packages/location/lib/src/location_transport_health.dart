import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Result of binding transport-health observation to a native location stream.
enum LocationTransportHealthBeginStatus {
  /// A new exact native session was created.
  started,

  /// Another native health session is already active.
  conflict,

  /// The coordinate stream is not currently listening.
  notListening,

  /// Location service or authorization requires user action.
  actionRequired,

  /// The platform does not implement the transport-health contract.
  unsupported,

  /// The native status is newer than this Dart client.
  unknown,
}

/// Result of ending or reasserting an exact transport-health session.
enum LocationTransportHealthCommandStatus {
  /// The exact native health session was invalidated.
  ended,

  /// Native location updates were reasserted without stopping the manager.
  reasserted,

  /// The supplied token or generation no longer owns native transport.
  stale,

  /// The coordinate stream is not currently listening.
  notListening,

  /// Location service or authorization requires user action.
  actionRequired,

  /// The platform does not implement the transport-health contract.
  unsupported,

  /// The native status is newer than this Dart client.
  unknown,
}

/// Result of a debug-only native transport-health stimulus.
enum LocationTransportHealthDebugStimulusStatus {
  /// The exact native session emitted the requested delegate event.
  emitted,

  /// The supplied token or generation no longer owns native transport.
  stale,

  /// A required native event listener is not attached.
  notListening,

  /// The platform or build does not expose debug stimulation.
  unsupported,

  /// The native status is newer than this Dart client.
  unknown,
}

/// Ownership state represented by a native transport-health snapshot.
enum LocationTransportHealthSnapshotStatus {
  /// The supplied session owns the current native generation.
  active,

  /// No native health session is active.
  inactive,

  /// The supplied session does not own the current native generation.
  stale,

  /// The native status is newer than this Dart client.
  unknown,
}

/// Native state transition emitted separately from coordinate delivery.
enum LocationTransportHealthEventType {
  /// Initial state emitted when a health listener attaches.
  snapshot,

  /// An exact recording transport session was bound.
  sessionStarted,

  /// An exact recording transport session was invalidated.
  sessionEnded,

  /// A native error such as Core Location's location-unknown is transient.
  transientError,

  /// A native error was not classified as transient or action-required.
  nativeError,

  /// Location service or authorization requires user action.
  actionRequired,

  /// Native location updates were automatically paused.
  paused,

  /// Native location updates resumed after an automatic pause.
  resumed,

  /// Native authorization state changed.
  authorization,

  /// Native location updates were reasserted without a stop.
  reasserted,

  /// Android foreground-service or coordinate-request ownership changed.
  serviceLifecycle,

  /// The native event is newer than this Dart client.
  unknown,
}

/// Opaque identity required by every native transport-health command.
class LocationTransportHealthSession {
  /// Creates an exact token and native manager-generation pair.
  const LocationTransportHealthSession({
    required this.sessionToken,
    required this.managerGeneration,
  });

  /// Opaque token minted by native code for one recording binding.
  final String sessionToken;

  /// Monotonically advancing native manager binding generation.
  final int managerGeneration;

  /// Encodes the exact identity for a MethodChannel command.
  Map<String, dynamic> toArguments() => <String, dynamic>{
        'sessionToken': sessionToken,
        'managerGeneration': managerGeneration,
      };
}

/// Typed result of attempting to start native transport-health observation.
class LocationTransportHealthBeginResult {
  /// Creates a begin result.
  const LocationTransportHealthBeginResult({
    required this.status,
    this.session,
    this.reason,
    this.managerGeneration,
  });

  /// Decodes a native begin result.
  factory LocationTransportHealthBeginResult.fromMap(Map<String, dynamic> map) {
    final status = _parseBeginStatus(map['status']);
    final token = map['sessionToken'];
    final generation = _readInt(map['managerGeneration']);
    LocationTransportHealthSession? session;
    if (status == LocationTransportHealthBeginStatus.started &&
        token is String &&
        token.isNotEmpty &&
        generation != null &&
        generation > 0) {
      session = LocationTransportHealthSession(
        sessionToken: token,
        managerGeneration: generation,
      );
    }
    return LocationTransportHealthBeginResult(
      status: status,
      session: session,
      reason: map['reason'] as String?,
      managerGeneration: generation,
    );
  }

  /// Native begin status.
  final LocationTransportHealthBeginStatus status;

  /// Exact identity when [status] is [LocationTransportHealthBeginStatus.started].
  final LocationTransportHealthSession? session;

  /// Stable native reason for non-started results.
  final String? reason;

  /// Current native generation when it is safe to expose.
  final int? managerGeneration;
}

/// Typed result of an exact native end or reassert command.
class LocationTransportHealthCommandResult {
  /// Creates a command result.
  const LocationTransportHealthCommandResult({
    required this.status,
    this.reason,
    this.managerGeneration,
  });

  /// Decodes a native command result.
  factory LocationTransportHealthCommandResult.fromMap(
    Map<String, dynamic> map,
  ) {
    return LocationTransportHealthCommandResult(
      status: _parseCommandStatus(map['status']),
      reason: map['reason'] as String?,
      managerGeneration: _readInt(map['managerGeneration']),
    );
  }

  /// Native command status.
  final LocationTransportHealthCommandStatus status;

  /// Stable native reason for non-success results.
  final String? reason;

  /// Native generation associated with the result.
  final int? managerGeneration;
}

/// Typed result of a debug-only native transport-health stimulus.
class LocationTransportHealthDebugStimulusResult {
  /// Creates a debug stimulus result.
  const LocationTransportHealthDebugStimulusResult({
    required this.status,
    this.reason,
    this.managerGeneration,
  });

  /// Decodes a native debug stimulus result.
  factory LocationTransportHealthDebugStimulusResult.fromMap(
    Map<String, dynamic> map,
  ) {
    return LocationTransportHealthDebugStimulusResult(
      status: _parseDebugStimulusStatus(map['status']),
      reason: map['reason'] as String?,
      managerGeneration: _readInt(map['managerGeneration']),
    );
  }

  /// Native stimulus status.
  final LocationTransportHealthDebugStimulusStatus status;

  /// Stable native reason for non-emitted results.
  final String? reason;

  /// Current native generation when it is safe to expose.
  final int? managerGeneration;
}

/// Low-cost native transport snapshot used to diagnose delivery and bridge gaps.
class LocationTransportHealthSnapshot {
  /// Creates a transport-health snapshot.
  const LocationTransportHealthSnapshot({
    required this.schemaVersion,
    required this.status,
    required this.managerGeneration,
    required this.nativeDeliverySequence,
    required this.eventSequence,
    required this.lastNativeDeliveryMonotonicMs,
    required this.maximumNativeDeliveryIntervalMs,
    required this.nativeDeliveryCadenceBucketCounts,
    required this.observedMonotonicMs,
    required this.sessionActive,
    required this.coordinateStreamListening,
    required this.transportHealthListening,
    required this.locationServicesEnabled,
    required this.authorizationStatus,
    required this.authorizationReason,
    required this.allowsBackgroundLocationUpdates,
    required this.pausesLocationUpdatesAutomatically,
    required this.applicationState,
    this.platform = 'unknown',
    this.startedServiceActive = false,
    this.foregroundServiceActive = false,
    this.serviceGeneration = 0,
    this.serviceStartId = 0,
    this.boundClientCount = 0,
    this.locationRequestActive = false,
    this.serviceLifecycleEventCounts = const <String, int>{},
  });

  /// Decodes a native snapshot.
  factory LocationTransportHealthSnapshot.fromMap(Map<String, dynamic> map) {
    return LocationTransportHealthSnapshot(
      schemaVersion: _readInt(map['schemaVersion']) ?? 0,
      status: _parseSnapshotStatus(map['status']),
      managerGeneration: _readInt(map['managerGeneration']) ?? 0,
      nativeDeliverySequence: _readInt(map['nativeDeliverySequence']) ?? 0,
      eventSequence: _readInt(map['eventSequence']) ?? 0,
      lastNativeDeliveryMonotonicMs:
          _readDouble(map['lastNativeDeliveryMonotonicMs']) ?? 0,
      maximumNativeDeliveryIntervalMs:
          _readInt(map['maximumNativeDeliveryIntervalMs']) ?? 0,
      nativeDeliveryCadenceBucketCounts:
          _readCountMap(map['nativeDeliveryCadenceBucketCounts']),
      observedMonotonicMs: _readDouble(map['observedMonotonicMs']) ?? 0,
      sessionActive: map['sessionActive'] == true,
      coordinateStreamListening: map['coordinateStreamListening'] == true,
      transportHealthListening: map['transportHealthListening'] == true,
      locationServicesEnabled: map['locationServicesEnabled'] == true,
      authorizationStatus: _readInt(map['authorizationStatus']) ?? 0,
      authorizationReason: map['authorizationReason'] as String? ?? 'unknown',
      allowsBackgroundLocationUpdates:
          map['allowsBackgroundLocationUpdates'] == true,
      pausesLocationUpdatesAutomatically:
          map['pausesLocationUpdatesAutomatically'] == true,
      applicationState: _readInt(map['applicationState']) ?? 0,
      platform: map['platform'] as String? ?? 'unknown',
      startedServiceActive: map['startedServiceActive'] == true,
      foregroundServiceActive: map['foregroundServiceActive'] == true,
      serviceGeneration: _readInt(map['serviceGeneration']) ?? 0,
      serviceStartId: _readInt(map['serviceStartId']) ?? 0,
      boundClientCount: _readInt(map['boundClientCount']) ?? 0,
      locationRequestActive: map['locationRequestActive'] == true,
      serviceLifecycleEventCounts:
          _readCountMap(map['serviceLifecycleEventCounts']),
    );
  }

  /// Snapshot payload schema.
  final int schemaVersion;

  /// Exact-session ownership status.
  final LocationTransportHealthSnapshotStatus status;

  /// Current native manager binding generation.
  final int managerGeneration;

  /// Native delegate callbacks observed during the active session.
  final int nativeDeliverySequence;

  /// Native state transitions emitted during the active session.
  final int eventSequence;

  /// Process-uptime milliseconds of the latest native delegate callback.
  final double lastNativeDeliveryMonotonicMs;

  /// Largest interval between consecutive native delegate callbacks.
  final int maximumNativeDeliveryIntervalMs;

  /// Fixed-bucket native delegate callback cadence for the exact session.
  final Map<String, int> nativeDeliveryCadenceBucketCounts;

  /// Process-uptime milliseconds at which this snapshot was created.
  final double observedMonotonicMs;

  /// Whether native code currently retains a health session token.
  final bool sessionActive;

  /// Whether the coordinate EventChannel has an active listener.
  final bool coordinateStreamListening;

  /// Whether the transport-state EventChannel has an active listener.
  final bool transportHealthListening;

  /// Whether system location services are currently enabled.
  final bool locationServicesEnabled;

  /// Raw Core Location authorization status value.
  final int authorizationStatus;

  /// Stable textual Core Location authorization reason.
  final String authorizationReason;

  /// Whether the manager is configured for background updates.
  final bool allowsBackgroundLocationUpdates;

  /// Whether Core Location may automatically pause updates.
  final bool pausesLocationUpdatesAutomatically;

  /// Raw UIApplication state value at observation time.
  final int applicationState;

  /// Native platform that produced this snapshot.
  final String platform;

  /// Whether Android retains the started-service lifetime.
  final bool startedServiceActive;

  /// Whether Android has promoted the service with a location notification.
  final bool foregroundServiceActive;

  /// Exact Android foreground-service generation.
  final int serviceGeneration;

  /// Android start ID associated with [serviceGeneration].
  final int serviceStartId;

  /// Number of clients currently bound to the Android service.
  final int boundClientCount;

  /// Whether a native fused-location request is active.
  final bool locationRequestActive;

  /// Bounded Android service and coordinate-request lifecycle counters.
  final Map<String, int> serviceLifecycleEventCounts;
}

/// Typed native state transition with its contemporaneous snapshot.
class LocationTransportHealthEvent {
  /// Creates a native state event.
  const LocationTransportHealthEvent({
    required this.type,
    required this.reason,
    required this.snapshot,
    this.clErrorCode,
  });

  /// Decodes a native state event.
  factory LocationTransportHealthEvent.fromMap(Map<String, dynamic> map) {
    return LocationTransportHealthEvent(
      type: _parseEventType(map['eventType']),
      reason: map['reason'] as String? ?? 'unknown',
      clErrorCode: _readInt(map['clErrorCode']),
      snapshot: LocationTransportHealthSnapshot.fromMap(map),
    );
  }

  /// Event classification.
  final LocationTransportHealthEventType type;

  /// Stable platform reason.
  final String reason;

  /// Raw Core Location error code when the event represents an error.
  final int? clErrorCode;

  /// Native state observed with this event.
  final LocationTransportHealthSnapshot snapshot;
}

/// Native transport-health command and observation client.
class LocationTransportHealth {
  /// Returns the process-wide client.
  factory LocationTransportHealth() => instance;

  LocationTransportHealth._(this._methodChannel, this._eventChannel);

  @visibleForTesting

  /// Creates a client backed by injected channels.
  LocationTransportHealth.withChannels(
    MethodChannel methodChannel,
    EventChannel eventChannel,
  ) : this._(methodChannel, eventChannel);

  /// Process-wide client using the plugin's production channels.
  static LocationTransportHealth instance = LocationTransportHealth._(
    const MethodChannel('lyokone/location'),
    const EventChannel('lyokone/locationtransporthealth'),
  );

  final MethodChannel _methodChannel;
  final EventChannel _eventChannel;
  Stream<LocationTransportHealthEvent>? _events;

  /// Binds observation to the currently listening native coordinate stream.
  Future<LocationTransportHealthBeginResult> beginSession() async {
    final map = await _invokeMap('beginTransportHealthSession');
    return LocationTransportHealthBeginResult.fromMap(map);
  }

  /// Invalidates [session] without stopping the coordinate stream.
  Future<LocationTransportHealthCommandResult> endSession(
    LocationTransportHealthSession session,
  ) async {
    final map = await _invokeMap(
      'endTransportHealthSession',
      session.toArguments(),
    );
    return LocationTransportHealthCommandResult.fromMap(map);
  }

  /// Reasserts updates for [session] without first stopping Core Location.
  Future<LocationTransportHealthCommandResult> reassert(
    LocationTransportHealthSession session,
  ) async {
    final map = await _invokeMap(
      'reassertTransportHealthSession',
      session.toArguments(),
    );
    return LocationTransportHealthCommandResult.fromMap(map);
  }

  /// Reads native delivery and bridge state for [session].
  Future<LocationTransportHealthSnapshot> snapshot(
    LocationTransportHealthSession session,
  ) async {
    final map = await _invokeMap(
      'getTransportHealthSnapshot',
      session.toArguments(),
    );
    return LocationTransportHealthSnapshot.fromMap(map);
  }

  /// Emits the native automatic-pause delegate event for [session] in a
  /// DEBUG iOS build. Release and unsupported platforms reject the command.
  Future<LocationTransportHealthDebugStimulusResult>
      debugSimulateAutomaticPause(
    LocationTransportHealthSession session,
  ) async {
    try {
      final map = await _invokeMap(
        'debugSimulateTransportHealthPause',
        session.toArguments(),
      );
      return LocationTransportHealthDebugStimulusResult.fromMap(map);
    } on MissingPluginException {
      return const LocationTransportHealthDebugStimulusResult(
        status: LocationTransportHealthDebugStimulusStatus.unsupported,
        reason: 'debug_stimulus_unavailable',
      );
    }
  }

  /// Native state transitions, separate from the coordinate EventChannel.
  Stream<LocationTransportHealthEvent> get events {
    return _events ??= _eventChannel.receiveBroadcastStream().map((event) {
      return LocationTransportHealthEvent.fromMap(_castMap(event));
    });
  }

  Future<Map<String, dynamic>> _invokeMap(
    String method, [
    Map<String, dynamic>? arguments,
  ]) async {
    final result = await _methodChannel.invokeMethod<dynamic>(
      method,
      arguments,
    );
    return _castMap(result);
  }
}

Map<String, dynamic> _castMap(Object? value) {
  if (value is! Map) {
    throw const FormatException('Expected a transport-health map');
  }
  return Map<String, dynamic>.from(value);
}

int? _readInt(Object? value) => value is num ? value.toInt() : null;

Map<String, int> _readCountMap(Object? value) {
  if (value is! Map) {
    return const <String, int>{};
  }
  return Map<String, int>.unmodifiable(<String, int>{
    for (final entry in value.entries)
      if (_readInt(entry.value) case final count?)
        entry.key.toString(): count < 0 ? 0 : count,
  });
}

double? _readDouble(Object? value) => value is num ? value.toDouble() : null;

LocationTransportHealthBeginStatus _parseBeginStatus(Object? value) {
  return switch (value) {
    'started' => LocationTransportHealthBeginStatus.started,
    'conflict' => LocationTransportHealthBeginStatus.conflict,
    'notListening' => LocationTransportHealthBeginStatus.notListening,
    'actionRequired' => LocationTransportHealthBeginStatus.actionRequired,
    'unsupported' => LocationTransportHealthBeginStatus.unsupported,
    _ => LocationTransportHealthBeginStatus.unknown,
  };
}

LocationTransportHealthCommandStatus _parseCommandStatus(Object? value) {
  return switch (value) {
    'ended' => LocationTransportHealthCommandStatus.ended,
    'reasserted' => LocationTransportHealthCommandStatus.reasserted,
    'stale' => LocationTransportHealthCommandStatus.stale,
    'notListening' => LocationTransportHealthCommandStatus.notListening,
    'actionRequired' => LocationTransportHealthCommandStatus.actionRequired,
    'unsupported' => LocationTransportHealthCommandStatus.unsupported,
    _ => LocationTransportHealthCommandStatus.unknown,
  };
}

LocationTransportHealthDebugStimulusStatus _parseDebugStimulusStatus(
  Object? value,
) {
  return switch (value) {
    'emitted' => LocationTransportHealthDebugStimulusStatus.emitted,
    'stale' => LocationTransportHealthDebugStimulusStatus.stale,
    'notListening' => LocationTransportHealthDebugStimulusStatus.notListening,
    'unsupported' => LocationTransportHealthDebugStimulusStatus.unsupported,
    _ => LocationTransportHealthDebugStimulusStatus.unknown,
  };
}

LocationTransportHealthSnapshotStatus _parseSnapshotStatus(Object? value) {
  return switch (value) {
    'active' => LocationTransportHealthSnapshotStatus.active,
    'inactive' => LocationTransportHealthSnapshotStatus.inactive,
    'stale' => LocationTransportHealthSnapshotStatus.stale,
    _ => LocationTransportHealthSnapshotStatus.unknown,
  };
}

LocationTransportHealthEventType _parseEventType(Object? value) {
  return switch (value) {
    'snapshot' => LocationTransportHealthEventType.snapshot,
    'sessionStarted' => LocationTransportHealthEventType.sessionStarted,
    'sessionEnded' => LocationTransportHealthEventType.sessionEnded,
    'transientError' => LocationTransportHealthEventType.transientError,
    'nativeError' => LocationTransportHealthEventType.nativeError,
    'actionRequired' => LocationTransportHealthEventType.actionRequired,
    'paused' => LocationTransportHealthEventType.paused,
    'resumed' => LocationTransportHealthEventType.resumed,
    'authorization' => LocationTransportHealthEventType.authorization,
    'reasserted' => LocationTransportHealthEventType.reasserted,
    'serviceLifecycle' => LocationTransportHealthEventType.serviceLifecycle,
    _ => LocationTransportHealthEventType.unknown,
  };
}
