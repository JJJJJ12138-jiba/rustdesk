import 'package:flutter/material.dart';

class AndroidKeyboardShortcut extends StatelessWidget {
  const AndroidKeyboardShortcut({
    super.key,
    required this.keyboardVisible,
    required this.onPointerDown,
    required this.onToggle,
    required this.onEnter,
  });

  final bool keyboardVisible;
  final VoidCallback onPointerDown;
  final VoidCallback onToggle;
  final VoidCallback? onEnter;

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    final chinese = Localizations.localeOf(context).languageCode == 'zh';
    final label = keyboardVisible
        ? (chinese ? '隐藏键盘' : 'Hide keyboard')
        : (chinese ? '显示键盘' : 'Show keyboard');
    final enter = onEnter;
    // The canvas's right-click hold zone starts 64 dp below its top edge.
    return Positioned(
      top: padding.top + 8,
      left: padding.left,
      child: Row(
        children: [
          _button(
            label,
            onToggle,
            Icon(
              keyboardVisible ? Icons.keyboard_hide : Icons.keyboard,
              size: 20,
              color: Colors.white,
            ),
          ),
          if (enter != null) ...[
            const SizedBox(width: 4),
            _button(
              chinese ? '回车' : 'Enter',
              enter,
              Text(
                chinese ? '回车' : 'Enter',
                style: const TextStyle(color: Colors.white, fontSize: 12),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _button(String label, VoidCallback onTap, Widget child) => Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (_) => onPointerDown(),
        child: Tooltip(
          message: label,
          child: Material(
            color: Colors.black54,
            borderRadius: BorderRadius.circular(12),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              canRequestFocus: false,
              onTap: onTap,
              child: SizedBox(
                width: 40,
                height: 44,
                child: Center(child: child),
              ),
            ),
          ),
        ),
      );
}
