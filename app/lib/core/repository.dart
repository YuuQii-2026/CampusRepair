import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import 'package:campus_repair/core/api_client.dart';
import 'package:campus_repair/core/auth_state.dart';
import 'package:campus_repair/core/admin_models.dart';
import 'package:campus_repair/core/models.dart';

class LocalPhoto {
  const LocalPhoto(this.path, this.name);

  final String path;
  final String name;
}

class ClassifyResult {
  const ClassifyResult({required this.category, required this.confidence, required this.imageAnalyzed, this.summary = ''});

  factory ClassifyResult.fromJson(Map<String, dynamic> j) => ClassifyResult(
        category: j['category'] as String,
        confidence: (j['confidence'] as num).toDouble(),
        imageAnalyzed: j['imageAnalyzed'] == true,
        summary: (j['summary'] as String?) ?? '',
      );

  final String category;
  final double confidence;
  final bool imageAnalyzed;
  final String summary;
}

class NoticeList {
  const NoticeList(this.items, this.unread);

  final List<AppNotice> items;
  final int unread;
}

// 对后端接口的一层封装，页面只和这里打交道
class RepairRepository {
  const RepairRepository(this.api);

  final ApiClient api;

  static List<RepairOrder> _orders(Map<String, dynamic> res) => [
        for (final e in res['orders'] as List<dynamic>) RepairOrder.fromJson(e as Map<String, dynamic>),
      ];

  Future<List<RepairOrder>> _allOrders(String path) async {
    final byId = <int, RepairOrder>{};
    var offset = 0;
    while (true) {
      final response = await api.get(path, query: {'limit': 100, 'offset': offset});
      final orders = _orders(response);
      for (final order in orders) {
        byId[order.id] = order;
      }
      offset += orders.length;
      final total = response['total'];
      if (orders.isEmpty || total is! num || offset >= total) break;
    }
    return byId.values.toList();
  }

  static RepairOrder _order(Map<String, dynamic> res) => RepairOrder.fromJson(res['order'] as Map<String, dynamic>);

  Future<FormData> _form(Map<String, Object?> fields, List<LocalPhoto> photos) async {
    final form = FormData.fromMap({
      for (final e in fields.entries)
        if (e.value != null) e.key: e.value,
    });
    for (final p in photos) {
      form.files.add(MapEntry('photos', await MultipartFile.fromFile(p.path, filename: p.name)));
    }
    return form;
  }

  Future<RepairMeta> meta() async => RepairMeta.fromJson(await api.get('/meta'));

  Future<ClassifyResult> classify(
    String text,
    List<String> fileNames, {
    List<LocalPhoto> photos = const [],
  }) async {
    if (photos.isEmpty) {
      return ClassifyResult.fromJson(
        await api.post('/meta/classify', data: {'text': text, 'fileNames': fileNames}),
      );
    }
    final form = await _form({'text': text, 'fileNames': fileNames}, photos);
    return ClassifyResult.fromJson(await api.postForm('/meta/classify', form));
  }

  Future<List<RepairOrder>> myOrders() => _allOrders('/orders');

  Future<RepairOrder> orderDetail(int id) async => _order(await api.get('/orders/$id'));

  Future<RepairOrder> createOrder({
    required String description,
    required String priority,
    int? locationId,
    String? locationText,
    double? lat,
    double? lng,
    String? category,
    ClassifyResult? aiResult,
    List<LocalPhoto> photos = const [],
  }) async {
    final form = await _form({
      'description': description,
      'priority': priority,
      'locationId': locationId,
      'locationText': locationText,
      'lat': lat,
      'lng': lng,
      'category': category,
      'aiCategory': aiResult?.category,
      'aiConfidence': aiResult?.confidence,
      'aiSummary': aiResult?.summary,
      'aiImageAnalyzed': aiResult?.imageAnalyzed,
    }, photos);
    return _order(await api.postForm('/orders', form));
  }

  Future<RepairOrder> review(int id, int rating, String? comment) async =>
      _order(await api.post('/orders/$id/review', data: {'rating': rating, 'comment': comment}));

  Future<List<RepairOrder>> workerPool() => _allOrders('/worker/pool');

  Future<List<RepairOrder>> workerOrders() => _allOrders('/worker/orders');

  Future<RepairOrder> grab(int id) async => _order(await api.post('/worker/orders/$id/grab'));

  Future<RepairOrder> checkin(int id, {double? lat, double? lng}) async =>
      _order(await api.post('/worker/orders/$id/checkin', data: {'lat': lat, 'lng': lng}));

  Future<RepairOrder> uploadRepairPhotos(int id, List<LocalPhoto> photos) async {
    final form = await _form(const <String, Object?>{}, photos);
    return _order(await api.postForm('/worker/orders/$id/photos', form));
  }

  Future<RepairOrder> addMaterials(int id, List<Map<String, int>> items) async =>
      _order(await api.post('/worker/orders/$id/materials', data: {'items': items}));

  Future<RepairOrder> completeOrder(int id, String? note) async =>
      _order(await api.post('/worker/orders/$id/complete', data: {'note': note}));

  Future<List<RepairOrder>> adminOrders() => _allOrders('/admin/orders');

  Future<List<WorkerLoad>> adminWorkers() async {
    final res = await api.get('/admin/workers');
    return [for (final e in res['workers'] as List<dynamic>) WorkerLoad.fromJson(e as Map<String, dynamic>)];
  }

  Future<RepairOrder> adminReassign(int id, {required int workerId, required int previousWorkerId}) async =>
      _order(await api.post('/admin/orders/$id/reassign', data: {
        'workerId': workerId,
        'previousWorkerId': previousWorkerId,
      }));

  Future<RepairOrder> adminAssign(int id, {int? workerId}) async =>
      _order(await api.post('/admin/orders/$id/assign', data: {'workerId': ?workerId}));

  Future<RepairOrder> adminOpen(int id) async => _order(await api.post('/admin/orders/$id/open'));

  Future<RepairOrder> adminUrge(int id, String? note) async =>
      _order(await api.post('/admin/orders/$id/urge', data: {'note': note}));

  Future<AdminOverview> adminOverview() async => AdminOverview.fromJson(await api.get('/admin/stats/overview'));

  Future<List<DamageItem>> adminDamage(String by) async {
    final res = await api.get('/admin/stats/damage', query: {'by': by});
    return [for (final e in res['items'] as List<dynamic>) DamageItem.fromJson(e as Map<String, dynamic>)];
  }

  Future<List<WorkerStat>> adminWorkerStats() async {
    final res = await api.get('/admin/stats/workers');
    return [for (final e in res['workers'] as List<dynamic>) WorkerStat.fromJson(e as Map<String, dynamic>)];
  }

  Future<DashboardData> dashboard() async {
    final r = await (adminOverview(), adminDamage('building'), adminDamage('category'), adminDamage('month')).wait;
    return DashboardData(r.$1, r.$2, r.$3, r.$4);
  }

  Future<NoticeList> notifications() async {
    final res = await api.get('/notifications');
    return NoticeList(
      [for (final e in res['notifications'] as List<dynamic>) AppNotice.fromJson(e as Map<String, dynamic>)],
      (res['unread'] as num).toInt(),
    );
  }

  Future<void> markRead(int id) async {
    await api.post('/notifications/$id/read');
  }

  Future<void> markAllRead() async {
    await api.post('/notifications/read');
  }
}

extension RepairRepositoryContext on BuildContext {
  RepairRepository get repo => RepairRepository(Provider.of<AuthState>(this, listen: false).api);
}
