import 'package:flutter/material.dart';

import 'package:campus_repair/core/api_client.dart';
import 'package:campus_repair/core/models.dart';
import 'package:campus_repair/core/repository.dart';
import 'package:campus_repair/shared/ui_helpers.dart';

// 弹出评价面板；评价成功返回 true
Future<bool> showReviewSheet(BuildContext context, RepairOrder order) async {
  final repo = context.repo;
  final result = await showModalBottomSheet<bool>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (_) => _ReviewSheet(orderId: order.id, repo: repo),
  );
  return result ?? false;
}

class _ReviewSheet extends StatefulWidget {
  const _ReviewSheet({required this.orderId, required this.repo});

  final int orderId;
  final RepairRepository repo;

  @override
  State<_ReviewSheet> createState() => _ReviewSheetState();
}

class _ReviewSheetState extends State<_ReviewSheet> {
  final _comment = TextEditingController();
  int _rating = 5;
  bool _busy = false;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _busy = true);
    try {
      final text = _comment.text.trim();
      await widget.repo.review(
        widget.orderId,
        _rating,
        text.isEmpty ? null : text,
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          20,
          20,
          20 + MediaQuery.of(context).viewInsets.bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('服务评价', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            Wrap(
              alignment: WrapAlignment.center,
              children: [
                for (var i = 1; i <= 5; i++)
                  IconButton(
                    iconSize: 36,
                    color: Colors.amber,
                    icon: Icon(i <= _rating ? Icons.star : Icons.star_border),
                    tooltip: '$i 星',
                    onPressed: _busy ? null : () => setState(() => _rating = i),
                  ),
              ],
            ),
            TextField(
              controller: _comment,
              maxLines: 3,
              maxLength: 300,
              decoration: const InputDecoration(hintText: '说说这次维修服务怎么样（选填）'),
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('提交评价'),
            ),
          ],
        ),
      ),
    );
  }
}
