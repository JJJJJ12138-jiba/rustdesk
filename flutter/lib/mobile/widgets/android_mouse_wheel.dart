import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../models/wheel_notch_accumulator.dart';

class AndroidMouseWheel {
  static const _channel = MethodChannel('com.rusttable.remote/mouse_wheel');
  final Future<void> Function(int x, int y) _sendWheel;
  final _notches = WheelNotchAccumulator(maxNotches: 1);
  final debugLines = ValueNotifier<List<String>?>(null);

  AndroidMouseWheel(this._sendWheel);

  Future<void> attach() {
    _channel.setMethodCallHandler(_handle);
    return _channel.invokeMethod<void>('setActive', true);
  }

  Future<void> detach() {
    _channel.setMethodCallHandler(null);
    _notches.reset();
    if (debugLines.value != null) unawaited(setDebug(false));
    return _channel.invokeMethod<void>('setActive', false);
  }

  Future<void> setDebug(bool enabled) async {
    debugLines.value = enabled ? const [] : null;
    try {
      await _channel.invokeMethod<void>('setDebug', enabled);
    } catch (error) {
      debugPrint('Could not set Android input debug: $error');
    }
  }

  Future<void> _handle(MethodCall call) async {
    if (call.method == 'debugEvent') {
      final lines = debugLines.value;
      final line = call.arguments;
      if (lines != null && line is String) {
        debugLines.value = [...lines.skip(lines.length == 10 ? 1 : 0), line];
      }
      return;
    }
    if (call.method != 'wheel') throw MissingPluginException(call.method);
    final arguments = call.arguments;
    if (arguments is! Map) return;
    final dx = arguments['dx'];
    final dy = arguments['dy'];
    if (dx is! num || dy is! num || !dx.isFinite || !dy.isFinite) return;

    // Android's native axis signs already match the remote wheel protocol.
    final delta = Offset(dx.toDouble(), dy.toDouble());
    if (arguments['synthesized'] == true) {
      // The MatePad reports whole notches and may batch several into one move.
      final horizontal = delta.dx.abs() > delta.dy.abs();
      final count = (horizontal ? delta.dx : delta.dy).round();
      if (count != 0)
        await _sendWheel(horizontal ? count : 0, horizontal ? 0 : count);
      return;
    }
    final steps = _notches.add(delta, 1) ??
        (delta.dx.abs() > delta.dy.abs()
            ? (x: delta.dx.sign.toInt(), y: 0)
            : (x: 0, y: delta.dy.sign.toInt()));
    if (steps.x != 0 || steps.y != 0) await _sendWheel(steps.x, steps.y);
  }
}
