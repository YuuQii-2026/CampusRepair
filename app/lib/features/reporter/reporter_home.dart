import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'package:campus_repair/core/auth_state.dart';
import 'package:campus_repair/core/models.dart';
import 'package:campus_repair/core/repository.dart';
import 'package:campus_repair/shared/async_loader.dart';
import 'package:campus_repair/shared/order_widgets.dart';
import 'package:campus_repair/shared/ui_helpers.dart';

class ReporterHome extends StatelessWidget {
  const ReporterHome({super.key, required this.onGoOrders});

  final VoidCallback onGoOrders;

  @override
  Widget build(BuildContext context) {
    final repo = context.repo;
    final user = context.watch<AuthState>().user;
    return AsyncLoader<List<RepairOrder>>(
      title: '智慧校园报修',
      load: () => repo.myOrders(),
      builder: (context, orders, reload) {
        final active = orders.where((o) => o.isActive).toList();
        final toReview = orders.where((o) => o.status == 'done').length;
        final theme = Theme.of(context);
        return Scaffold(
          appBar: AppBar(title: const Text('智慧校园报修'), actions: const [LogoutButton()]),
          body: RefreshIndicator(
            onRefresh: reload,
            child: ListView(
              padding: const EdgeInsets.all(12),
              children: [
                Card(
                  color: theme.colorScheme.primaryContainer,
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('你好，${user?.name ?? ''}', style: theme.textTheme.titleLarge),
                        const SizedBox(height: 4),
                        const Text('设施损坏？拍张照、说一句，就能提交报修'),
                        const SizedBox(height: 16),
                        FilledButton.icon(
                          icon: const Icon(Icons.add_a_photo_outlined),
                          label: const Text('我要报修'),
                          onPressed: () async {
                            await context.push('/reporter/new');
                            await reload();
                          },
                        ),
                      ],
                    ),
                  ),
                ),
                Row(
                  children: [
                    Expanded(child: _StatCard(label: '进行中', value: active.length, onTap: onGoOrders)),
                    Expanded(child: _StatCard(label: '待评价', value: toReview, onTap: onGoOrders)),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 12, 4, 4),
                  child: Text('进行中的报修', style: theme.textTheme.titleMedium),
                ),
                if (active.isEmpty) const EmptyHint('暂无进行中的报修'),
                for (final o in active.take(3))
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
        );
      },
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({required this.label, required this.value, required this.onTap});

  final String label;
  final int value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Column(
            children: [
              Text('$value', style: theme.textTheme.headlineMedium?.copyWith(color: theme.colorScheme.primary)),
              Text(label),
            ],
          ),
        ),
      ),
    );
  }
}
