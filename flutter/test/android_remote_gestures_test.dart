import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hbb/common/widgets/remote_input.dart';
import 'package:flutter_hbb/mobile/widgets/android_keyboard_shortcut.dart';
import 'package:flutter_hbb/mobile/widgets/android_remote_gestures.dart';
import 'package:flutter_hbb/mobile/widgets/android_sidebar.dart';
import 'package:flutter_hbb/models/input_model.dart';
import 'package:flutter_hbb/models/model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

class _Input extends Fake implements InputModel {
  final buttons = <(String, MouseButtons)>[];
  final wheel = <int>[];
  final rawMotion = <PointerEvent>[];
  final rawScroll = <PointerEvent>[];

  @override
  bool ctrl = false;

  @override
  bool get keyboardPerm => true;

  @override
  bool get isViewOnly => false;

  @override
  final relativeMouseMode = false.obs;

  @override
  Future<void> tapDown(MouseButtons button) async =>
      buttons.add(('down', button));

  @override
  Future<void> releaseMobileGestureButton(MouseButtons button) async =>
      buttons.add(('up', button));

  @override
  Future<void> scroll(int y) async => wheel.add(y);

  @override
  void onPointHoverImage(PointerHoverEvent event) => rawMotion.add(event);

  @override
  void onPointDownImage(PointerDownEvent event) {}

  @override
  void onPointMoveImage(PointerMoveEvent event) => rawMotion.add(event);

  @override
  void onPointUpImage(PointerUpEvent event) {}

  @override
  void onPointerSignalImage(PointerSignalEvent event) => rawScroll.add(event);

  @override
  void onPointerPanZoomStart(PointerPanZoomStartEvent event) =>
      rawScroll.add(event);

  @override
  void onPointerPanZoomUpdate(PointerPanZoomUpdateEvent event) =>
      rawScroll.add(event);

  @override
  void onPointerPanZoomEnd(PointerPanZoomEndEvent event) => rawScroll.add(event);

  @override
  void resetModifiers() => ctrl = false;
}

class _Cursor extends Fake implements CursorModel {
  final positions = <Offset>[];

  @override
  bool shouldBlock(double x, double y) => false;

  @override
  Future<bool> move(double x, double y) async {
    positions.add(Offset(x, y));
    return true;
  }

  @override
  Future<void> updatePan(
      Offset delta, Offset localPosition, bool touchMode) async {
    positions.add(localPosition);
  }
}

class _Canvas extends Fake implements CanvasModel {
  final zoom = <double>[];

  @override
  bool get locked => false;

  @override
  double scale = 0.5;

  @override
  double x = 0;

  @override
  double y = 0;

  @override
  double androidFitScale(Size viewport) => 0.5;

  @override
  void resetAndroidView(Size viewport) {
    scale = androidFitScale(viewport);
    x = 0;
    y = 0;
  }

  @override
  void updateScale(double v, Offset focalPoint) {
    zoom.add(v);
    scale *= v;
  }

  @override
  void panX(double dx) => x += dx;

  @override
  void panY(double dy) => y += dy;
}

class _FfiModel extends Fake implements FfiModel {
  @override
  final bool touchMode;

  @override
  bool get isPeerAndroid => false;

  @override
  late final virtualMouseMode = VirtualMouseMode(this);

  _FfiModel(this.touchMode);
}

class _Ffi extends Fake implements FFI {
  @override
  final _Input inputModel = _Input();
  @override
  final _Cursor cursorModel = _Cursor();
  @override
  final _Canvas canvasModel = _Canvas();
  @override
  final _FfiModel ffiModel;

  _Ffi(bool touchMode) : ffiModel = _FfiModel(touchMode);
}

Future<void> _mount(WidgetTester tester, _Ffi ffi) => tester.pumpWidget(
      MaterialApp(
        home: AndroidRemoteGestures(ffi: ffi, child: const SizedBox.expand()),
      ),
    );

void main() {
  for (final touchMode in [false, true]) {
    testWidgets('tap, long-press drag and two-finger tap (touch: $touchMode)',
        (tester) async {
      final ffi = _Ffi(touchMode);
      await _mount(tester, ffi);
      const point = Offset(100, 100);

      await tester.tapAt(point);
      await tester.pump();
      expect(ffi.inputModel.buttons, [
        ('down', MouseButtons.left),
        ('up', MouseButtons.left),
      ]);
      expect(ffi.cursorModel.positions, touchMode ? [point] : isEmpty);

      ffi.inputModel.buttons.clear();
      final drag = await tester.startGesture(point);
      await tester.pump(kLongPressTimeout);
      await drag.moveBy(const Offset(24, 0));
      expect(ffi.cursorModel.positions.last, point + const Offset(24, 0));
      await drag.cancel();
      expect(ffi.inputModel.buttons, [
        ('down', MouseButtons.left),
        ('up', MouseButtons.left),
      ]);

      ffi.inputModel.buttons.clear();
      final first = await tester.startGesture(point);
      final second = await tester.startGesture(const Offset(200, 100));
      await first.up();
      expect(ffi.inputModel.buttons, isEmpty);
      await second.up();
      await tester.pump();
      expect(ffi.inputModel.buttons, [
        ('down', MouseButtons.right),
        ('up', MouseButtons.right),
      ]);
    });
  }

  testWidgets('edge release ends a right drag and restores left tap',
      (tester) async {
    final ffi = _Ffi(true);
    await _mount(tester, ffi);
    const edgePoint = Offset(16, 100);
    await tester.tapAt(edgePoint);
    await tester.pump();
    expect(ffi.inputModel.buttons, isEmpty);

    final edge = await tester.startGesture(edgePoint);
    await tester.pump(const Duration(milliseconds: 250));
    final drag = await tester.startGesture(const Offset(160, 100));
    await tester.pump(kLongPressTimeout);
    await edge.cancel();
    expect(ffi.inputModel.buttons, [
      ('down', MouseButtons.right),
      ('up', MouseButtons.right),
    ]);
    await tester.tapAt(const Offset(160, 100));
    await drag.up();
    await tester.pump();
    expect(ffi.inputModel.buttons.skip(2), [
      ('down', MouseButtons.left),
      ('up', MouseButtons.left),
    ]);
  });

  testWidgets(
      'keyboard shortcut isolates its taps and preserves right-click hold',
      (tester) async {
    final ffi = _Ffi(true);
    final key = GlobalKey<AndroidRemoteGesturesState>();
    var keyboardVisible = false;
    await tester.pumpWidget(MaterialApp(
      home: StatefulBuilder(builder: (context, setState) {
        return Stack(
          fit: StackFit.expand,
          children: [
            AndroidRemoteGestures(
                key: key, ffi: ffi, child: const SizedBox.expand()),
            AndroidKeyboardShortcut(
              keyboardVisible: keyboardVisible,
              onEnter: null,
              onPointerDown: () => key.currentState?.cancelGesture(),
              onToggle: () =>
                  setState(() => keyboardVisible = !keyboardVisible),
            ),
          ],
        );
      }),
    ));

    final showIcon = find.byIcon(Icons.keyboard);
    final hideIcon = find.byIcon(Icons.keyboard_hide);
    await tester.tap(showIcon);
    await tester.pump();
    expect(hideIcon, findsOneWidget);
    await tester.tap(hideIcon);
    await tester.pump();
    expect(showIcon, findsOneWidget);

    final cancelled = await tester.startGesture(tester.getCenter(showIcon));
    await cancelled.moveTo(const Offset(16, 100));
    await cancelled.cancel();
    await tester.pump(kLongPressTimeout);
    expect(showIcon, findsOneWidget);
    expect(ffi.inputModel.buttons, isEmpty);
    expect(ffi.cursorModel.positions, isEmpty);

    final edge = await tester.startGesture(const Offset(16, 100));
    await tester.pump(const Duration(milliseconds: 250));
    await tester.tapAt(const Offset(160, 100));
    await tester.pump();
    await edge.up();
    expect(ffi.inputModel.buttons, [
      ('down', MouseButtons.right),
      ('up', MouseButtons.right),
    ]);
  });

  testWidgets('hiding the virtual mouse releases a drag and restores canvas taps',
      (tester) async {
    final ffi = _Ffi(true);
    ffi.ffiModel.virtualMouseMode.setShowVirtualMouse(true);
    await _mount(tester, ffi);
    final drag = await tester.startGesture(const Offset(160, 100));
    await tester.pump(kLongPressTimeout);
    ffi.inputModel.ctrl = true;
    ffi.ffiModel.virtualMouseMode.setShowVirtualMouse(false);
    await tester.pump();
    expect(ffi.inputModel.ctrl, isFalse);
    expect(ffi.inputModel.buttons, [
      ('down', MouseButtons.left),
      ('up', MouseButtons.left),
    ]);

    await tester.tapAt(const Offset(200, 100));
    await drag.up();
    await tester.pump();
    expect(ffi.inputModel.buttons.skip(2), [
      ('down', MouseButtons.left),
      ('up', MouseButtons.left),
    ]);
  });

  testWidgets('parallel travel scrolls and a pinch zooms, without clicks',
      (tester) async {
    final ffi = _Ffi(false);
    await _mount(tester, ffi);
    const left = Offset(130, 160);
    const right = Offset(230, 160);

    final first = await tester.startGesture(left);
    final second = await tester.startGesture(right);
    await first.moveBy(const Offset(0, 20));
    await second.moveBy(const Offset(0, 20));
    expect(ffi.inputModel.wheel, [1]);
    await first.moveBy(const Offset(0, 12));
    await second.moveBy(const Offset(0, 12));
    await first.up();
    await second.up();
    expect(ffi.inputModel.wheel, [1, 1]);
    expect(ffi.canvasModel.zoom, isEmpty);

    ffi.inputModel.wheel.clear();
    final inner = await tester.startGesture(left);
    final outer = await tester.startGesture(right);
    await inner.moveBy(const Offset(-24, 0));
    await outer.moveBy(const Offset(24, 0));
    await inner.up();
    await outer.up();
    expect(ffi.canvasModel.zoom.first, greaterThan(1.0));
    expect(ffi.inputModel.wheel, isEmpty);
    expect(ffi.inputModel.buttons, isEmpty);
  });

  testWidgets('external scrolling reaches raw input without synthetic motion',
      (tester) async {
    final ffi = _Ffi(true);
    await tester.pumpWidget(MaterialApp(
      home: RawPointerMouseRegion(
        inputModel: ffi.inputModel,
        ignoreSynthesizedMouseMotion: true,
        child: AndroidRemoteGestures(ffi: ffi, child: const SizedBox.expand()),
      ),
    ));
    const point = Offset(100, 100);
    const mouse = PointerDeviceKind.mouse;
    await tester.sendEventToBinding(
        const PointerHoverEvent(kind: mouse, position: point));
    await tester.sendEventToBinding(
        const PointerHoverEvent(kind: mouse, position: point, synthesized: true));
    await tester.sendEventToBinding(const PointerScrollEvent(
        kind: mouse, position: point, scrollDelta: Offset(0, 48)));
    await tester.sendEventToBinding(const PointerScrollEvent(
        kind: mouse, position: point, scrollDelta: Offset(0, -48)));

    const mousePointer = 17;
    final drag =
        await tester.startGesture(point, kind: mouse, pointer: mousePointer);
    await tester.pump(kLongPressTimeout);
    await drag.moveBy(const Offset(0, 20));
    await tester.sendEventToBinding(PointerMoveEvent(
        pointer: mousePointer,
        kind: mouse,
        position: point,
        synthesized: true));
    await drag.up();

    final trackpad =
        await tester.createGesture(kind: PointerDeviceKind.trackpad);
    await trackpad.panZoomStart(point);
    await trackpad.panZoomUpdate(point, pan: const Offset(0, 24));
    await trackpad.panZoomEnd();

    expect(
        ffi.inputModel.rawScroll
            .whereType<PointerScrollEvent>()
            .map((event) => event.scrollDelta.dy),
        [48, -48]);
    expect(
        ffi.inputModel.rawScroll
            .whereType<PointerPanZoomUpdateEvent>()
            .single
            .panDelta,
        const Offset(0, 24));
    expect(ffi.inputModel.rawMotion, [
      isA<PointerHoverEvent>(),
      isA<PointerMoveEvent>(),
    ]);
    expect(ffi.inputModel.buttons, isEmpty);
    expect(ffi.inputModel.wheel, isEmpty);
    expect(ffi.cursorModel.positions, isEmpty);
  });

  testWidgets('pinching near fit recenters and cannot zoom below fit',
      (tester) async {
    final ffi = _Ffi(false);
    final canvas = ffi.canvasModel
      ..scale = 0.65
      ..x = 40;
    await _mount(tester, ffi);

    final first = await tester.startGesture(const Offset(100, 160));
    final second = await tester.startGesture(const Offset(200, 160));
    await second.moveBy(const Offset(-20, 0));
    expect(canvas.scale, closeTo(0.52, 0.001));
    await second.up();
    await first.up();
    expect(canvas.scale, 0.5);
    expect(Offset(canvas.x, canvas.y), Offset.zero);

    final third = await tester.startGesture(const Offset(100, 160));
    final fourth = await tester.startGesture(const Offset(200, 160));
    await fourth.moveBy(const Offset(-30, 0));
    expect(canvas.scale, 0.5);
    await fourth.up();
    await third.up();
    expect(ffi.inputModel.buttons, isEmpty);
  });

  testWidgets('sidebar reset ends a drag without sending its tap remotely',
      (tester) async {
    final ffi = _Ffi(true);
    final canvas = ffi.canvasModel
      ..scale = 1.5
      ..x = 40;
    final key = GlobalKey<AndroidRemoteGesturesState>();
    await tester.pumpWidget(MaterialApp(
      home: Stack(
        fit: StackFit.expand,
        children: [
          AndroidRemoteGestures(
              key: key, ffi: ffi, child: const SizedBox.expand()),
          Align(
            alignment: Alignment.centerRight,
            child: AndroidSidebar(
              visible: true,
              zoomed: true,
              onPointerDown: () => key.currentState?.cancelGesture(),
              onReset: () => key.currentState?.resetView(),
              onPanel: () {},
              onScale: () {},
              onKeyboard: null,
              onShowDesktop: null,
              onWindows: null,
            ),
          ),
        ],
      ),
    ));

    await tester.tap(find.byIcon(Icons.chevron_right));
    await tester.pump();
    expect(find.text('Reset'), findsNothing);
    await tester.tap(find.byIcon(Icons.chevron_left));
    await tester.pump();

    final drag = await tester.startGesture(const Offset(160, 100));
    await tester.pump(kLongPressTimeout);
    await tester.tap(find.text('Reset'));
    await drag.up();
    await tester.pump();
    expect(canvas.scale, 0.5);
    expect(Offset(canvas.x, canvas.y), Offset.zero);
    expect(ffi.inputModel.buttons, [
      ('down', MouseButtons.left),
      ('up', MouseButtons.left),
    ]);
  });
}
