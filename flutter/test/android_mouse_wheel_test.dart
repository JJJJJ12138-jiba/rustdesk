import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/mobile/widgets/android_mouse_wheel.dart';
import 'package:flutter_hbb/mobile/widgets/android_sidebar.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final messenger = binding.defaultBinaryMessenger;
  const channel = MethodChannel('com.rusttable.remote/mouse_wheel');

  Future<void> wheel(double dx, double dy, {bool synthesized = false}) async {
    await messenger.handlePlatformMessage(
        channel.name,
        channel.codec.encodeMethodCall(MethodCall('wheel', {
          'dx': dx,
          'dy': dy,
          if (synthesized) 'synthesized': true,
        })),
        null);
  }

  late List<(int, int)> sent;
  late List<bool> active;
  late List<bool> debug;
  late AndroidMouseWheel listener;

  setUp(() {
    sent = [];
    active = [];
    debug = [];
    listener = AndroidMouseWheel((x, y) async => sent.add((x, y)));
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'setDebug') {
        debug.add(call.arguments as bool);
      } else {
        expect(call.method, 'setActive');
        active.add(call.arguments as bool);
      }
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

  test('MatePad wheel packets preserve one and two downward notches', () async {
    await listener.attach();
    await wheel(0, -1, synthesized: true);
    await wheel(0, -2, synthesized: true);
    await listener.detach();
    expect(sent, [(0, -1), (0, -2)]);
  });

  testWidgets('input debug is opt-in, shows the latest events, and resets',
      (tester) async {
    const header = 'Input Debug (scroll wheel now)';
    var remoteTaps = 0;
    await listener.attach();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Stack(
          fit: StackFit.expand,
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => remoteTaps++,
            ),
            AndroidInputDebugOverlay(lines: listener.debugLines),
          ],
        ),
      ),
    ));
    expect(find.text(header), findsNothing);
    await listener.setDebug(true);
    for (var i = 0; i < 12; i++) {
      await messenger.handlePlatformMessage(
        channel.name,
        channel.codec.encodeMethodCall(MethodCall('debugEvent', 'G SCROLL $i')),
        null,
      );
    }
    await tester.pump();
    expect(find.text('G SCROLL 1'), findsNothing);
    expect(find.textContaining('G SCROLL'), findsNWidgets(10));
    expect(tester.getTopLeft(find.text('G SCROLL 11')).dy,
        greaterThan(tester.getTopLeft(find.text('G SCROLL 2')).dy));
    await tester.tap(find.text(header), warnIfMissed: false);
    expect(remoteTaps, 1);
    await listener.detach();
    await tester.pump();
    expect(find.text(header), findsNothing);
    expect(debug, [true, false]);
  });
}
