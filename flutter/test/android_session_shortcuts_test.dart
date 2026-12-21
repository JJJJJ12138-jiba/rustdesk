import 'package:flutter/material.dart';
import 'package:flutter_hbb/mobile/widgets/android_keyboard_shortcut.dart';
import 'package:flutter_hbb/mobile/widgets/android_scale_picker.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Scale picks an advertised mode and offers to restore',
      (tester) async {
    const original = Size(1920, 1080);
    const smaller = Size(1280, 720);
    Size current = original;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              current = await showAndroidScalePicker(context,
                      current: current,
                      original: original,
                      modes: {original, const Size(1600, 900), smaller}) ??
                  current;
            },
            child: const Text('Scale menu'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Scale menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('150%'));
    await tester.pumpAndSettle();
    expect(current, smaller);

    await tester.tap(find.text('Scale menu'));
    await tester.pumpAndSettle();
    expect(find.text('Current resolution 1280 × 720'), findsOneWidget);
    await tester.tap(find.text('100% (Restore)'));
    await tester.pumpAndSettle();
    expect(current, original);
  });

  testWidgets('Scale explains when the peer offers no resolution changes',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showAndroidScalePicker(context,
                current: null, original: null, modes: {}),
            child: const Text('Scale menu'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Scale menu'));
    await tester.pumpAndSettle();
    expect(
        find.text('Remote resolution changes are unavailable in this session.'),
        findsOneWidget);
    expect(find.byType(ListTile), findsNothing);
  });

  testWidgets('Enter consumes its touch and leaves the hold zone reachable',
      (tester) async {
    var canvasTouches = 0;
    var cancellations = 0;
    var enters = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Stack(
          fit: StackFit.expand,
          children: [
            Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (_) => canvasTouches++,
            ),
            AndroidKeyboardShortcut(
              keyboardVisible: false,
              onPointerDown: () => cancellations++,
              onToggle: () {},
              onEnter: () => enters++,
            ),
          ],
        ),
      ),
    ));
    await tester.tap(find.text('Enter'));
    expect(enters, 1);
    expect(cancellations, 1);
    expect(canvasTouches, 0);

    await tester.tapAt(const Offset(16, 80));
    expect(canvasTouches, 1);
  });
}
