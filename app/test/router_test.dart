import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

import 'package:campus_repair/core/auth_state.dart';
import 'package:campus_repair/core/router.dart';

void main() {
  test('homeFor 按角色返回首页路径，未知角色按报修人处理', () {
    expect(homeFor('reporter'), '/reporter');
    expect(homeFor('worker'), '/worker');
    expect(homeFor('admin'), '/admin');
    expect(homeFor('unknown'), '/reporter');
  });

  testWidgets('未登录访问任何角色页面都会被送回登录页', (tester) async {
    final auth = AuthState();
    final router = buildRouter(auth);
    addTearDown(router.dispose);

    await tester.pumpWidget(
      ChangeNotifierProvider<AuthState>.value(
        value: auth,
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('登录后按角色进入对应界面'), findsOneWidget);

    for (final path in ['/admin', '/worker/order/1', '/reporter/new', '/admin/order/3']) {
      router.go(path);
      await tester.pumpAndSettle();
      expect(find.text('登录后按角色进入对应界面'), findsOneWidget, reason: '$path 应该回到登录页');
    }
  });
}
