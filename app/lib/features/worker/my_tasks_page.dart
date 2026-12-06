import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:campus_repair/core/models.dart';
import 'package:campus_repair/core/repository.dart';
import 'package:campus_repair/shared/async_loader.dart';
import 'package:campus_repair/shared/order_widgets.dart';
import 'package:campus_repair/shared/ui_helpers.dart';

class MyTasksPage extends StatefulWidget {
  const MyTasksPage({super.key});

  @override
  State<MyTasksPage> createState() => _MyTasksPageState();
}

class _MyTasksPageState extends State<MyTasksPage> {
  static const _filters = ['进行中', '已完成', '全部'];
  int _filter = 0;

  bool _match(RepairOrder o) => switch (_filter) {
        0 => o.isActive,
        1 => !o.isActive,
        _ => true,
      };

  @override
  Widget build(BuildContext context) {
    final repo = context.repo;
    return AsyncLoader<List<RepairOrder>>(
      title: '我的任务',
      load: () => repo.workerOrders(),
      builder: (context, orders, reload) {
        final shown = orders.where(_match).toList();
        return Scaffold(
          appBar: AppBar(title: const Text('我的任务'), actions: const [LogoutButton()]),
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
                      ? ListView(children: const [EmptyHint('暂无任务')])
                      : ListView(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          children: [
                            for (final o in shown)
                              OrderCard(
                                order: o,
                                onTap: () async {
                                  await context.push('/worker/order/${o.id}');
                                  await reload();
                                },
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
