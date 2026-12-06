import 'package:flutter/material.dart';

import 'package:campus_repair/core/admin_models.dart';
import 'package:campus_repair/core/api_client.dart';
import 'package:campus_repair/core/models.dart';
import 'package:campus_repair/core/repository.dart';
import 'package:campus_repair/shared/order_widgets.dart';
import 'package:campus_repair/shared/ui_helpers.dart';

// 管理员对工单的操作按钮：新工单已自动进入工单广场；管理员可智能派单、指派或督办。
class AdminOrderActions extends StatefulWidget {
  const AdminOrderActions({
    super.key,
    required this.order,
    required this.onChanged,
  });

  final RepairOrder order;
  final Future<void> Function() onChanged;

  static bool hasActions(String status) =>
      const ['pending', 'open', 'assigned', 'processing'].contains(status);

  @override
  State<AdminOrderActions> createState() => _AdminOrderActionsState();
}

class _AdminOrderActionsState extends State<AdminOrderActions> {
  bool _busy = false;

  // 执行一个会改变工单的操作：无论成功还是失败（比如工单已被别人处理）都刷新，让页面回到最新状态
  Future<void> _run(Future<String> Function() action) async {
    setState(() => _busy = true);
    try {
      final message = await action();
      if (mounted) toast(context, message);
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message);
    }
    if (mounted) setState(() => _busy = false);
    await widget.onChanged();
  }

  Future<void> _smartAssign() {
    final repo = context.repo;
    final id = widget.order.id;
    return _run(() async {
      final o = await repo.adminAssign(id);
      return '已智能派单给 ${o.workerName ?? '维修人员'}';
    });
  }

  Future<void> _manualAssign() async {
    final repo = context.repo;
    final order = widget.order;
    final previousWorkerId = const ['assigned', 'processing'].contains(order.status) ? order.workerId : null;
    final action = previousWorkerId == null ? '指派' : '转派';
    setState(() => _busy = true);
    var workers = const <WorkerLoad>[];
    try {
      workers = (await repo.adminWorkers()).where((worker) => worker.id != previousWorkerId).toList();
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message);
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (workers.isEmpty) {
      toast(context, '暂无可$action的维修人员');
      return;
    }
    final picked = await showModalBottomSheet<int>(
      context: context,
      useSafeArea: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: Text(
                '$action维修人员（${order.category}）',
                style: Theme.of(ctx).textTheme.titleMedium,
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final w in workers)
                    ListTile(
                      title: Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          Text(w.name),
                          if (w.skills.contains(order.category))
                            const Tag('专长匹配', Colors.green),
                        ],
                      ),
                      subtitle: Text(
                        '专长：${w.skill ?? '未登记'} · 在手 ${w.activeCount} 单',
                      ),
                      onTap: () => Navigator.pop(ctx, w.id),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
    if (picked == null || !mounted) return;
    await _run(() async {
      final updated = previousWorkerId == null
          ? await repo.adminAssign(order.id, workerId: picked)
          : await repo.adminReassign(order.id, workerId: picked, previousWorkerId: previousWorkerId);
      return '已$action给 ${updated.workerName ?? '维修人员'}';
    });
  }

  Future<void> _urge() async {
    final note = await showDialog<String>(
      context: context,
      builder: (_) => const _UrgeDialog(),
    );
    if (note == null || !mounted) return;
    final repo = context.repo;
    final id = widget.order.id;
    await _run(() async {
      await repo.adminUrge(id, note.isEmpty ? null : note);
      return '已督办，提醒已发送';
    });
  }

  @override
  Widget build(BuildContext context) {
    final status = widget.order.status;
    final buttons = <Widget>[
      if (status == 'pending')
        FilledButton.icon(
          onPressed: _busy ? null : _smartAssign,
          icon: const Icon(Icons.auto_awesome),
          label: const Text('智能派单'),
        ),
      if (status == 'pending' || status == 'open' ||
          (widget.order.workerId != null && const ['assigned', 'processing'].contains(status)))
        OutlinedButton.icon(
          onPressed: _busy ? null : _manualAssign,
          icon: const Icon(Icons.person_add_alt),
          label: Text(const ['assigned', 'processing'].contains(status) ? '转派' : '指派'),
        ),
      if (status == 'open' || status == 'assigned' || status == 'processing')
        OutlinedButton.icon(
          onPressed: _busy ? null : _urge,
          icon: const Icon(Icons.campaign_outlined),
          label: const Text('督办'),
        ),
    ];
    if (buttons.isEmpty) return const SizedBox.shrink();
    return Wrap(spacing: 8, runSpacing: 8, children: buttons);
  }
}

class _UrgeDialog extends StatefulWidget {
  const _UrgeDialog();

  @override
  State<_UrgeDialog> createState() => _UrgeDialogState();
}

class _UrgeDialogState extends State<_UrgeDialog> {
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('督办'),
      content: TextField(
        controller: _note,
        maxLines: 2,
        maxLength: 200,
        decoration: const InputDecoration(hintText: '督办说明（选填），例如：今天内处理'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _note.text.trim()),
          child: const Text('发送督办'),
        ),
      ],
    );
  }
}
