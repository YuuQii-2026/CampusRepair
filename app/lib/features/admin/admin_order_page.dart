import 'package:flutter/material.dart';

import 'package:campus_repair/features/admin/admin_actions.dart';
import 'package:campus_repair/shared/order_detail_page.dart';

// 管理员的工单详情：底部按工单状态给出派单、督办等操作
class AdminOrderPage extends StatelessWidget {
  const AdminOrderPage({super.key, required this.orderId});

  final int orderId;

  @override
  Widget build(BuildContext context) {
    return OrderDetailPage(
      orderId: orderId,
      actionsBuilder: (context, order, reload) {
        if (!AdminOrderActions.hasActions(order.status)) return null;
        return AdminOrderActions(key: ValueKey('${order.id}-${order.status}'), order: order, onChanged: reload);
      },
    );
  }
}
