import 'package:go_router/go_router.dart';

import 'package:campus_repair/core/auth_state.dart';
import 'package:campus_repair/features/auth/login_page.dart';
import 'package:campus_repair/features/admin/admin_order_page.dart';
import 'package:campus_repair/features/admin/admin_shell.dart';
import 'package:campus_repair/features/reporter/new_report_page.dart';
import 'package:campus_repair/features/reporter/reporter_order_page.dart';
import 'package:campus_repair/features/reporter/reporter_shell.dart';
import 'package:campus_repair/features/worker/worker_order_page.dart';
import 'package:campus_repair/features/worker/worker_shell.dart';

String homeFor(String role) => switch (role) {
      'worker' => '/worker',
      'admin' => '/admin',
      _ => '/reporter',
    };

// 未登录一律回登录页；已登录只能停留在自己角色的页面下，越权访问会被送回自己的首页
GoRouter buildRouter(AuthState auth) {
  return GoRouter(
    initialLocation: '/login',
    refreshListenable: auth,
    redirect: (context, state) {
      final user = auth.user;
      final path = state.matchedLocation;
      if (user == null) return path == '/login' ? null : '/login';
      final home = homeFor(user.role);
      return path.startsWith(home) ? null : home;
    },
    routes: [
      GoRoute(path: '/login', builder: (context, state) => const LoginPage()),
      GoRoute(
        path: '/reporter',
        builder: (context, state) => const ReporterShell(),
        routes: [
          GoRoute(path: 'new', builder: (context, state) => const NewReportPage()),
          GoRoute(
            path: 'order/:id',
            builder: (context, state) => ReporterOrderPage(orderId: int.tryParse(state.pathParameters['id'] ?? '') ?? 0),
          ),
        ],
      ),
      GoRoute(
        path: '/worker',
        builder: (context, state) => const WorkerShell(),
        routes: [
          GoRoute(
            path: 'order/:id',
            builder: (context, state) => WorkerOrderPage(orderId: int.tryParse(state.pathParameters['id'] ?? '') ?? 0),
          ),
        ],
      ),
      GoRoute(
        path: '/admin',
        builder: (context, state) => const AdminShell(),
        routes: [
          GoRoute(
            path: 'order/:id',
            builder: (context, state) => AdminOrderPage(orderId: int.tryParse(state.pathParameters['id'] ?? '') ?? 0),
          ),
        ],
      ),
    ],
  );
}
