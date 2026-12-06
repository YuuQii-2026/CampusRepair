import 'package:flutter/material.dart';

import 'package:campus_repair/core/repository.dart';
import 'package:campus_repair/features/admin/admin_orders_page.dart';
import 'package:campus_repair/features/admin/dashboard_page.dart';
import 'package:campus_repair/features/admin/workers_page.dart';
import 'package:campus_repair/shared/notifications_page.dart';

// 管理员主界面：看板 / 工单 / 人员 / 消息 四个标签
class AdminShell extends StatefulWidget {
  const AdminShell({super.key});

  @override
  State<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends State<AdminShell> {
  int _index = 0;
  int _unread = 0;

  @override
  void initState() {
    super.initState();
    _refreshUnread();
  }

  Future<void> _refreshUnread() async {
    final repo = context.repo;
    try {
      final result = await repo.notifications();
      if (mounted) setState(() => _unread = result.unread);
    } catch (_) {
      // 红点拿不到不影响使用
    }
  }

  @override
  Widget build(BuildContext context) {
    final body = switch (_index) {
      0 => const DashboardPage(),
      1 => const AdminOrdersPage(),
      2 => const WorkersPage(),
      _ => NotificationsPage(onUnreadChanged: (n) => setState(() => _unread = n)),
    };
    return Scaffold(
      body: body,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) {
          setState(() => _index = i);
          _refreshUnread();
        },
        destinations: [
          const NavigationDestination(icon: Icon(Icons.dashboard_outlined), selectedIcon: Icon(Icons.dashboard), label: '看板'),
          const NavigationDestination(icon: Icon(Icons.assignment_outlined), selectedIcon: Icon(Icons.assignment), label: '工单'),
          const NavigationDestination(icon: Icon(Icons.groups_outlined), selectedIcon: Icon(Icons.groups), label: '人员'),
          NavigationDestination(
            icon: Badge(
              isLabelVisible: _unread > 0,
              label: Text('$_unread'),
              child: const Icon(Icons.notifications_outlined),
            ),
            selectedIcon: Badge(
              isLabelVisible: _unread > 0,
              label: Text('$_unread'),
              child: const Icon(Icons.notifications),
            ),
            label: '消息',
          ),
        ],
      ),
    );
  }
}
