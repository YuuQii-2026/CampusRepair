import 'package:flutter/material.dart';

import 'package:campus_repair/features/worker/worker_actions.dart';
import 'package:campus_repair/shared/order_detail_page.dart';

// 维修人员的工单详情：底部操作区随工单状态变化；已完成和已评价的工单只读
class WorkerOrderPage extends StatelessWidget {
  const WorkerOrderPage({super.key, required this.orderId});

  final int orderId;

  @override
  Widget build(BuildContext context) {
    return OrderDetailPage(
      orderId: orderId,
      actionsBuilder: (context, order, reload) {
        if (!const ['open', 'assigned', 'processing'].contains(order.status)) return null;
        return WorkerActions(order: order, reload: reload);
      },
    );
  }
}
