import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hbb/mobile/widgets/android_cursor_speed_picker.dart';
import 'package:flutter_hbb/mobile/widgets/android_photo_upload.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('mouse speed preset updates the slider and applies on request',
      (tester) async {
    double? applied;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async {
            applied = await showAndroidCursorSpeedPicker(context, 1.0);
          },
          child: const Text('Speed'),
        ),
      ),
    ));
    await tester.tap(find.text('Speed'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, '0.6x'));
    await tester.pumpAndSettle();
    expect(tester.widget<Slider>(find.byType(Slider)).value, 0.6);
    expect(applied, isNull);
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    expect(applied, 0.6);
  });

  test('photo upload uses direct peer hosts and rejects RustDesk IDs', () {
    expect(androidPhotoTargetHost('192.168.1.6:21118'), '192.168.1.6');
    expect(androidPhotoTargetHost('100.65.48.36'), '100.65.48.36');
    expect(androidPhotoTargetHost('pc.example.ts.net'), 'pc.example.ts.net');
    expect(androidPhotoTargetHost('123456789'), isNull);
    expect(androidPhotoTargetHost('192.168.1.256'), isNull);
    expect(androidPhotoTargetHost('user@pc.example.ts.net'), isNull);
  });

  testWidgets('photo sends to the session host and reports clipboard success',
      (tester) async {
    const channel = MethodChannel('com.rusttable.remote/photo');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'captureAndUpload');
      expect(call.arguments, {'targetHost': '100.65.48.36'});
      return {'ok': true, 'clipboard': true, 'bytes': 1000, 'error': null};
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => chooseAndSendAndroidPhoto(context, '100.65.48.36'),
            child: const Text('Photo'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('Photo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Take photo'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Ctrl+V'), findsOneWidget);
  });

  for (final cancelled in [false, true]) {
    testWidgets(
        cancelled
            ? 'cancelling the gallery returns without a notification'
            : 'gallery reports both successful and failed uploads',
        (tester) async {
      const channel = MethodChannel('com.rusttable.remote/photo');
      final messenger = tester.binding.defaultBinaryMessenger;
      var pickerCalls = 0;
      messenger.setMockMethodCallHandler(channel, (call) async {
        pickerCalls++;
        expect(call.method, 'pickAndUpload');
        expect(call.arguments, {'targetHost': '100.65.48.36'});
        if (cancelled) return {'ok': false, 'cancelled': true};
        return {
          'ok': false,
          'uploaded': 2,
          'failed': 1,
          'total': 3,
          'clipboard': true,
          'error': 'invalid_photo',
        };
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () =>
                  chooseAndSendAndroidPhoto(context, '100.65.48.36'),
              child: const Text('Photo'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('Photo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choose from gallery'));
      await tester.pumpAndSettle();
      expect(pickerCalls, 1);
      if (cancelled) {
        expect(find.byType(SnackBar), findsNothing);
      } else {
        expect(
          find.text('Uploaded 2 images to the PC folder. 1 failed. '
              'Latest upload copied to the PC clipboard.'),
          findsOneWidget,
        );
      }
    });
  }
}
