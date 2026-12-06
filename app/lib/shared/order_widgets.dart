import 'dart:typed_data';

import 'package:flutter/material.dart';

import 'package:campus_repair/core/api_client.dart';
import 'package:campus_repair/core/labels.dart';
import 'package:campus_repair/core/models.dart';

class Tag extends StatelessWidget {
  const Tag(this.text, this.color, {super.key});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          color: color,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class StatusTag extends StatelessWidget {
  const StatusTag(this.status, {super.key});

  final String status;

  @override
  Widget build(BuildContext context) =>
      Tag(statusLabel(status), statusColor(status));
}

// 工单列表里的一张卡片；footer 可放角色相关的操作按钮
class OrderCard extends StatelessWidget {
  const OrderCard({
    super.key,
    required this.order,
    required this.onTap,
    this.footer,
  });

  final RepairOrder order;
  final VoidCallback onTap;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final grey = theme.colorScheme.outline;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Icon(
                    categoryIcon(order.category),
                    size: 20,
                    color: theme.colorScheme.primary,
                  ),
                  Text(order.category, style: theme.textTheme.titleMedium),
                  if (order.isUrgent) const Tag('紧急', Colors.red),
                  if (order.overdue) const Tag('已超时', Colors.red),
                  StatusTag(order.status),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                order.description,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(Icons.place_outlined, size: 16, color: grey),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      order.location,
                      style: TextStyle(color: grey),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                '${order.orderNo} · ${formatTime(order.createdAt)}',
                style: TextStyle(fontSize: 12, color: grey),
              ),
              if (footer != null) ...[const SizedBox(height: 8), footer!],
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 88,
            child: Text(
              label,
              style: TextStyle(color: Theme.of(context).colorScheme.outline),
            ),
          ),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title, this.child);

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
            const SizedBox(height: 10),
            child,
          ],
        ),
      ),
    );
  }
}

void _showPhoto(BuildContext context, Uint8List bytes) {
  showDialog<void>(
    context: context,
    builder: (ctx) => Dialog(
      insetPadding: const EdgeInsets.all(12),
      child: InteractiveViewer(
        child: Image.memory(
          bytes,
          fit: BoxFit.contain,
          errorBuilder: (c, e, s) => const Padding(
            padding: EdgeInsets.all(32),
            child: Icon(Icons.broken_image, size: 48),
          ),
        ),
      ),
    ),
  );
}

class PhotoStrip extends StatelessWidget {
  const PhotoStrip({super.key, required this.photos, required this.api});

  final List<OrderPhoto> photos;
  final ApiClient api;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 96,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: photos.length,
        separatorBuilder: (c, i) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final path = photos[i].url;
          return _PhotoThumbnail(key: ValueKey(path), path: path, api: api);
        },
      ),
    );
  }
}

class _PhotoThumbnail extends StatefulWidget {
  const _PhotoThumbnail({super.key, required this.path, required this.api});

  final String path;
  final ApiClient api;

  @override
  State<_PhotoThumbnail> createState() => _PhotoThumbnailState();
}

class _PhotoThumbnailState extends State<_PhotoThumbnail> {
  late Future<Uint8List> _photo;

  @override
  void initState() {
    super.initState();
    _photo = widget.api.fetchPhoto(widget.path);
  }

  @override
  void didUpdateWidget(covariant _PhotoThumbnail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.api != widget.api || oldWidget.path != widget.path) {
      _photo = widget.api.fetchPhoto(widget.path);
    }
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 96,
        height: 96,
        child: FutureBuilder<Uint8List>(
          future: _photo,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            final bytes = snapshot.data;
            if (bytes == null) {
              return IconButton(
                tooltip: '重新加载照片',
                onPressed: () => setState(() => _photo = widget.api.fetchPhoto(widget.path)),
                icon: const Icon(Icons.broken_image),
              );
            }
            return GestureDetector(
              onTap: () => _showPhoto(context, bytes),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.memory(
                  bytes,
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stack) => const Icon(Icons.broken_image),
                ),
              ),
            );
          },
        ),
      );
}

class _Timeline extends StatelessWidget {
  const _Timeline(this.logs);

  final List<OrderLog> logs;

  Widget _row(BuildContext context, int i) {
    final theme = Theme.of(context);
    final log = logs[i];
    final last = i == logs.length - 1;
    final actor = log.actorName;
    final when = formatFullTime(log.createdAt);
    final note = log.note;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 24,
            child: Column(
              children: [
                Container(
                  width: 10,
                  height: 10,
                  margin: const EdgeInsets.only(top: 5),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: last
                        ? theme.colorScheme.primary
                        : theme.colorScheme.outline,
                  ),
                ),
                if (!last)
                  Expanded(
                    child: Container(
                      width: 2,
                      color: theme.colorScheme.outlineVariant,
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    log.action,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  if (note != null && note.isNotEmpty) Text(note),
                  Text(
                    actor == null ? when : '$when · $actor',
                    style: TextStyle(
                      fontSize: 12,
                      color: theme.colorScheme.outline,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [for (var i = 0; i < logs.length; i++) _row(context, i)],
    );
  }
}

// 工单详情的正文：基本信息、照片、耗材、评价和进度时间线，三种角色共用
class OrderDetailBody extends StatelessWidget {
  const OrderDetailBody({super.key, required this.order, required this.api});

  final RepairOrder order;
  final ApiClient api;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final o = order;
    final worker = o.workerName == null
        ? '尚未分配'
        : '${o.workerName}${o.workerPhone == null ? '' : '（${o.workerPhone}）'}';
    final reporter =
        '${o.reporterName}${o.reporterPhone == null ? '' : '（${o.reporterPhone}）'}';
    final ai = o.aiCategory;
    final conf = o.aiConfidence;
    final lat = o.lat;
    final lng = o.lng;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        o.orderNo,
                        style: theme.textTheme.titleMedium,
                      ),
                    ),
                    StatusTag(o.status),
                  ],
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    Tag(o.category, theme.colorScheme.primary),
                    Tag(
                      priorityLabel(o.priority),
                      o.isUrgent ? Colors.red : Colors.grey,
                    ),
                    if (o.overdue) const Tag('已超时', Colors.red),
                    if (o.urgeCount > 0)
                      Tag('已督办 ${o.urgeCount} 次', Colors.orange),
                  ],
                ),
                const Divider(height: 24),
                _InfoRow('报修位置', o.location),
                _InfoRow('故障描述', o.description),
                _InfoRow('报修人', reporter),
                _InfoRow('维修人员', worker),
                _InfoRow('提交时间', formatFullTime(o.createdAt)),
                _InfoRow('处理时限', formatFullTime(o.dueAt)),
                if (o.doneAt != null)
                  _InfoRow('完成时间', formatFullTime(o.doneAt!)),
                if (lat != null && lng != null)
                  _InfoRow(
                    '报修定位',
                    '${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)}',
                  ),
                if (ai != null && conf != null)
                  _InfoRow(
                    '系统初步分类',
                    '$ai（置信度 ${(conf * 100).round()}%）${o.aiSummary == null || o.aiSummary!.isEmpty ? '' : '\n现场摘要：${o.aiSummary}'}',
                  ),
              ],
            ),
          ),
        ),
        if (o.reportPhotos.isNotEmpty)
          _Section('报修照片', PhotoStrip(photos: o.reportPhotos, api: api)),
        if (o.repairPhotos.isNotEmpty)
          _Section('维修结果照片', PhotoStrip(photos: o.repairPhotos, api: api)),
        if (o.materials.isNotEmpty)
          _Section(
            '维保耗材',
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final m in o.materials)
                  Text('${m.name} × ${m.quantity}${m.unit}'),
              ],
            ),
          ),
        if (o.review != null)
          _Section(
            '服务评价',
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    for (var i = 1; i <= 5; i++)
                      Icon(
                        i <= o.review!.rating ? Icons.star : Icons.star_border,
                        color: Colors.amber,
                      ),
                  ],
                ),
                if (o.review!.comment != null &&
                    o.review!.comment!.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Text(o.review!.comment!),
                ],
              ],
            ),
          ),
        _Section('进度', _Timeline(o.logs)),
      ],
    );
  }
}
