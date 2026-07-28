import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:location/location.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('lyokone/location');

  tearDown(() {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
  });

  test('start returns the exact promoted generation ACK', () async {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      expect(call.method, 'startForegroundLocationService');
      expect(call.arguments, <String, dynamic>{'generation': 23});
      return <String, dynamic>{'generation': 23, 'foreground': true};
    });

    final session = await Location().startForegroundLocationService(
      generation: 23,
    );

    expect(session.generation, 23);
    expect(session.foreground, isTrue);
  });

  test('stop preserves stale generation evidence', () async {
    binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      expect(call.method, 'stopForegroundLocationService');
      return <String, dynamic>{
        'generation': 22,
        'stopped': false,
        'stale': true,
        'activeGeneration': 23,
      };
    });

    final result = await Location().stopForegroundLocationService(
      generation: 22,
    );

    expect(result.stopped, isFalse);
    expect(result.stale, isTrue);
    expect(result.activeGeneration, 23);
  });
}
