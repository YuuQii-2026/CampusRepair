import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:campus_repair/core/models.dart';
import 'package:campus_repair/core/repository.dart';
import 'package:campus_repair/features/admin/admin_actions.dart';
import 'package:campus_repair/shared/async_loader.dart';
import 'package:campus_repair/shared/order_widgets.dart';
import 'package:campus_repair/shared/ui_helpers.dart';

class AdminOrdersPage extends StatefulWidget {
  const AdminOrdersPage({super.key});

  @override
  State<AdminOrdersPage> createState() => _AdminOrdersPageState();
}

class _AdminOrdersPageState extends State<AdminOrdersPage> {
  static const _filters = ['全部', '待派单', '工单广场', '进行中', '已完成', '超时未完成'];
  int _filter = 0;

  bool _match(RepairOrder o) => switch (_filter) {
        1 => o.status == 'pending',
        2 => o.status == 'open',
        3 => o.status == 'assigned' || o.status == 'processing',
        4 => o.status == 'done' || o.status == 'reviewed',
        5 => o.overdue && o.isActive,
        _ => true,
      };

  Widget? _footer(RepairOrder o, Future<void> Function() reload) {
    final worker = o.workerName;
    final hasActions = AdminOrderActions.hasActions(o.status);
    if (worker == null && !hasActions) return null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (worker != null) Padding(padding: const EdgeInsets.only(bottom: 6), child: Text('维修人员：$worker')),
        if (hasActions) AdminOrderActions(key: ValueKey('${o.id}-${o.status}'), order: o, onChanged: reload),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final repo = context.repo;
    return AsyncLoader<List<RepairOrder>>(
      title: '工单管理',
      load: () => repo.adminOrders(),
      builder: (context, orders, reload) {
        final shown = orders.where(_match).toList();
        return Scaffold(
          appBar: AppBar(title: const Text('工单管理'), actions: const [LogoutButton()]),
          body: Column(
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Row(
                  children: [
                    for (var i = 0; i < _filters.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(_filters[i]),
                          selected: _filter == i,
                          onSelected: (_) => setState(() => _filter = i),
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: reload,
                  child: shown.isEmpty
                      ? ListView(children: const [EmptyHint('暂无工单')])
                      : ListView(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          children: [
                            for (final o in shown)
                              OrderCard(
                                order: o,
                                onTap: () async {
                                  await context.push('/admin/order/${o.id}');
                                  await reload();
                                },
                                footer: _footer(o, reload),
                              ),
                          ],
                        ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
