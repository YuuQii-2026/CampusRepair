import 'package:flutter/material.dart';

import 'package:campus_repair/core/admin_models.dart';
import 'package:campus_repair/core/labels.dart';
import 'package:campus_repair/core/repository.dart';
import 'package:campus_repair/shared/async_loader.dart';
import 'package:campus_repair/shared/order_widgets.dart';
import 'package:campus_repair/shared/ui_helpers.dart';

String _minutes(double? m) {
  if (m == null) return '—';
  if (m < 60) return '${m.round()} 分钟';
  return '${(m / 60).toStringAsFixed(1)} 小时';
}

// 维修人员绩效与考勤：完成数、平均处理时长、平均评分、超时率、签到情况
class WorkersPage extends StatelessWidget {
  const WorkersPage({super.key});

  @override
  Widget build(BuildContext context) {
    final repo = context.repo;
    return AsyncLoader<List<WorkerStat>>(
      title: '人员绩效与考勤',
      load: () => repo.adminWorkerStats(),
      builder: (context, workers, reload) {
        return Scaffold(
          appBar: AppBar(title: const Text('人员绩效与考勤'), actions: const [LogoutButton()]),
          body: RefreshIndicator(
            onRefresh: reload,
            child: workers.isEmpty
                ? ListView(children: const [EmptyHint('暂无维修人员')])
                : ListView(
                    padding: const EdgeInsets.all(12),
                    children: [for (final w in workers) _WorkerCard(w)],
                  ),
          ),
        );
      },
    );
  }
}

class _WorkerCard extends StatelessWidget {
  const _WorkerCard(this.w);

  final WorkerStat w;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rating = w.avgRating;
    final last = w.lastCheckin;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(child: Text(w.name.isEmpty ? '?' : w.name.substring(0, 1))),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(w.name, style: theme.textTheme.titleMedium),
                      Text('专长：${w.skill ?? '未登记'}', style: TextStyle(fontSize: 12, color: theme.colorScheme.outline)),
                    ],
                  ),
                ),
                if (w.overdueCount > 0) Tag('超时 ${w.overdueCount} 单', Colors.red),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              runSpacing: 12,
              children: [
                _Metric('已完成', '${w.doneCount}'),
                _Metric('进行中', '${w.activeCount}'),
                _Metric('平均评分', rating == null ? '暂无' : rating.toStringAsFixed(1)),
                _Metric('平均处理时长', _minutes(w.avgMinutes)),
                _Metric('超时率', '${(w.overdueRate * 100).round()}%'),
                _Metric('现场签到', '${w.checkinCount} 次 / ${w.checkinDays} 天'),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              last == null ? '尚无签到记录' : '最近签到：${formatFullTime(last)}',
              style: TextStyle(fontSize: 12, color: theme.colorScheme.outline),
            ),
          ],
        ),
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: 110,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
          Text(label, style: TextStyle(fontSize: 12, color: theme.colorScheme.outline)),
        ],
      ),
    );
  }
}
