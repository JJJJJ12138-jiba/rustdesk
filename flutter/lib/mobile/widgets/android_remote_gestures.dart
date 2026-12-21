import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../common/widgets/remote_input.dart';
import '../../models/input_model.dart';
import '../../models/model.dart';

enum _Gesture { single, pair, scroll, canvas, ignored }

class _Finger {
  _Finger(PointerDownEvent event)
      : start = event.localPosition,
        downAt = event.timeStamp,
        position = event.localPosition;

  final Offset start;
  final Duration downAt;
  Offset position;
}

/// Android's canvas gestures share a pointer sequence so a scroll or pinch
/// can never also be recognized as a tap or a long press.
class AndroidRemoteGestures extends StatefulWidget {
  const AndroidRemoteGestures({
    super.key,
    required this.ffi,
    required this.child,
    this.cursorSpeed = 1.0,
  });

  final FFI ffi;
  final Widget child;
  final double cursorSpeed;

  @override
  AndroidRemoteGesturesState createState() => AndroidRemoteGesturesState();
}

class AndroidRemoteGesturesState extends State<AndroidRemoteGestures>
    with WidgetsBindingObserver {
  static const _edgeZone = Rect.fromLTWH(0, 64, 32, 72);
  static const _edgeHold = Duration(milliseconds: 250);
  static const _tapTime = Duration(milliseconds: 300);
  static const _tapSlop = 8.0;
  static const _pixelsPerWheelStep = 16.0;
  static const _fitSnapRatio = 1.08;

  final _fingers = <int, _Finger>{};
  _Gesture _gesture = _Gesture.single;
  Timer? _hold;
  int? _edgePointer;
  bool _edgeActive = false;
  MouseButtons? _pressedButton;
  bool _singleMoved = false;
  bool _pairTap = false;
  bool _pinched = false;
  Duration _pairDownAt = Duration.zero;
  Offset _pairCenter = Offset.zero;
  Offset _lastCenter = Offset.zero;
  double _pairSpan = 1;
  double _lastSpan = 1;
  double _wheelRemainder = 0;
  int _tapGeneration = 0;
  late final VirtualMouseMode _virtualMouseMode;
  late bool _showVirtualMouse;

  FFI get _ffi => widget.ffi;
  InputModel get _input => _ffi.inputModel;
  bool get _touchMode => _ffi.ffiModel.touchMode;
  bool get _canSend => _input.keyboardPerm && !_input.isViewOnly;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _virtualMouseMode = _ffi.ffiModel.virtualMouseMode;
    _showVirtualMouse = _virtualMouseMode.showVirtualMouse;
    _virtualMouseMode.addListener(_onVirtualMouseModeChanged);
  }

  void _onVirtualMouseModeChanged() {
    final show = _virtualMouseMode.showVirtualMouse;
    if (_showVirtualMouse == show) return;
    _showVirtualMouse = show;
    setState(_reset);
    _input.resetModifiers();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      _reset();
      setState(() {});
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _virtualMouseMode.removeListener(_onVirtualMouseModeChanged);
    _reset();
    super.dispose();
  }

  void _reset() {
    _hold?.cancel();
    _hold = null;
    _fingers.clear();
    _edgePointer = null;
    _edgeActive = false;
    _gesture = _Gesture.single;
    _singleMoved = false;
    _pairTap = false;
    _pinched = false;
    _wheelRemainder = 0;
    _tapGeneration++;
    _releaseButton();
  }

  void cancelGesture() => setState(_reset);

  void resetView() {
    cancelGesture();
    final viewport = context.size;
    if (viewport != null) _ffi.canvasModel.resetAndroidView(viewport);
  }

  void _releaseButton() {
    final button = _pressedButton;
    _pressedButton = null;
    if (button != null) unawaited(_input.releaseMobileGestureButton(button));
  }

  MouseButtons get _primaryButton =>
      _edgeActive ? MouseButtons.right : MouseButtons.left;

  void _onDown(PointerDownEvent event) {
    if (event.kind != PointerDeviceKind.touch &&
        event.kind != PointerDeviceKind.stylus &&
        event.kind != PointerDeviceKind.invertedStylus) {
      return;
    }
    final point = event.localPosition;
    if (_ffi.cursorModel.shouldBlock(point.dx, point.dy)) return;
    if (event.kind == PointerDeviceKind.touch && _edgeZone.contains(point)) {
      if (_edgePointer != null || !_canSend) return;
      _reset();
      _input.resetModifiers();
      _edgePointer = event.pointer;
      _hold = Timer(_edgeHold, () {
        if (_canSend) setState(() => _edgeActive = true);
      });
      return;
    }
    if (_edgePointer != null && !_edgeActive) return;

    final finger = _Finger(event);
    _fingers[event.pointer] = finger;
    _hold?.cancel();
    switch (_fingers.length) {
      case 1:
        _gesture = _Gesture.single;
        _singleMoved = false;
        _hold = Timer(kLongPressTimeout, () {
          if (!_canSend || isSpecialHoldDragActive) return;
          _singleMoved = true;
          unawaited(_startDrag(event.pointer, finger));
        });
        break;
      case 2:
        _releaseButton();
        // A replacement finger must wait until the previous pair lifts.
        if (_edgePointer != null || _gesture != _Gesture.single) {
          _gesture = _Gesture.ignored;
          break;
        }
        _gesture = _Gesture.pair;
        _pinched = false;
        _pairTap = !_singleMoved;
        final first = _fingers.values.first;
        _pairDownAt = first.downAt;
        _pairCenter = _lastCenter = (first.position + point) / 2;
        _pairSpan = _lastSpan = math.max(1.0, (first.position - point).distance);
        _wheelRemainder = 0;
        break;
      default:
        _gesture = _Gesture.ignored;
        _releaseButton();
    }
  }

  Future<void> _startDrag(int pointer, _Finger finger) async {
    if (!_canSend) return;
    final point = finger.position;
    if (_touchMode && !await _ffi.cursorModel.move(point.dx, point.dy)) {
      return;
    }
    // The pointer can end, become part of a pair, or lose its modifier
    // while the absolute cursor move is in flight.
    if (!mounted ||
        _gesture != _Gesture.single ||
        _fingers[pointer] != finger ||
        !_canSend) {
      return;
    }
    final button = _primaryButton;
    _pressedButton = button;
    await _input.tapDown(button);
  }

  Future<void> _tap(Offset point, MouseButtons button) async {
    if (!_canSend || isSpecialHoldDragActive) return;
    final cursor = _ffi.cursorModel;
    if (cursor.shouldBlock(point.dx, point.dy)) return;
    final generation = _tapGeneration;
    if (_touchMode && !await cursor.move(point.dx, point.dy)) return;
    if (!mounted || generation != _tapGeneration || !_canSend) return;
    try {
      await _input.tapDown(button);
    } finally {
      await _input.releaseMobileGestureButton(button);
    }
  }

  void _onMove(PointerMoveEvent event) {
    if (event.pointer == _edgePointer && !_edgeActive &&
        !_edgeZone.contains(event.localPosition)) {
      _reset();
      return;
    }
    final finger = _fingers[event.pointer];
    if (finger == null) return;
    finger.position = event.localPosition;
    final outsideSlop = (finger.position - finger.start).distance > _tapSlop;
    if (_gesture == _Gesture.single) {
      if (outsideSlop) {
        _hold?.cancel();
        _singleMoved = true;
      }
      if (!_singleMoved && !isSpecialHoldDragActive) return;
      final delta =
          _touchMode ? event.localDelta : event.localDelta * widget.cursorSpeed;
      if (_input.relativeMouseMode.value) {
        unawaited(_input.sendMobileRelativeMouseMove(delta.dx, delta.dy));
      } else if (_pressedButton != null || !_touchMode) {
        _ffi.cursorModel.updatePan(
            isSpecialHoldDragActive ? delta * 2 : delta,
            finger.position,
            _touchMode);
      }
      return;
    }

    if (outsideSlop) _pairTap = false;
    if (_fingers.length == 2 && _gesture != _Gesture.ignored) _updatePair();
  }

  void _updatePair() {
    final first = _fingers.values.first;
    final second = _fingers.values.last;
    final center = (first.position + second.position) / 2;
    final span = math.max(1.0, (first.position - second.position).distance);
    final canvas = _ffi.canvasModel;
    final viewport = context.size;
    if (viewport == null || viewport.isEmpty) return;
    final fit = canvas.androidFitScale(viewport);
    final pinch =
        (span - _pairSpan).abs() >= math.max(12.0, _pairSpan * 0.06);

    if (_gesture == _Gesture.pair) {
      final travel = center - _pairCenter;
      final firstDelta = first.position - first.start;
      final secondDelta = second.position - second.start;
      final vertical = travel.dy.abs() >= 12 &&
          travel.dy.abs() > travel.dx.abs() * 1.5 &&
          firstDelta.dy * secondDelta.dy > 0;
      final zoomed = canvas.scale > fit;
      final horizontalPan = zoomed &&
          travel.dx.abs() >= 12 &&
          travel.dx.abs() >= travel.dy.abs();
      if (pinch || horizontalPan) {
        _gesture = _Gesture.canvas;
      } else if (vertical) {
        _gesture = _Gesture.scroll;
      } else {
        return;
      }
      _pairTap = false;
    }

    final delta = center - _lastCenter;
    if (_gesture == _Gesture.scroll && _canSend) {
      _wheelRemainder += delta.dy / _pixelsPerWheelStep;
      final steps = _wheelRemainder.truncate();
      if (steps != 0) {
        _wheelRemainder -= steps;
        unawaited(_input.scroll(steps));
      }
    } else if (_gesture == _Gesture.canvas && !canvas.locked) {
      _pinched = _pinched || pinch;
      final ratio = span / _lastSpan;
      final nextScale = canvas.scale * ratio;
      if (nextScale > fit) {
        canvas.updateScale(ratio, _lastCenter);
      }
      if (nextScale <= fit || canvas.scale <= fit) {
        canvas.resetAndroidView(viewport);
      } else {
        canvas.panX(delta.dx);
        canvas.panY(delta.dy);
      }
    }
    _lastCenter = center;
    _lastSpan = span;
  }

  void _onEnd(PointerEvent event, {required bool cancelled}) {
    if (event.pointer == _edgePointer) {
      setState(_reset);
      return;
    }

    final finger = _fingers.remove(event.pointer);
    if (finger == null) return;
    _hold?.cancel();

    if (cancelled) {
      setState(_reset);
      return;
    }
    final point = event.localPosition;
    final quick = event.timeStamp - finger.downAt <= _tapTime &&
        (point - finger.start).distance <= _tapSlop;
    if (_gesture == _Gesture.single) {
      if (_pressedButton != null) {
        _releaseButton();
      } else if (!_singleMoved && quick) {
        unawaited(_tap(point, _primaryButton));
      }
    } else if (_gesture == _Gesture.pair) {
      _pairTap = _pairTap && quick && event.timeStamp - _pairDownAt <= _tapTime;
      if (_pairTap && _fingers.isEmpty) {
        unawaited(_tap(_pairCenter, MouseButtons.right));
      }
    } else if (_gesture == _Gesture.canvas && _pinched) {
      final canvas = _ffi.canvasModel;
      final viewport = context.size;
      if (!canvas.locked &&
          viewport != null &&
          canvas.scale <= canvas.androidFitScale(viewport) * _fitSnapRatio) {
        resetView();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final active = _edgeActive;
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _onDown,
      onPointerMove: _onMove,
      onPointerUp: (event) => _onEnd(event, cancelled: false),
      onPointerCancel: (event) => _onEnd(event, cancelled: true),
      child: Stack(
        fit: StackFit.expand,
        children: [
          widget.child,
          Positioned.fromRect(
            rect: _edgeZone,
            child: IgnorePointer(
              child: Semantics(
                label: 'Hold for right-click',
                value: active ? 'Right-click active' : null,
                child: Center(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: active ? Colors.blue.shade700 : Colors.black38,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 3, vertical: 8),
                      child: Icon(Icons.drag_indicator,
                          size: 16, color: Colors.white70),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
