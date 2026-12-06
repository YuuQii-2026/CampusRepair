import 'package:flutter/material.dart';

import 'package:campus_repair/features/reporter/review_sheet.dart';
import 'package:campus_repair/shared/order_detail_page.dart';

// 报修人的工单详情：维修完成后底部出现“服务评价”按钮
class ReporterOrderPage extends StatelessWidget {
  const ReporterOrderPage({super.key, required this.orderId});

  final int orderId;

  @override
  Widget build(BuildContext context) {
    return OrderDetailPage(
      orderId: orderId,
      actionsBuilder: (context, order, reload) {
        if (order.status != 'done') return null;
        return FilledButton.icon(
          icon: const Icon(Icons.star_outline),
          label: const Text('服务评价'),
          onPressed: () async {
            if (await showReviewSheet(context, order)) await reload();
          },
        );
      },
    );
  }
}
