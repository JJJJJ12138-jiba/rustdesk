import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_hbb/mobile/widgets/android_remote_gestures.dart';
import 'package:flutter_hbb/models/input_model.dart';
import 'package:flutter_hbb/models/model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';

class _Input extends Fake implements InputModel {
  final buttons = <(String, MouseButtons)>[];
  final wheel = <int>[];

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
  double get scale => 1;

  @override
  void updateScale(double v, Offset focalPoint) => zoom.add(v);
}

class _Image extends Fake implements ImageModel {
  @override
  double get minScale => 1;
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
  final inputModel = _Input();
  @override
  final cursorModel = _Cursor();
  @override
  final canvasModel = _Canvas();
  @override
  final imageModel = _Image();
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
}
