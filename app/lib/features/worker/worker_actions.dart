import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'package:campus_repair/core/api_client.dart';
import 'package:campus_repair/core/location_helper.dart';
import 'package:campus_repair/core/models.dart';
import 'package:campus_repair/core/repository.dart';
import 'package:campus_repair/features/worker/materials_sheet.dart';
import 'package:campus_repair/shared/ui_helpers.dart';

// 维修人员在工单详情页底部的操作区：按工单状态显示抢单、现场签到，或上传结果照片、登记耗材、完工
class WorkerActions extends StatefulWidget {
  const WorkerActions({super.key, required this.order, required this.reload});

  final RepairOrder order;
  final Future<void> Function() reload;

  @override
  State<WorkerActions> createState() => _WorkerActionsState();
}

class _WorkerActionsState extends State<WorkerActions> {
  bool _busy = false;

  Future<void> _run(Future<void> Function() action, {String? success}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      if (!mounted) return;
      if (success != null) toast(context, success);
      await widget.reload();
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _grab() {
    final repo = context.repo;
    final id = widget.order.id;
    return _run(() async {
      await repo.grab(id);
    }, success: '抢单成功，请尽快前往现场签到');
  }

  Future<void> _checkin() async {
    if (_busy) return;
    final repo = context.repo;
    final id = widget.order.id;
    setState(() => _busy = true);
    GeoPoint? point;
    LocationException? problem;
    try {
      point = await currentPoint();
    } on LocationException catch (e) {
      problem = e;
    } catch (_) {
      problem = const LocationException('手机暂未返回位置信息，请检查定位设置');
    }
    if (!mounted) return;
    setState(() => _busy = false);
    if (problem != null) {
      final action = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('暂未获取到位置'),
          content: Text('${problem!.message}。不附定位的签到会在工单进度里注明。'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('取消'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'settings'),
              child: const Text('打开设置'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'continue'),
              child: const Text('不附定位签到'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, 'retry'),
              child: const Text('重新定位'),
            ),
          ],
        ),
      );
      if (!mounted) return;
      if (action == 'retry') return _checkin();
      if (action == 'settings') {
        try {
          final opened = await problem.openSettings();
          if (!opened && mounted) toast(context, '请从手机设置中打开定位服务和应用定位权限');
        } catch (_) {
          if (mounted) toast(context, '请从手机设置中打开定位服务和应用定位权限');
        }
        return;
      }
      if (action != 'continue') return;
    }
    final lat = point?.lat;
    final lng = point?.lng;
    await _run(() async {
      await repo.checkin(id, lat: lat, lng: lng);
    }, success: '签到成功，开始维修');
  }

  Future<void> _uploadPhoto() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      useSafeArea: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('拍照'),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('从相册选择'),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source == null || !mounted) return;
    XFile? file;
    try {
      file = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1600,
        imageQuality: 80,
      );
    } catch (_) {
      if (mounted) toast(context, '无法打开相机或相册，请检查权限');
      return;
    }
    if (file == null || !mounted) return;
    final picked = file;
    final repo = context.repo;
    final id = widget.order.id;
    await _run(() async {
      await repo.uploadRepairPhotos(id, [LocalPhoto(picked.path, picked.name)]);
    }, success: '维修结果照片已上传');
  }

  Future<void> _materials() async {
    if (_busy) return;
    final repo = context.repo;
    final id = widget.order.id;
    setState(() => _busy = true);
    try {
      final meta = await repo.meta();
      if (!mounted) return;
      final saved = await showMaterialsSheet(
        context,
        materials: meta.materials,
        onSubmit: (items) async {
          await repo.addMaterials(id, items);
        },
      );
      if (saved && mounted) {
        toast(context, '耗材已登记');
        await widget.reload();
      }
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _complete() async {
    if (widget.order.repairPhotos.isEmpty) {
      toast(context, '请先上传维修结果照片');
      return;
    }
    final note = await showDialog<String>(
      context: context,
      builder: (_) => const _CompleteDialog(),
    );
    if (note == null || !mounted) return;
    final repo = context.repo;
    final id = widget.order.id;
    await _run(() async {
      await repo.completeOrder(id, note.isEmpty ? null : note);
    }, success: '已提交完工，等待报修人评价');
  }

  @override
  Widget build(BuildContext context) {
    switch (widget.order.status) {
      case 'open':
        return FilledButton.icon(
          onPressed: _busy ? null : _grab,
          icon: const Icon(Icons.flash_on),
          label: Text(_busy ? '接单中…' : '接单'),
        );
      case 'assigned':
        return FilledButton.icon(
          onPressed: _busy ? null : _checkin,
          icon: const Icon(Icons.pin_drop_outlined),
          label: Text(_busy ? '正在处理…' : '现场签到'),
        );
      case 'processing':
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_busy)
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: LinearProgressIndicator(),
              ),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _busy ? null : _uploadPhoto,
                    icon: const Icon(Icons.add_a_photo_outlined),
                    label: const Text('结果照片'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _busy ? null : _materials,
                    icon: const Icon(Icons.inventory_2_outlined),
                    label: const Text('登记耗材'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: _busy ? null : _complete,
              icon: const Icon(Icons.task_alt),
              label: const Text('提交完工'),
            ),
          ],
        );
      default:
        return const SizedBox.shrink();
    }
  }
}

class _CompleteDialog extends StatefulWidget {
  const _CompleteDialog();

  @override
  State<_CompleteDialog> createState() => _CompleteDialogState();
}

class _CompleteDialogState extends State<_CompleteDialog> {
  final _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('确认完工'),
      content: TextField(
        controller: _note,
        maxLines: 3,
        maxLength: 300,
        decoration: const InputDecoration(hintText: '维修说明（选填），例如：更换了水龙头'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _note.text.trim()),
          child: const Text('确认完工'),
        ),
      ],
    );
  }
}
