import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:campus_repair/core/api_client.dart';
import 'package:campus_repair/core/models.dart';

Future<bool> showMaterialsSheet(
  BuildContext context, {
  required List<MaterialInfo> materials,
  required Future<void> Function(List<Map<String, int>> items) onSubmit,
}) async {
  return await showModalBottomSheet<bool>(
        context: context,
        useSafeArea: true,
        isScrollControlled: true,
        isDismissible: false,
        enableDrag: false,
        builder: (_) =>
            MaterialsSheet(materials: materials, onSubmit: onSubmit),
      ) ??
      false;
}

class MaterialsSheet extends StatefulWidget {
  const MaterialsSheet({
    super.key,
    required this.materials,
    required this.onSubmit,
  });

  final List<MaterialInfo> materials;
  final Future<void> Function(List<Map<String, int>> items) onSubmit;

  @override
  State<MaterialsSheet> createState() => _MaterialsSheetState();
}

class _MaterialsSheetState extends State<MaterialsSheet> {
  final _search = TextEditingController();
  final Map<int, TextEditingController> _controllers = {};
  final Map<int, int> _qty = {};
  bool _selectedOnly = false;
  bool _busy = false;
  bool _allowClose = false;
  bool _confirming = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    for (final material in widget.materials) {
      _controllers[material.id] = TextEditingController(text: '0');
    }
  }

  @override
  void dispose() {
    _search.dispose();
    for (final controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _quantity(int id, int value, {bool updateText = false}) {
    setState(() {
      if (value <= 0) {
        _qty.remove(id);
      } else {
        _qty[id] = value.clamp(1, 999);
      }
      _error = null;
      if (updateText) {
        final text = '${_qty[id] ?? 0}';
        _controllers[id]!.value = TextEditingValue(
          text: text,
          selection: TextSelection.collapsed(offset: text.length),
        );
      }
    });
  }

  void _finish(bool saved) {
    setState(() => _allowClose = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.pop(context, saved);
    });
  }

  Future<void> _close() async {
    if (_busy || _confirming || _allowClose) return;
    FocusScope.of(context).unfocus();
    if (_qty.isNotEmpty) {
      _confirming = true;
      final discard = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('放弃本次耗材登记？'),
          content: const Text('已选数量尚未提交，返回后将清空。'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('继续编辑'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('放弃登记'),
            ),
          ],
        ),
      );
      _confirming = false;
      if (discard != true || !mounted) return;
    }
    if (mounted) _finish(false);
  }

  Future<void> _submit() async {
    if (_busy || _qty.isEmpty) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onSubmit([
        for (final entry in _qty.entries)
          {'materialId': entry.key, 'quantity': entry.value},
      ]);
      if (mounted) _finish(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = error is ApiException ? error.message : '登记失败，请检查网络后重试';
      });
    }
  }

  Widget _material(MaterialInfo material) {
    final quantity = _qty[material.id] ?? 0;
    final scheme = Theme.of(context).colorScheme;
    return Card(
      color: quantity > 0
          ? scheme.primaryContainer.withValues(alpha: 0.35)
          : null,
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(material.name, style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(child: Text('数量（${material.unit}）')),
                IconButton(
                  tooltip: '减少${material.name}',
                  onPressed: _busy || quantity == 0
                      ? null
                      : () => _quantity(
                          material.id,
                          quantity - 1,
                          updateText: true,
                        ),
                  icon: const Icon(Icons.remove_circle_outline),
                ),
                SizedBox(
                  width: 64,
                  child: TextField(
                    key: ValueKey('material-qty-${material.id}'),
                    controller: _controllers[material.id],
                    enabled: !_busy,
                    textAlign: TextAlign.center,
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.done,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(3),
                    ],
                    decoration: InputDecoration(
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 12,
                      ),
                      labelText: '${material.unit}数',
                    ),
                    onTap: () {
                      final controller = _controllers[material.id]!;
                      controller.selection = TextSelection(
                        baseOffset: 0,
                        extentOffset: controller.text.length,
                      );
                    },
                    onChanged: (text) =>
                        _quantity(material.id, int.tryParse(text) ?? 0),
                    onSubmitted: (_) =>
                        _quantity(material.id, quantity, updateText: true),
                  ),
                ),
                IconButton(
                  tooltip: '增加${material.name}',
                  onPressed: _busy || quantity >= 999
                      ? null
                      : () => _quantity(
                          material.id,
                          quantity + 1,
                          updateText: true,
                        ),
                  icon: const Icon(Icons.add_circle_outline),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final query = _search.text.trim().toLowerCase();
    final materials = widget.materials.where((material) {
      return material.name.toLowerCase().contains(query) &&
          (!_selectedOnly || _qty.containsKey(material.id));
    }).toList();
    return PopScope<bool>(
      canPop: _allowClose,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: AnimatedPadding(
        duration: const Duration(milliseconds: 180),
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: MediaQuery.sizeOf(context).height * 0.88,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 8, 0),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '登记维保耗材',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                      IconButton(
                        tooltip: '关闭耗材登记',
                        onPressed: _busy ? null : _close,
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: TextField(
                    controller: _search,
                    enabled: !_busy,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: '搜索耗材名称',
                      prefixIcon: const Icon(Icons.search),
                      isDense: true,
                      suffixIcon: query.isEmpty
                          ? null
                          : IconButton(
                              tooltip: '清空搜索',
                              onPressed: () => setState(_search.clear),
                              icon: const Icon(Icons.close),
                            ),
                    ),
                  ),
                ),
                Expanded(
                  child: ListView.builder(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.only(bottom: 8),
                    itemCount:
                        (materials.isEmpty ? 1 : materials.length) +
                        (_error == null ? 0 : 1),
                    itemBuilder: (_, index) {
                      if (_error != null && index == 0) {
                        return Padding(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                          child: Text(
                            '$_error，已保留所选数量',
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        );
                      }
                      if (materials.isEmpty) {
                        return Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            widget.materials.isEmpty
                                ? '暂无可登记耗材，请联系管理员添加'
                                : (_selectedOnly
                                      ? '当前没有匹配的已选耗材'
                                      : '没有找到匹配的耗材，换个名称试试'),
                            textAlign: TextAlign.center,
                          ),
                        );
                      }
                      return _material(
                        materials[index - (_error == null ? 0 : 1)],
                      );
                    },
                  ),
                ),
                const Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(child: Text('已选 ${_qty.length} 种耗材')),
                          TextButton(
                            onPressed: _busy
                                ? null
                                : () => setState(
                                    () => _selectedOnly = !_selectedOnly,
                                  ),
                            child: Text(_selectedOnly ? '查看全部' : '只看已选'),
                          ),
                        ],
                      ),
                      FilledButton.icon(
                        onPressed: _busy || _qty.isEmpty ? null : _submit,
                        icon: _busy
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.check),
                        label: Text(
                          _busy
                              ? '正在登记…'
                              : (_qty.isEmpty
                                    ? '请选择耗材和数量'
                                    : '确认登记（${_qty.length} 种）'),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
