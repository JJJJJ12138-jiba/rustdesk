import 'package:flutter/material.dart';

class AndroidShortcutKeys extends StatelessWidget {
  const AndroidShortcutKeys({
    super.key,
    required this.visible,
    required this.keyboardVisible,
    required this.isMac,
    required this.onPointerDown,
    required this.onKey,
    required this.onModifiedKey,
    required this.onPaste,
  });

  final bool visible;
  final bool keyboardVisible;
  final bool isMac;
  final VoidCallback onPointerDown;
  final ValueChanged<String> onKey;
  final ValueChanged<String> onModifiedKey;
  final VoidCallback onPaste;

  @override
  Widget build(BuildContext context) {
    if (!visible || keyboardVisible) return const SizedBox.shrink();
    final modifier = isMac ? 'Cmd' : 'Ctrl';
    return SafeArea(
      // Reserve the edge controls and the floating action button on either side.
      child: Padding(
        padding: const EdgeInsets.fromLTRB(68, 0, 68, 8),
        child: Align(
          alignment: Alignment.bottomCenter,
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (_) => onPointerDown(),
            child: Material(
              color: const Color(0xDB17202A),
              borderRadius: BorderRadius.circular(12),
              clipBehavior: Clip.antiAlias,
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.all(4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _key('Esc', () => onKey('VK_ESCAPE')),
                    _key('Tab', () => onKey('VK_TAB')),
                    _key('$modifier+C', () => onModifiedKey('VK_C')),
                    _key('$modifier+V', onPaste),
                    _key('$modifier+Z', () => onModifiedKey('VK_Z')),
                    _key('$modifier+A', () => onModifiedKey('VK_A')),
                    Tooltip(
                      message: 'Backspace',
                      child: _key('⌫', () => onKey('VK_BACK')),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _key(String label, VoidCallback onPressed) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: TextButton(
          style: TextButton.styleFrom(
            foregroundColor: Colors.white,
            backgroundColor: const Color(0x1FFFFFFF),
            minimumSize: const Size(36, 38),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
              side: const BorderSide(color: Colors.white24),
            ),
            textStyle: const TextStyle(fontSize: 12),
          ),
          onPressed: onPressed,
          child: Text(label),
        ),
      );
}
