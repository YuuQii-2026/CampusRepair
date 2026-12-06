import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:campus_repair/core/api_client.dart';
import 'package:campus_repair/core/models.dart';
import 'package:campus_repair/core/repository.dart';
import 'package:campus_repair/shared/async_loader.dart';
import 'package:campus_repair/shared/order_widgets.dart';
import 'package:campus_repair/shared/ui_helpers.dart';

// 工单广场：紧急工单在前，其次按处理时限先后（排序由后端完成）
class PoolPage extends StatefulWidget {
  const PoolPage({super.key});

  @override
  State<PoolPage> createState() => _PoolPageState();
}

class _PoolPageState extends State<PoolPage> {
  int? _grabbing;

  Future<void> _grab(
    BuildContext context,
    RepairOrder order,
    Future<void> Function() reload,
  ) async {
    if (_grabbing != null) return;
    final repo = context.repo;
    setState(() => _grabbing = order.id);
    try {
      await repo.grab(order.id);
      if (context.mounted) toast(context, '接单成功：${order.orderNo}，请到“我的任务”里签到');
    } on ApiException catch (e) {
      if (context.mounted) toast(context, e.message);
    } finally {
      if (mounted) setState(() => _grabbing = null);
    }
    if (mounted) await reload();
  }

  @override
  Widget build(BuildContext context) {
    final repo = context.repo;
    return AsyncLoader<List<RepairOrder>>(
      title: '工单广场',
      load: () => repo.workerPool(),
      builder: (context, orders, reload) {
        return Scaffold(
          appBar: AppBar(
            title: const Text('工单广场'),
            actions: const [LogoutButton()],
          ),
          body: RefreshIndicator(
            onRefresh: reload,
            child: orders.isEmpty
                ? ListView(children: const [EmptyHint('工单广场暂时没有工单，下拉刷新')])
                : ListView(
                    padding: const EdgeInsets.all(12),
                    children: [
                      for (final o in orders)
                        OrderCard(
                          order: o,
                          onTap: () async {
                            await context.push('/worker/order/${o.id}');
                            await reload();
                          },
                          footer: Align(
                            alignment: Alignment.centerRight,
                            child: FilledButton.icon(
                              onPressed: _grabbing != null
                                  ? null
                                  : () => _grab(context, o, reload),
                              icon: _grabbing == o.id
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.assignment_add),
                              label: Text(_grabbing == o.id ? '接单中…' : '接单'),
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
        );
      },
    );
  }
}
