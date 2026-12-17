// Bottom messages must go away by themselves, also the ones with a button
// ("Home deleted · Undo" stayed on screen forever).

import 'package:cleancruisers_app/widgets/ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  Future<void> show(WidgetTester t, {SnackBarAction? action}) async {
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () =>
                showMessage(context, 'Home deleted', action: action),
            child: const Text('go'),
          ),
        ),
      ),
    ));
    await t.tap(find.text('go'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
  }

  testWidgets('a message with Undo stays long enough, then goes away',
      (t) async {
    var undone = false;
    await show(t,
        action: SnackBarAction(label: 'Undo', onPressed: () => undone = true));
    expect(find.text('Home deleted'), findsOneWidget);
    await t.pump(const Duration(seconds: 4));
    expect(find.text('Undo'), findsOneWidget, reason: 'still there to tap');
    await t.pump(const Duration(seconds: 3));
    await t.pumpAndSettle();
    expect(find.text('Home deleted'), findsNothing);
    expect(undone, isFalse);
  });

  testWidgets('Undo still works while it shows', (t) async {
    var undone = false;
    await show(t,
        action: SnackBarAction(label: 'Undo', onPressed: () => undone = true));
    await t.tap(find.text('Undo'));
    await t.pumpAndSettle();
    expect(undone, isTrue);
    expect(find.text('Home deleted'), findsNothing);
  });

  testWidgets('a plain message goes away by itself', (t) async {
    await show(t);
    await t.pump(const Duration(seconds: 5));
    await t.pumpAndSettle();
    expect(find.text('Home deleted'), findsNothing);
  });
}
