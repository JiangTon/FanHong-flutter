/// 导航栈行为：阅读页返回必须一步回到主界面（栈底），不能停在详情页。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fanhong/app/navigation.dart';

Future<void> boot(WidgetTester tester) async {
  await tester.pumpWidget(MaterialApp(
    navigatorKey: rootNavigatorKey,
    home: const Scaffold(body: Center(child: Text('SHELL'))),
  ));
  await tester.pumpAndSettle();
}

Future<void> pushMarker(String label) {
  return rootNavigatorKey.currentState!.push(
    MaterialPageRoute(builder: (_) => Scaffold(body: Center(child: Text(label)))),
  );
}

void main() {
  testWidgets('详情页 + 阅读页两层：popToShell 一步回主界面', (tester) async {
    await boot(tester);
    unawaited(pushMarker('DETAIL'));
    await tester.pumpAndSettle();
    unawaited(pushMarker('READER'));
    await tester.pumpAndSettle();
    expect(find.text('READER'), findsOneWidget);

    popToShell();
    await tester.pumpAndSettle();

    expect(find.text('SHELL'), findsOneWidget);
    expect(find.text('DETAIL'), findsNothing);
    expect(find.text('READER'), findsNothing);
    expect(rootNavigatorKey.currentState!.canPop(), isFalse);
  });

  testWidgets('只有阅读页一层：popToShell 等同普通返回', (tester) async {
    await boot(tester);
    unawaited(pushMarker('READER'));
    await tester.pumpAndSettle();

    popToShell();
    await tester.pumpAndSettle();

    expect(find.text('SHELL'), findsOneWidget);
    expect(find.text('READER'), findsNothing);
  });
}
