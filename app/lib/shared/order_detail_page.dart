import 'package:flutter/material.dart';

import 'package:campus_repair/core/models.dart';
import 'package:campus_repair/core/repository.dart';
import 'package:campus_repair/shared/async_loader.dart';
import 'package:campus_repair/shared/order_widgets.dart';

typedef OrderActionsBuilder = Widget? Function(
  BuildContext context,
  RepairOrder order,
  Future<void> Function() reload,
);

// 三种角色共用的工单详情页；角色相关的操作按钮由 actionsBuilder 提供，显示在页面底部
class OrderDetailPage extends StatelessWidget {
  const OrderDetailPage({super.key, required this.orderId, this.actionsBuilder});

  final int orderId;
  final OrderActionsBuilder? actionsBuilder;

  @override
  Widget build(BuildContext context) {
    final repo = context.repo;
    return AsyncLoader<RepairOrder>(
      title: '工单详情',
      load: () => repo.orderDetail(orderId),
      builder: (context, order, reload) {
        final actions = actionsBuilder?.call(context, order, reload);
        return Scaffold(
          appBar: AppBar(title: const Text('工单详情')),
          body: RefreshIndicator(
            onRefresh: reload,
            child: ListView(
              padding: const EdgeInsets.all(12),
              children: [OrderDetailBody(order: order, api: repo.api)],
            ),
          ),
          bottomNavigationBar: actions == null
              ? null
              : SafeArea(child: Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 12), child: actions)),
        );
      },
    );
  }
}
