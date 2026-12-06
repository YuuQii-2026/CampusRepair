import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:campus_repair/core/auth_state.dart';
import 'package:campus_repair/core/labels.dart';
import 'package:campus_repair/core/repository.dart';
import 'package:campus_repair/shared/async_loader.dart';
import 'package:campus_repair/shared/ui_helpers.dart';

IconData _noticeIcon(String type) => switch (type) {
      'overdue' || 'warning' => Icons.warning_amber_rounded,
      'urge' => Icons.campaign_outlined,
      'done' => Icons.check_circle_outline,
      'assigned' || 'pool' || 'new_order' => Icons.assignment_outlined,
      'review' => Icons.star_outline,
      _ => Icons.notifications_none,
    };

Color _noticeColor(String type) => switch (type) {
      'overdue' => Colors.red,
      'warning' || 'urge' => Colors.orange,
      'done' => Colors.green,
      _ => Colors.blue,
    };

// 消息列表，三种角色共用；点击消息会标为已读并跳到对应工单
class NotificationsPage extends StatelessWidget {
  const NotificationsPage({super.key, this.onUnreadChanged});

  final ValueChanged<int>? onUnreadChanged;

  @override
  Widget build(BuildContext context) {
    final repo = context.repo;
    final role = context.read<AuthState>().user?.role ?? 'reporter';
    return AsyncLoader<NoticeList>(
      title: '消息',
      load: () async {
        final result = await repo.notifications();
        onUnreadChanged?.call(result.unread);
        return result;
      },
      builder: (context, data, reload) {
        return Scaffold(
          appBar: AppBar(
            title: const Text('消息'),
            actions: [
              IconButton(
                tooltip: '全部已读',
                icon: const Icon(Icons.done_all),
                onPressed: data.unread == 0
                    ? null
                    : () async {
                        try {
                          await repo.markAllRead();
                        } catch (_) {
                          if (context.mounted) toast(context, '操作失败，请稍后重试');
                        }
                        await reload();
                      },
              ),
            ],
          ),
          body: RefreshIndicator(
            onRefresh: reload,
            child: data.items.isEmpty
                ? ListView(children: const [EmptyHint('暂无消息', icon: Icons.notifications_none)])
                : ListView.separated(
                    itemCount: data.items.length,
                    separatorBuilder: (c, i) => const Divider(height: 1),
                    itemBuilder: (context, i) {
                      final n = data.items[i];
                      final color = _noticeColor(n.type);
                      return ListTile(
                        leading: CircleAvatar(
                          backgroundColor: color.withValues(alpha: 0.12),
                          child: Icon(_noticeIcon(n.type), color: color),
                        ),
                        title: Text(n.title, style: TextStyle(fontWeight: n.isRead ? FontWeight.normal : FontWeight.bold)),
                        subtitle: Text([if (n.body != null) n.body!, formatTime(n.createdAt)].join('\n')),
                        isThreeLine: n.body != null,
                        trailing: n.isRead ? null : const Icon(Icons.circle, size: 10, color: Colors.red),
                        onTap: () async {
                          if (!n.isRead) {
                            try {
                              await repo.markRead(n.id);
                            } catch (_) {
                              // 标记已读失败不影响查看工单
                            }
                          }
                          final orderId = n.orderId;
                          if (orderId != null && context.mounted) await context.push('/$role/order/$orderId');
                          await reload();
                        },
                      );
                    },
                  ),
          ),
        );
      },
    );
  }
}
