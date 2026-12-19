import 'package:flutter/material.dart';

class AndroidKeyboardShortcut extends StatelessWidget {
  const AndroidKeyboardShortcut({
    super.key,
    required this.keyboardVisible,
    required this.onPointerDown,
    required this.onToggle,
  });

  final bool keyboardVisible;
  final VoidCallback onPointerDown;
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final padding = MediaQuery.paddingOf(context);
    final chinese = Localizations.localeOf(context).languageCode == 'zh';
    final label = keyboardVisible
        ? (chinese ? '隐藏键盘' : 'Hide keyboard')
        : (chinese ? '显示键盘' : 'Show keyboard');
    // The canvas's right-click hold zone starts 64 dp below its top edge.
    return Positioned(
      top: padding.top + 8,
      left: padding.left,
      child: Listener(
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
              onTap: onToggle,
              child: SizedBox(
                width: 40,
                height: 44,
                child: Icon(
                  keyboardVisible ? Icons.keyboard_hide : Icons.keyboard,
                  size: 20,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
