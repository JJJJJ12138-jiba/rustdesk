import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

class AndroidSidebar extends StatefulWidget {
  const AndroidSidebar({
    super.key,
    required this.visible,
    required this.zoomed,
    required this.onPointerDown,
    required this.onPanel,
    required this.onScale,
    required this.onKeyboard,
    required this.onShowDesktop,
    required this.onReset,
    required this.onWindows,
    this.keysVisible = false,
    this.onToggleKeys,
    this.onCursorSpeed,
    this.onPhoto,
    this.inputDebugEnabled = false,
    this.onToggleInputDebug,
  });

  final bool visible;
  final bool zoomed;
  final VoidCallback onPointerDown;
  final VoidCallback onPanel;
  final VoidCallback onScale;
  final VoidCallback? onKeyboard;
  final VoidCallback? onShowDesktop;
  final VoidCallback onReset;
  final VoidCallback? onWindows;
  final bool keysVisible;
  final VoidCallback? onToggleKeys;
  final VoidCallback? onCursorSpeed;
  final VoidCallback? onPhoto;
  final bool inputDebugEnabled;
  final VoidCallback? onToggleInputDebug;

  @override
  State<AndroidSidebar> createState() => _AndroidSidebarState();
}

class _AndroidSidebarState extends State<AndroidSidebar> {
  bool _expanded = true;

  @override
  Widget build(BuildContext context) {
    if (!widget.visible) return const SizedBox.shrink();
    final chinese = Localizations.localeOf(context).languageCode == 'zh';
    final toggleLabel = _expanded
        ? (chinese ? '收起侧栏' : 'Collapse sidebar')
        : (chinese ? '展开侧栏' : 'Expand sidebar');
    final toggle = Tooltip(
      message: toggleLabel,
      child: InkWell(
        onTap: () => setState(() => _expanded = !_expanded),
        child: SizedBox(
          width: _expanded ? 60 : 30,
          height: 44,
          child: Icon(
            _expanded ? Icons.chevron_right : Icons.chevron_left,
            color: Colors.white70,
            size: 20,
          ),
        ),
      ),
    );
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (_) => widget.onPointerDown(),
      child: Material(
        color: const Color(0xDB17202A),
        borderRadius: const BorderRadius.horizontal(left: Radius.circular(12)),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            toggle,
            if (_expanded)
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      if (widget.onToggleKeys != null)
                        _button(Icons.keyboard_command_key,
                            chinese ? '快捷键' : 'Keys', widget.onToggleKeys,
                            highlighted: widget.keysVisible),
                      _button(Icons.tune, chinese ? '面板' : 'Panel',
                          widget.onPanel),
                      _button(Icons.aspect_ratio, chinese ? '比例' : 'Scale',
                          widget.onScale),
                      if (widget.onCursorSpeed != null)
                        _button(Icons.speed, chinese ? '速度' : 'Speed',
                            widget.onCursorSpeed),
                      if (widget.onPhoto != null)
                        _button(Icons.photo_camera_outlined,
                            chinese ? '拍照' : 'Photo', widget.onPhoto),
                      if (widget.onToggleInputDebug != null)
                        _button(Icons.bug_report_outlined,
                            chinese ? '调试' : 'Debug', widget.onToggleInputDebug,
                            highlighted: widget.inputDebugEnabled),
                      _button(Icons.keyboard_outlined,
                          chinese ? '键盘' : 'Keyboard', widget.onKeyboard),
                      _button(Icons.desktop_windows_outlined,
                          chinese ? '显示桌面' : 'Desktop', widget.onShowDesktop,
                          tooltip: chinese ? '显示桌面' : 'Show desktop'),
                      _button(Icons.fit_screen, chinese ? '复位' : 'Reset',
                          widget.onReset,
                          tooltip: chinese ? '复位' : 'Reset view',
                          highlighted: widget.zoomed),
                      _button(Icons.view_carousel_outlined,
                          chinese ? '窗口' : 'Windows', widget.onWindows,
                          tooltip: chinese ? '窗口' : 'All windows'),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _button(IconData icon, String label, VoidCallback? onTap,
      {String? tooltip, bool highlighted = false}) {
    final color = highlighted
        ? const Color(0xFF9DCCFF)
        : onTap == null
            ? Colors.white38
            : Colors.white;
    return Tooltip(
      message: tooltip ?? label,
      child: Ink(
        color: highlighted ? const Color(0x263E94FF) : null,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            width: 60,
            height: 44,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 19, color: color),
                const SizedBox(height: 2),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(label,
                        style: TextStyle(fontSize: 10, color: color)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class AndroidInputDebugOverlay extends StatelessWidget {
  const AndroidInputDebugOverlay({super.key, required this.lines});

  final ValueListenable<List<String>?> lines;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<String>?>(
      valueListenable: lines,
      builder: (context, lines, child) {
        if (lines == null) return const SizedBox.shrink();
        return IgnorePointer(
          child: SafeArea(
            child: Align(
              alignment: Alignment.topCenter,
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.topCenter,
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: const Color(0xCC101010),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: DefaultTextStyle(
                      style: const TextStyle(
                        color: Colors.white,
                        fontFamily: 'monospace',
                        fontSize: 11,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Input Debug (scroll wheel now)'),
                          for (final line in lines) Text(line),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
