import 'package:flutter/material.dart';

const androidCursorSpeedOption = 'android-cursor-speed';
const _minSpeed = 0.4;
const _maxSpeed = 2.5;

double readAndroidCursorSpeed(String value) {
  final speed = double.tryParse(value);
  if (speed == null || !speed.isFinite) return 1.0;
  return (speed.clamp(_minSpeed, _maxSpeed) * 10).round() / 10;
}

Future<double?> showAndroidCursorSpeedPicker(
    BuildContext context, double speed) {
  final chinese = Localizations.localeOf(context).languageCode == 'zh';
  String label(double value) => '${value.toStringAsFixed(1)}x';

  return showDialog<double>(
    context: context,
    builder: (context) => Theme(
      data: ThemeData.dark(),
      child: StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          backgroundColor: const Color(0xFF17202A),
          scrollable: true,
          title: Text(chinese ? '鼠标速度' : 'Mouse speed'),
          content: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(label(speed),
                    style: Theme.of(context).textTheme.headlineSmall),
                Slider(
                  value: speed,
                  min: _minSpeed,
                  max: _maxSpeed,
                  divisions: 21,
                  label: label(speed),
                  onChanged: (value) =>
                      setState(() => speed = (value * 10).round() / 10),
                ),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final preset in [0.6, 1.0, 1.5, 2.0])
                      ChoiceChip(
                        label: Text(label(preset)),
                        selected: speed == preset,
                        onSelected: (_) => setState(() => speed = preset),
                      ),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(chinese ? '取消' : 'Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(speed),
              child: Text(chinese ? '应用' : 'Apply'),
            ),
          ],
        ),
      ),
    ),
  );
}
