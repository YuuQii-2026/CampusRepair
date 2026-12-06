import 'package:flutter/material.dart';

import 'package:campus_repair/core/repository.dart';
import 'package:campus_repair/features/worker/my_tasks_page.dart';
import 'package:campus_repair/features/worker/pool_page.dart';
import 'package:campus_repair/shared/notifications_page.dart';

// 维修人员主界面：工单广场 / 我的任务 / 消息 三个标签
class WorkerShell extends StatefulWidget {
  const WorkerShell({super.key});

  @override
  State<WorkerShell> createState() => _WorkerShellState();
}

class _WorkerShellState extends State<WorkerShell> {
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
      0 => const PoolPage(),
      1 => const MyTasksPage(),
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
          const NavigationDestination(icon: Icon(Icons.flash_on_outlined), selectedIcon: Icon(Icons.flash_on), label: '工单广场'),
          const NavigationDestination(
            icon: Icon(Icons.assignment_outlined),
            selectedIcon: Icon(Icons.assignment),
            label: '我的任务',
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
