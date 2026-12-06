import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:campus_repair/core/auth_state.dart';
import 'package:campus_repair/main.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('未登录时显示登录页，点演示账号会填入账号，可切换到注册', (tester) async {
    await tester.pumpWidget(CampusRepairApp(auth: AuthState()));
    await tester.pumpAndSettle();

    expect(find.text('登录后按角色进入对应界面'), findsOneWidget);
    expect(find.text('姓名'), findsNothing);

    await tester.tap(find.text('管理员'));
    await tester.pump();
    expect(find.text('admin'), findsOneWidget);

    await tester.tap(find.text('没有账号？注册'));
    await tester.pumpAndSettle();
    expect(find.text('姓名'), findsWidgets);
    expect(find.text('注册并登录'), findsOneWidget);
  });
}
