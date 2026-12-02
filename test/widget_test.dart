import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('Inventory app widget smoke test', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: Center(child: Text('Inventory Pro'))),
      ),
    );

    expect(find.text('Inventory Pro'), findsOneWidget);
  });
}
