import 'package:flutter/material.dart';

Future<Size?> showAndroidScalePicker(
  BuildContext context, {
  required Size? current,
  required Size? original,
  required Set<Size> modes,
}) {
  final chinese = Localizations.localeOf(context).languageCode == 'zh';
  final presets = <int, Size>{};
  if (original != null && modes.length > 1) {
    for (final percent in [100, 125, 150, 175]) {
      final target = original * (100 / percent);
      double distance(Size mode) =>
          Offset(mode.width - target.width, mode.height - target.height)
              .distanceSquared;
      presets[percent] =
          modes.reduce((a, b) => distance(a) <= distance(b) ? a : b);
    }
  }
  String dimensions(Size size) =>
      '${size.width.toInt()} × ${size.height.toInt()}';

  return showDialog<Size>(
    context: context,
    builder: (context) => Theme(
      data: ThemeData.dark(),
      child: AlertDialog(
        backgroundColor: const Color(0xFF17202A),
        scrollable: true,
        title: Text(chinese ? '比例' : 'Scale'),
        content: SizedBox(
          width: 360,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(chinese
                  ? '远程显示分辨率预设。原版 RustDesk 1.5.5 不支持远程调整 Windows DPI。'
                  : 'Remote resolution presets. Stock RustDesk 1.5.5 does not expose Windows DPI controls.'),
              if (current != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(chinese
                      ? '当前分辨率 ${dimensions(current)}'
                      : 'Current resolution ${dimensions(current)}'),
                ),
              if (presets.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(chinese
                      ? '此会话无法更改远程分辨率。'
                      : 'Remote resolution changes are unavailable in this session.'),
                ),
              for (final entry in presets.entries)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text(entry.key == 100 && entry.value == original
                      ? (chinese ? '100%（恢复）' : '100% (Restore)')
                      : '${entry.key}%'),
                  trailing: Text(dimensions(entry.value)),
                  enabled: entry.value != current,
                  onTap: entry.value == current
                      ? null
                      : () => Navigator.of(context).pop(entry.value),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(chinese ? '关闭' : 'Close'),
          ),
        ],
      ),
    ),
  );
}
