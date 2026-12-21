import 'package:flutter/material.dart';
import 'package:flutter_hbb/mobile/widgets/android_keyboard_shortcut.dart';
import 'package:flutter_hbb/mobile/widgets/android_scale_picker.dart';
import 'package:flutter_hbb/mobile/widgets/android_shortcut_keys.dart';
import 'package:flutter_hbb/mobile/widgets/android_sidebar.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Sidebar toggles Keys and the IME hides them temporarily',
      (tester) async {
    var visible = true;
    var keyboardVisible = false;
    late StateSetter rebuild;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: StatefulBuilder(builder: (context, setState) {
          rebuild = setState;
          return Stack(
            fit: StackFit.expand,
            children: [
              Align(
                alignment: Alignment.centerRight,
                child: AndroidSidebar(
                  visible: !keyboardVisible,
                  zoomed: false,
                  onPointerDown: () {},
                  onPanel: () {},
                  onScale: () {},
                  onKeyboard: null,
                  onShowDesktop: null,
                  onReset: () {},
                  onWindows: null,
                  keysVisible: visible,
                  onToggleKeys: () => setState(() => visible = !visible),
                ),
              ),
              AndroidShortcutKeys(
                visible: visible,
                keyboardVisible: keyboardVisible,
                isMac: false,
                onPointerDown: () {},
                onKey: (_) {},
                onModifiedKey: (_) {},
                onPaste: () {},
              ),
            ],
          );
        }),
      ),
    ));

    expect(find.text('Ctrl+C'), findsOneWidget);
    await tester.tap(find.text('Keys'));
    await tester.pumpAndSettle();
    expect(find.text('Esc'), findsNothing);
    await tester.tap(find.text('Keys'));
    await tester.pumpAndSettle();
    expect(find.text('Esc'), findsOneWidget);

    rebuild(() => keyboardVisible = true);
    await tester.pumpAndSettle();
    expect(find.text('Esc'), findsNothing);
    rebuild(() => keyboardVisible = false);
    await tester.pumpAndSettle();
    expect(find.text('Esc'), findsOneWidget);
  });

  testWidgets('Shortcut taps dispatch keys and stay off the remote canvas',
      (tester) async {
    var canvasTouches = 0;
    var cancellations = 0;
    final sent = <String>[];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Stack(
          fit: StackFit.expand,
          children: [
            Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (_) => canvasTouches++,
            ),
            AndroidShortcutKeys(
              visible: true,
              keyboardVisible: false,
              isMac: true,
              onPointerDown: () => cancellations++,
              onKey: sent.add,
              onModifiedKey: (key) => sent.add('Cmd+$key'),
              onPaste: () => sent.add('Paste'),
            ),
          ],
        ),
      ),
    ));
    for (final label in [
      'Esc',
      'Tab',
      'Cmd+C',
      'Cmd+V',
      'Cmd+Z',
      'Cmd+A',
      '⌫'
    ]) {
      await tester.tap(find.text(label));
    }
    expect(sent, [
      'VK_ESCAPE',
      'VK_TAB',
      'Cmd+VK_C',
      'Paste',
      'Cmd+VK_Z',
      'Cmd+VK_A',
      'VK_BACK',
    ]);
    expect(cancellations, 7);
    expect(canvasTouches, 0);

    await tester.tapAt(const Offset(16, 80));
    expect(canvasTouches, 1);

    await tester.binding.setSurfaceSize(const Size(360, 600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpAndSettle();
    final scroll = find.byType(SingleChildScrollView);
    final drag = await tester.startGesture(tester.getCenter(scroll));
    await drag.moveBy(const Offset(-30, 0));
    await drag.moveBy(const Offset(-300, 0));
    await drag.up();
    await tester.pumpAndSettle();
    expect(sent, hasLength(7));
    expect(cancellations, 8);
    expect(canvasTouches, 1);
    await tester.tap(find.text('⌫'));
    expect(sent, hasLength(8));
    expect(sent.last, 'VK_BACK');
    expect(canvasTouches, 1);
  });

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
