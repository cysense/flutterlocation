import 'package:flutter/services.dart';

const MethodChannel _locationMethodChannel = MethodChannel('lyokone/location');

/// Acknowledges that Android promoted the requested generation to foreground.
class AndroidForegroundLocationServiceSession {
  /// Creates a foreground service session acknowledgement.
  const AndroidForegroundLocationServiceSession({
    required this.generation,
    required this.foreground,
  });

  /// Decodes a native foreground service session acknowledgement.
  factory AndroidForegroundLocationServiceSession.fromMap(
    Map<dynamic, dynamic> data,
  ) {
    return AndroidForegroundLocationServiceSession(
      generation: data['generation'] as int,
      foreground: data['foreground'] as bool,
    );
  }

  /// The exact generation promoted by Android.
  final int generation;

  /// Whether Android completed foreground promotion before acknowledging.
  final bool foreground;
}

/// Result of conditionally stopping an Android foreground location service.
class AndroidForegroundLocationServiceStopResult {
  /// Creates an exact-generation stop result.
  const AndroidForegroundLocationServiceStopResult({
    required this.generation,
    required this.stopped,
    required this.stale,
    required this.activeGeneration,
  });

  /// Decodes a native exact-generation stop result.
  factory AndroidForegroundLocationServiceStopResult.fromMap(
    Map<dynamic, dynamic> data,
  ) {
    return AndroidForegroundLocationServiceStopResult(
      generation: data['generation'] as int,
      stopped: data['stopped'] as bool,
      stale: data['stale'] as bool,
      activeGeneration: data['activeGeneration'] as int?,
    );
  }

  /// The generation requested by the caller.
  final int generation;

  /// Whether the requested generation was stopped.
  final bool stopped;

  /// Whether a newer or otherwise different generation remained active.
  final bool stale;

  /// The generation still active after this request, when present.
  final int? activeGeneration;
}

/// Fork-specific Android foreground location service lifecycle API.
mixin AndroidForegroundLocationService {
  /// Starts and waits for foreground promotion of [generation].
  Future<AndroidForegroundLocationServiceSession>
      startForegroundLocationService({required int generation}) async {
    final data = await _locationMethodChannel.invokeMapMethod<dynamic, dynamic>(
      'startForegroundLocationService',
      <String, dynamic>{'generation': generation},
    );
    if (data == null) {
      throw PlatformException(
        code: 'NULL_FOREGROUND_START_RESULT',
        message: 'Android foreground location service returned no start ACK.',
      );
    }
    return AndroidForegroundLocationServiceSession.fromMap(data);
  }

  /// Stops only the exact active [generation].
  Future<AndroidForegroundLocationServiceStopResult>
      stopForegroundLocationService({required int generation}) async {
    final data = await _locationMethodChannel.invokeMapMethod<dynamic, dynamic>(
      'stopForegroundLocationService',
      <String, dynamic>{'generation': generation},
    );
    if (data == null) {
      throw PlatformException(
        code: 'NULL_FOREGROUND_STOP_RESULT',
        message: 'Android foreground location service returned no stop ACK.',
      );
    }
    return AndroidForegroundLocationServiceStopResult.fromMap(data);
  }
}
