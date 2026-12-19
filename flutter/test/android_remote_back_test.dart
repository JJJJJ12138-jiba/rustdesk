import 'package:flutter/material.dart';
import 'package:flutter_hbb/mobile/pages/remote_page.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Android remote Back hides the keyboard before asking to close',
      (tester) async {
    final navigatorKey = GlobalKey<NavigatorState>();
    var closeRequests = 0;
    addTearDown(tester.view.resetViewInsets);

    await tester.pumpWidget(MaterialApp(
      navigatorKey: navigatorKey,
      home: const Scaffold(),
    ));
    navigatorKey.currentState!.push<void>(MaterialPageRoute<void>(
      builder: (_) => AndroidRemoteBackScope(
        isKeyboardVisible: () => false,
        onCloseRequested: () => closeRequests++,
        child: const Scaffold(body: Text('Remote session')),
      ),
    ));
    await tester.pumpAndSettle();

    tester.view.viewInsets = const FakeViewPadding(bottom: 200);
    await tester.pump();
    tester.testTextInput.log.clear();
    await tester.binding.handlePopRoute();
    expect(tester.testTextInput.log.map((call) => call.method),
        contains('TextInput.hide'));
    expect(closeRequests, 0);
    expect(find.text('Remote session'), findsOneWidget);

    tester.view.resetViewInsets();
    await tester.pump();
    await tester.binding.handlePopRoute();
    expect(closeRequests, 1);
    expect(find.text('Remote session'), findsOneWidget);
  });
}
