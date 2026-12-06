import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import 'package:campus_repair/core/admin_models.dart';
import 'package:campus_repair/core/repository.dart';
import 'package:campus_repair/shared/async_loader.dart';
import 'package:campus_repair/shared/ui_helpers.dart';

const List<Color> _palette = [
  Color(0xFF1E6FD9),
  Color(0xFF2E9E6B),
  Color(0xFFF2A33A),
  Color(0xFFD9534F),
  Color(0xFF8E5BD0),
  Color(0xFF26A5B8),
  Color(0xFF8A8F98),
];

// 管理员看板：工单概况 + 设施损坏频次（按楼栋、按类别、按月份）
class DashboardPage extends StatelessWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context) {
    final repo = context.repo;
    return AsyncLoader<DashboardData>(
      title: '数据看板',
      load: () => repo.dashboard(),
      builder: (context, data, reload) {
        return Scaffold(
          appBar: AppBar(title: const Text('数据看板'), actions: const [LogoutButton()]),
          body: RefreshIndicator(
            onRefresh: reload,
            child: ListView(
              padding: const EdgeInsets.all(12),
              children: [
                _OverviewGrid(data.overview),
                _ChartCard(title: '各楼栋报修次数', child: _BuildingBar(items: data.byBuilding)),
                _ChartCard(title: '故障类别占比', child: _CategoryPie(items: data.byCategory)),
                _ChartCard(title: '月度报修趋势', child: _MonthLine(items: data.byMonth)),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _OverviewGrid extends StatelessWidget {
  const _OverviewGrid(this.o);

  final AdminOverview o;

  @override
  Widget build(BuildContext context) {
    final rating = o.avgRating;
    final tiles = [
      _StatTile('待派单', '${o.count('pending')}', Colors.orange),
      _StatTile('工单广场', '${o.count('open')}', Colors.deepPurple),
      _StatTile('进行中', '${o.count('assigned') + o.count('processing')}', Colors.blue),
      _StatTile('超时未完成', '${o.overdueActive}', Colors.red),
      _StatTile('今日新增', '${o.todayNew}', Colors.teal),
      _StatTile('平均评分', rating == null ? '暂无' : rating.toStringAsFixed(1), Colors.amber.shade800),
    ];
    return Column(
      children: [
        GridView.count(
          crossAxisCount: 3,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          childAspectRatio: 1.3,
          children: tiles,
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Text(
            '累计报修 ${o.total} 单，其中 ${o.overdueTotal} 单发生过超时',
            style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.outline),
          ),
        ),
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile(this.label, this.value, this.color);

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(value, style: theme.textTheme.headlineSmall?.copyWith(color: color, fontWeight: FontWeight.bold)),
          const SizedBox(height: 4),
          Text(label, style: theme.textTheme.bodySmall),
        ],
      ),
    );
  }
}

class _ChartCard extends StatelessWidget {
  const _ChartCard({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}

class _NoData extends StatelessWidget {
  const _NoData();

  @override
  Widget build(BuildContext context) {
    return const Padding(padding: EdgeInsets.symmetric(vertical: 32), child: Center(child: Text('暂无数据')));
  }
}

class _BuildingBar extends StatelessWidget {
  const _BuildingBar({required this.items});

  final List<DamageItem> items;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const _NoData();
    final maxY = items.map((e) => e.total).reduce(math.max).toDouble();
    final interval = math.max(1, (maxY / 5).ceil()).toDouble();
    return SizedBox(
      height: 230,
      child: BarChart(
        BarChartData(
          maxY: maxY + interval,
          alignment: BarChartAlignment.spaceAround,
          gridData: const FlGridData(drawVerticalLine: false),
          borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            leftTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 28, interval: interval)),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 44,
                getTitlesWidget: (value, meta) {
                  final i = value.toInt();
                  if (i < 0 || i >= items.length) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: SizedBox(
                      width: 48,
                      child: Text(
                        items[i].label,
                        style: const TextStyle(fontSize: 10),
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
          barGroups: [
            for (var i = 0; i < items.length; i++)
              BarChartGroupData(
                x: i,
                barRods: [
                  BarChartRodData(
                    toY: items[i].total.toDouble(),
                    width: 18,
                    color: _palette[0],
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _CategoryPie extends StatelessWidget {
  const _CategoryPie({required this.items});

  final List<DamageItem> items;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const _NoData();
    final sum = items.fold<int>(0, (a, b) => a + b.total);
    return Column(
      children: [
        SizedBox(
          height: 200,
          child: PieChart(
            PieChartData(
              sectionsSpace: 2,
              centerSpaceRadius: 36,
              sections: [
                for (var i = 0; i < items.length; i++)
                  PieChartSectionData(
                    value: items[i].total.toDouble(),
                    color: _palette[i % _palette.length],
                    radius: 56,
                    title: '${items[i].total}',
                    titleStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 12,
          runSpacing: 4,
          children: [
            for (var i = 0; i < items.length; i++)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(width: 10, height: 10, color: _palette[i % _palette.length]),
                  const SizedBox(width: 4),
                  Text(
                    '${items[i].label} ${items[i].total}（${(items[i].total * 100 / sum).round()}%）',
                    style: const TextStyle(fontSize: 12),
                  ),
                ],
              ),
          ],
        ),
      ],
    );
  }
}

class _MonthLine extends StatelessWidget {
  const _MonthLine({required this.items});

  final List<DamageItem> items;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const _NoData();
    final maxY = items.map((e) => e.total).reduce(math.max).toDouble();
    final interval = math.max(1, (maxY / 5).ceil()).toDouble();
    return SizedBox(
      height: 200,
      child: LineChart(
        LineChartData(
          minX: 0,
          maxX: math.max(items.length - 1, 1).toDouble(),
          minY: 0,
          maxY: maxY + interval,
          gridData: const FlGridData(drawVerticalLine: false),
          borderData: FlBorderData(show: false),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            leftTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 28, interval: interval)),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                interval: 1,
                reservedSize: 28,
                getTitlesWidget: (value, meta) {
                  final i = value.round();
                  if (i < 0 || i >= items.length || (value - i).abs() > 0.01) return const SizedBox.shrink();
                  return Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(items[i].label.substring(2), style: const TextStyle(fontSize: 10)),
                  );
                },
              ),
            ),
          ),
          lineBarsData: [
            LineChartBarData(
              spots: [for (var i = 0; i < items.length; i++) FlSpot(i.toDouble(), items[i].total.toDouble())],
              barWidth: 3,
              color: _palette[0],
              dotData: const FlDotData(show: true),
              belowBarData: BarAreaData(show: true, color: _palette[0].withValues(alpha: 0.12)),
            ),
          ],
        ),
      ),
    );
  }
}
