import 'dart:io';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:speech_to_text/speech_to_text.dart';

import 'package:campus_repair/core/api_client.dart';
import 'package:campus_repair/core/labels.dart';
import 'package:campus_repair/core/location_helper.dart';
import 'package:campus_repair/core/models.dart';
import 'package:campus_repair/core/repository.dart';
import 'package:campus_repair/shared/ui_helpers.dart';

class NewReportPage extends StatefulWidget {
  const NewReportPage({super.key});

  @override
  State<NewReportPage> createState() => _NewReportPageState();
}

class _NewReportPageState extends State<NewReportPage>
    with SingleTickerProviderStateMixin {
  static const _other = '__other__';
  static const _maxPhotos = 3;

  final _desc = TextEditingController();
  final _locationText = TextEditingController();
  final _picker = ImagePicker();
  final _speech = SpeechToText();

  RepairMeta? _meta;
  String? _metaError;
  String? _building;
  int? _roomId;
  GeoPoint? _point;
  bool _locating = false;
  LocationException? _locationProblem;
  final List<XFile> _photos = [];
  String? _category;
  ClassifyResult? _ai;
  bool _classifying = false;
  String _priority = 'normal';
  bool _speechReady = false;
  bool _listening = false;
  bool _submitting = false;
  late final AnimationController _pageAnimation;
  late final AnimationController _locationAnimation;

  Animation<double> _entry(double start, double end) => CurvedAnimation(
        parent: _pageAnimation,
        curve: Interval(start, end, curve: Curves.easeOutCubic),
      );

  Widget _animatedEntry(int index, Widget child) {
    final start = (index * 0.08).clamp(0.0, 0.48);
    final end = (start + 0.52).clamp(0.52, 1.0);
    final animation = _entry(start, end);
    return FadeTransition(
      opacity: animation,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0, 0.045),
          end: Offset.zero,
        ).animate(animation),
        child: child,
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _pageAnimation = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 720),
    )..forward();
    _locationAnimation = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _loadMeta();
  }

  @override
  void dispose() {
    _speech.cancel();
    _pageAnimation.dispose();
    _locationAnimation.dispose();
    _desc.dispose();
    _locationText.dispose();
    super.dispose();
  }

  Future<void> _loadMeta() async {
    final repo = context.repo;
    setState(() => _metaError = null);
    try {
      final meta = await repo.meta();
      if (mounted) setState(() => _meta = meta);
    } on ApiException catch (e) {
      if (mounted) setState(() => _metaError = e.message);
    }
  }

  Future<void> _addPhoto(ImageSource source) async {
    if (_photos.length >= _maxPhotos) return;
    try {
      final x = await _picker.pickImage(
        source: source,
        maxWidth: 1600,
        imageQuality: 80,
      );
      if (x != null && mounted) setState(() => _photos.add(x));
    } catch (_) {
      if (mounted) {
        toast(
          context,
          source == ImageSource.camera ? '无法打开相机，请检查相机权限' : '无法打开相册，请检查存储权限',
        );
      }
    }
  }

  Future<void> _locate() async {
    if (_locating) return;
    setState(() {
      _locating = true;
      _point = null;
      _locationProblem = null;
    });
    _locationAnimation.repeat();
    try {
      final p = await currentPoint();
      if (mounted) setState(() => _point = p);
    } on LocationException catch (e) {
      if (mounted) setState(() => _locationProblem = e);
    } catch (_) {
      if (mounted) {
        setState(
          () =>
              _locationProblem = const LocationException('手机暂未返回位置，请检查定位设置后重试'),
        );
      }
    } finally {
      _locationAnimation.stop();
      _locationAnimation.reset();
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _openLocationSettings() async {
    try {
      final opened = await _locationProblem?.openSettings() ?? false;
      if (!opened && mounted) toast(context, '请从手机设置中打开定位服务和应用定位权限');
    } catch (_) {
      if (mounted) toast(context, '请从手机设置中打开定位服务和应用定位权限');
    }
  }

  Future<void> _toggleVoice() async {
    if (_listening) {
      await _speech.stop();
      if (mounted) setState(() => _listening = false);
      return;
    }
    if (!_speechReady) {
      try {
        _speechReady = await _speech.initialize(
          onError: (e) {
            if (mounted) setState(() => _listening = false);
          },
          onStatus: (s) {
            if ((s == 'done' || s == 'notListening') && mounted) {
              setState(() => _listening = false);
            }
          },
        );
      } catch (_) {
        _speechReady = false;
      }
      if (!_speechReady) {
        if (mounted) toast(context, '当前设备不支持语音识别，请直接输入文字');
        return;
      }
    }
    final base = _desc.text;
    setState(() => _listening = true);
    await _speech.listen(
      listenOptions: SpeechListenOptions(
        localeId: 'zh_CN',
        partialResults: true,
      ),
      onResult: (r) {
        final text = '$base${r.recognizedWords}';
        _desc.value = TextEditingValue(
          text: text,
          selection: TextSelection.collapsed(offset: text.length),
        );
        if (mounted) setState(() {});
      },
    );
  }

  Future<void> _classify() async {
    final text = _desc.text.trim();
    if (text.isEmpty && _photos.isEmpty) {
      toast(context, '请先填写故障描述或添加照片');
      return;
    }
    final repo = context.repo;
    setState(() => _classifying = true);
    try {
      final r = await repo.classify(
        text,
        [for (final x in _photos) x.name],
        photos: [for (final x in _photos) LocalPhoto(x.path, x.name)],
      );
      if (!mounted) return;
      setState(() {
        _ai = r;
        _category = r.category;
      });
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message);
    } finally {
      if (mounted) setState(() => _classifying = false);
    }
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final desc = _desc.text.trim();
    if (desc.length < 2) {
      toast(context, '请描述一下故障情况（至少 2 个字）');
      return;
    }
    int? roomId;
    String? locText;
    if (_building == null) {
      toast(context, '请选择报修位置');
      return;
    } else if (_building == _other) {
      locText = _locationText.text.trim();
      if (locText.isEmpty) {
        toast(context, '请填写具体位置');
        return;
      }
    } else {
      roomId = _roomId;
      if (roomId == null) {
        toast(context, '请选择房间');
        return;
      }
    }
    final repo = context.repo;
    final point = _point;
    FocusScope.of(context).unfocus();
    setState(() => _submitting = true);
    try {
      final order = await repo.createOrder(
        description: desc,
        priority: _priority,
        locationId: roomId,
        locationText: locText,
        lat: point?.lat,
        lng: point?.lng,
        category: _category,
        aiResult: _ai,
        photos: [for (final x in _photos) LocalPhoto(x.path, x.name)],
      );
      if (!mounted) return;
      toast(context, '报修已提交，单号 ${order.orderNo}');
      context.pushReplacement('/reporter/order/${order.id}');
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Widget _card(String title, List<Widget> children) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      ),
    );
  }

  Widget _locationCard(RepairMeta meta) {
    final building = _building;
    final rooms = (building == null || building == _other)
        ? const <RoomInfo>[]
        : meta.buildings.firstWhere((b) => b.name == building).rooms;
    return _card('报修位置', [
      DropdownButtonFormField<String>(
        initialValue: _building,
        decoration: const InputDecoration(
          labelText: '楼栋 / 区域',
          prefixIcon: Icon(Icons.apartment),
        ),
        items: [
          for (final b in meta.buildings)
            DropdownMenuItem(value: b.name, child: Text(b.name)),
          const DropdownMenuItem(value: _other, child: Text('其他位置（手动填写）')),
        ],
        onChanged: (v) => setState(() {
          _building = v;
          _roomId = null;
        }),
      ),
      if (building != null && building != _other) ...[
        const SizedBox(height: 12),
        DropdownButtonFormField<int>(
          key: ValueKey(building),
          initialValue: _roomId,
          decoration: const InputDecoration(
            labelText: '房间',
            prefixIcon: Icon(Icons.meeting_room_outlined),
          ),
          items: [
            for (final r in rooms)
              DropdownMenuItem(value: r.id, child: Text(r.room)),
          ],
          onChanged: (v) => setState(() => _roomId = v),
        ),
      ],
      if (building == _other) ...[
        const SizedBox(height: 12),
        TextField(
          controller: _locationText,
          maxLength: 100,
          decoration: const InputDecoration(
            labelText: '具体位置',
            hintText: '例如：操场东侧看台',
            prefixIcon: Icon(Icons.place_outlined),
          ),
        ),
      ],
      const SizedBox(height: 8),
      Wrap(
        spacing: 12,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          OutlinedButton.icon(
            onPressed: _locating ? null : _locate,
            icon: _locating
                ? RotationTransition(
                    turns: _locationAnimation,
                    child: const Icon(Icons.my_location, size: 18),
                  )
                : const Icon(Icons.my_location),
            label: Text(
              _locating ? '正在获取位置…' : (_point == null ? '获取当前定位' : '重新定位'),
            ),
          ),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 260),
            child: Text(
              _point == null ? '定位选填，不影响提交' : '已定位 ${_point!.text}',
              key: ValueKey(_point?.text ?? 'empty'),
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
      if (_locationProblem != null) ...[
        const SizedBox(height: 8),
        Text(
          _locationProblem!.message,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
        TextButton.icon(
          onPressed: _openLocationSettings,
          icon: const Icon(Icons.settings_outlined),
          label: const Text('打开定位设置'),
        ),
      ],
    ]);
  }

  Widget _descCard() {
    return _card('故障描述', [
      TextField(
        controller: _desc,
        maxLines: 4,
        maxLength: 500,
        decoration: InputDecoration(
          hintText: '请描述故障情况，也可以点右下角麦克风语音输入',
          suffixIcon: IconButton(
            tooltip: _listening ? '停止语音输入' : '语音输入',
            icon: Icon(
              _listening ? Icons.mic : Icons.mic_none,
              color: _listening ? Colors.red : null,
            ),
            onPressed: _toggleVoice,
          ),
        ),
      ),
      if (_listening)
        const Text('正在听，请说话…', style: TextStyle(color: Colors.red)),
    ]);
  }

  Widget _photoCard() {
    return _card('现场照片（最多 $_maxPhotos 张）', [
      AnimatedSize(
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          child: Wrap(
            key: ValueKey(_photos.map((x) => x.path).join('|')),
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var i = 0; i < _photos.length; i++)
                Stack(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: Image.file(
                        File(_photos[i].path),
                        width: 88,
                        height: 88,
                        fit: BoxFit.cover,
                      ),
                    ),
                    Positioned(
                      right: 0,
                      top: 0,
                      child: GestureDetector(
                        onTap: () => setState(() => _photos.removeAt(i)),
                        child: const CircleAvatar(
                          radius: 11,
                          backgroundColor: Colors.black54,
                          child: Icon(Icons.close, size: 14, color: Colors.white),
                        ),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
      if (_photos.isNotEmpty) const SizedBox(height: 8),
      Row(
        children: [
          OutlinedButton.icon(
            onPressed: _photos.length >= _maxPhotos
                ? null
                : () => _addPhoto(ImageSource.camera),
            icon: const Icon(Icons.photo_camera_outlined),
            label: const Text('拍照'),
          ),
          const SizedBox(width: 8),
          OutlinedButton.icon(
            onPressed: _photos.length >= _maxPhotos
                ? null
                : () => _addPhoto(ImageSource.gallery),
            icon: const Icon(Icons.photo_library_outlined),
            label: const Text('相册'),
          ),
        ],
      ),
    ]);
  }

  Widget _categoryCard(RepairMeta meta) {
    final ai = _ai;
    return _card('故障类别', [
      Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final c in meta.categories)
            ChoiceChip(
              avatar: Icon(categoryIcon(c), size: 16),
              label: Text(c),
              selected: _category == c,
              onSelected: (_) => setState(() => _category = c),
            ),
        ],
      ),
      const SizedBox(height: 8),
      TextButton.icon(
        onPressed: _classifying ? null : _classify,
        icon: _classifying
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.auto_awesome),
        label: const Text('智能识别类别'),
      ),
      Text(
        ai == null
            ? '可添加现场照片后点击“智能识别类别”，系统会结合照片和描述给出初步分类。'
            : '系统初步判断：${ai.category}（置信度 ${(ai.confidence * 100).round()}%）。${ai.imageAnalyzed ? '已结合现场照片和文字描述分析。' : '当前使用文字规则。'}${ai.summary.isEmpty ? '' : '\n现场摘要：${ai.summary}'} 请自行核对类别。',
        style: TextStyle(
          fontSize: 12,
          color: Theme.of(context).colorScheme.outline,
        ),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final meta = _meta;
    if (meta == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('新建报修')),
        body: Center(
          child: _metaError == null
              ? const CircularProgressIndicator()
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(_metaError!),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: _loadMeta,
                      child: const Text('重试'),
                    ),
                  ],
                ),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('新建报修')),
      body: AbsorbPointer(
        absorbing: _submitting,
        child: ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
          children: [
            _animatedEntry(0, _locationCard(meta)),
            _animatedEntry(1, _descCard()),
            _animatedEntry(2, _photoCard()),
            _animatedEntry(3, _categoryCard(meta)),
            _animatedEntry(4, _card('紧急程度', [
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(
                    value: 'normal',
                    label: Text('普通'),
                    icon: Icon(Icons.schedule),
                  ),
                  ButtonSegment(
                    value: 'urgent',
                    label: Text('紧急'),
                    icon: Icon(Icons.priority_high),
                  ),
                ],
                selected: {_priority},
                onSelectionChanged: (s) => setState(() => _priority = s.first),
              ),
            ])),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          onPressed: _submitting ? null : _submit,
          icon: _submitting
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.send_outlined),
          label: Text(_submitting ? '正在提交，请稍候…' : '提交报修'),
        ),
      ),
    );
  }
}
