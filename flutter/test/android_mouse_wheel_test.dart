import 'package:flutter/services.dart';
import 'package:flutter_hbb/mobile/widgets/android_mouse_wheel.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = binding.defaultBinaryMessenger;
  const channel = MethodChannel('com.rusttable.remote/mouse_wheel');

  Future<void> wheel(double dx, double dy) async {
    await messenger.handlePlatformMessage(
        channel.name,
        channel.codec
            .encodeMethodCall(MethodCall('wheel', {'dx': dx, 'dy': dy})),
        null);
  }

  late List<(int, int)> sent;
  late List<bool> active;
  late AndroidMouseWheel listener;

  setUp(() {
    sent = [];
    active = [];
    listener = AndroidMouseWheel((x, y) async => sent.add((x, y)));
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'setActive');
      active.add(call.arguments as bool);
      return null;
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
  });

  test('native wheel directions reach only the attached remote session',
      () async {
    await wheel(0, 1);
    expect(sent, isEmpty);
    await listener.attach();
    await wheel(0, 1);
    await wheel(0, -1);
    await wheel(3, 0);
    await listener.detach();
    await wheel(0, 1);
    expect(active, [true, false]);
    expect(sent, [(0, 1), (0, -1), (1, 0)]);
  });

  test('fractional wheel events accumulate only within a session', () async {
    await listener.attach();
    await wheel(0, 0.25);
    expect(sent, isEmpty);
    await listener.detach();
    await listener.attach();
    await wheel(0, 0.25);
    expect(sent, isEmpty);
    await wheel(0, 0.25);
    expect(sent, [(0, 1)]);
    await listener.detach();
  });
}
