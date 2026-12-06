import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:campus_repair/core/models.dart';
import 'package:campus_repair/core/repository.dart';
import 'package:campus_repair/shared/async_loader.dart';
import 'package:campus_repair/shared/order_widgets.dart';
import 'package:campus_repair/shared/ui_helpers.dart';

class MyOrdersPage extends StatefulWidget {
  const MyOrdersPage({super.key});

  @override
  State<MyOrdersPage> createState() => _MyOrdersPageState();
}

class _MyOrdersPageState extends State<MyOrdersPage> {
  static const _filters = ['全部', '进行中', '待评价', '已评价'];
  int _filter = 0;

  bool _match(RepairOrder o) => switch (_filter) {
        1 => o.isActive,
        2 => o.status == 'done',
        3 => o.status == 'reviewed',
        _ => true,
      };

  @override
  Widget build(BuildContext context) {
    final repo = context.repo;
    return AsyncLoader<List<RepairOrder>>(
      title: '我的工单',
      load: () => repo.myOrders(),
      builder: (context, orders, reload) {
        final shown = orders.where(_match).toList();
        return Scaffold(
          appBar: AppBar(title: const Text('我的工单'), actions: const [LogoutButton()]),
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
                                  await context.push('/reporter/order/${o.id}');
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
