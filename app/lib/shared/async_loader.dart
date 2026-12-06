import 'package:flutter/material.dart';

import 'package:campus_repair/core/api_client.dart';
import 'package:campus_repair/shared/ui_helpers.dart';

// 进入时加载一次数据：加载中显示转圈，失败显示错误和重试；已有数据后再刷新失败只提示，不清空页面
class AsyncLoader<T> extends StatefulWidget {
  const AsyncLoader({super.key, required this.load, required this.builder, this.title});

  final Future<T> Function() load;
  final Widget Function(BuildContext context, T data, Future<void> Function() reload) builder;

  // 不为空时，加载中和出错状态会套一个带标题栏的 Scaffold，方便用户返回
  final String? title;

  @override
  State<AsyncLoader<T>> createState() => _AsyncLoaderState<T>();
}

class _AsyncLoaderState<T> extends State<AsyncLoader<T>> {
  T? _data;
  bool _hasData = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    try {
      final data = await widget.load();
      if (!mounted) return;
      setState(() {
        _data = data;
        _hasData = true;
        _error = null;
      });
    } on ApiException catch (e) {
      _fail(e.message);
    } catch (_) {
      _fail('加载失败，请稍后重试');
    }
  }

  void _fail(String message) {
    if (!mounted) return;
    if (_hasData) {
      toast(context, message);
    } else {
      setState(() => _error = message);
    }
  }

  Widget _frame(Widget child) {
    final title = widget.title;
    if (title == null) return child;
    return Scaffold(appBar: AppBar(title: Text(title)), body: child);
  }

  @override
  Widget build(BuildContext context) {
    if (_hasData) return widget.builder(context, _data as T, reload);
    if (_error != null) {
      return _frame(
        Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(_error!, textAlign: TextAlign.center),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: () {
                    setState(() => _error = null);
                    reload();
                  },
                  child: const Text('重试'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return _frame(const Center(child: CircularProgressIndicator()));
  }
}
