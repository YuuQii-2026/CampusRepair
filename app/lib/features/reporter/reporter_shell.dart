import 'package:flutter/material.dart';

import 'package:campus_repair/core/repository.dart';
import 'package:campus_repair/features/reporter/my_orders_page.dart';
import 'package:campus_repair/features/reporter/reporter_home.dart';
import 'package:campus_repair/shared/notifications_page.dart';

// 报修人主界面：首页 / 我的工单 / 消息 三个标签
class ReporterShell extends StatefulWidget {
  const ReporterShell({super.key});

  @override
  State<ReporterShell> createState() => _ReporterShellState();
}

class _ReporterShellState extends State<ReporterShell> {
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
      0 => ReporterHome(onGoOrders: () => setState(() => _index = 1)),
      1 => const MyOrdersPage(),
      _ => NotificationsPage(onUnreadChanged: (n) => setState(() => _unread = n)),
    };
    return Scaffold(
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 280),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0.025, 0),
              end: Offset.zero,
            ).animate(animation),
            child: child,
          ),
        ),
        child: KeyedSubtree(key: ValueKey(_index), child: body),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) {
          setState(() => _index = i);
          _refreshUnread();
        },
        destinations: [
          const NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: '首页'),
          const NavigationDestination(
            icon: Icon(Icons.assignment_outlined),
            selectedIcon: Icon(Icons.assignment),
            label: '我的工单',
          ),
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
