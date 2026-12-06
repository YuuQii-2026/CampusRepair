import 'package:flutter_test/flutter_test.dart';

import 'package:campus_repair/core/admin_models.dart';
import 'package:campus_repair/core/api_client.dart';
import 'package:campus_repair/core/labels.dart';
import 'package:campus_repair/core/models.dart';

void main() {
  group('ApiClient.normalizeBaseUrl', () {
    test('空输入回到默认地址', () {
      expect(ApiClient.normalizeBaseUrl('   '), kDefaultBaseUrl);
    });

    test('缺少协议时补 http://，并去掉末尾的斜杠', () {
      expect(ApiClient.normalizeBaseUrl('192.168.1.5:3000/'), 'http://192.168.1.5:3000');
      expect(ApiClient.normalizeBaseUrl('https://example.com//'), 'https://example.com');
    });
  });

  group('RepairOrder.fromJson', () {
    final base = <String, dynamic>{
      'id': 7,
      'order_no': 'R202611020007',
      'status': 'processing',
      'priority': 'urgent',
      'category': '水电',
      'description': '水龙头漏水',
      'location': '1号宿舍楼 101',
      'lat': null,
      'lng': null,
      'ai_category': '水电',
      'ai_confidence': 0.6,
      'overdue': 1,
      'urge_count': 2,
      'created_at': 1793600000000,
      'due_at': 1793607200000,
      'assigned_at': 1793600600000,
      'started_at': null,
      'done_at': null,
      'reporter_name': '张同学',
      'reporter_phone': '13800000001',
      'worker_id': 3,
      'worker_name': '王师傅',
      'worker_phone': null,
      'photo_count': 1,
    };

    test('列表接口的返回（没有 photos、logs、materials、review）按空处理', () {
      final o = RepairOrder.fromJson(base);
      expect(o.orderNo, 'R202611020007');
      expect(o.isUrgent, isTrue);
      expect(o.overdue, isTrue);
      expect(o.isActive, isTrue);
      expect(o.lat, isNull);
      expect(o.workerName, '王师傅');
      expect(o.photos, isEmpty);
      expect(o.logs, isEmpty);
      expect(o.materials, isEmpty);
      expect(o.review, isNull);
      expect(o.dueAt.millisecondsSinceEpoch, 1793607200000);
    });

    test('详情接口的返回：照片按报修和维修结果区分，时间线、耗材、评价都能解析', () {
      final o = RepairOrder.fromJson({
        ...base,
        'status': 'reviewed',
        'overdue': 0,
        'priority': 'normal',
        'photos': [
          {'id': 1, 'kind': 'report', 'url': '/uploads/a.jpg', 'created_at': 1},
          {'id': 2, 'kind': 'repair', 'url': '/uploads/b.jpg', 'created_at': 2},
        ],
        'logs': [
          {'id': 1, 'action': '提交报修', 'note': '水电 · 普通', 'created_at': 1793600000000, 'actor_name': '张同学'},
          {'id': 2, 'action': '工单超时', 'note': null, 'created_at': 1793607300000, 'actor_name': null},
        ],
        'materials': [
          {'name': '水龙头', 'unit': '个', 'quantity': 2},
        ],
        'review': {'rating': 5, 'comment': null, 'created_at': 3},
      });
      expect(o.isUrgent, isFalse);
      expect(o.overdue, isFalse);
      expect(o.isActive, isFalse);
      expect(o.reportPhotos.map((p) => p.url), ['/uploads/a.jpg']);
      expect(o.repairPhotos.map((p) => p.url), ['/uploads/b.jpg']);
      expect(o.logs.length, 2);
      expect(o.logs.last.actorName, isNull);
      expect(o.materials.single.quantity, 2);
      expect(o.review?.rating, 5);
      expect(o.review?.comment, isNull);
    });
  });

  group('管理端模型', () {
    test('AdminOverview：没有评价时 avgRating 为空，缺失的状态按 0 计', () {
      final o = AdminOverview.fromJson({
        'total': 3,
        'byStatus': {'pending': 2, 'done': 1},
        'todayNew': 1,
        'overdueActive': 0,
        'overdueTotal': 1,
        'avgRating': null,
      });
      expect(o.count('pending'), 2);
      expect(o.count('processing'), 0);
      expect(o.avgRating, isNull);
      expect(o.overdueTotal, 1);
    });

    test('WorkerStat：没有完成记录和签到记录时可空字段为空，超时率读取后端的值', () {
      final w = WorkerStat.fromJson({
        'id': 5,
        'name': '陈师傅',
        'skill': '网络,空调',
        'done_count': 0,
        'active_count': 1,
        'avg_minutes': null,
        'avg_rating': null,
        'overdue_count': 1,
        'overdue_rate': 1,
        'checkin_count': 0,
        'checkin_days': 0,
        'last_checkin': null,
      });
      expect(w.avgMinutes, isNull);
      expect(w.avgRating, isNull);
      expect(w.lastCheckin, isNull);
      expect(w.overdueRate, 1.0);
    });

    test('WorkerLoad.skills 按逗号拆分并去掉空项', () {
      final w = WorkerLoad.fromJson({'id': 3, 'name': '王师傅', 'phone': null, 'skill': '水电, 照明,', 'active_count': 2});
      expect(w.skills, ['水电', '照明']);
      expect(WorkerLoad.fromJson({'id': 4, 'name': '无专长', 'skill': null, 'active_count': 0}).skills, isEmpty);
    });
  });

  group('显示文案', () {
    test('状态和优先级的中文名称，未知状态原样显示', () {
      expect(statusLabel('pending'), '待派单');
      expect(statusLabel('open'), '工单广场');
      expect(statusLabel('processing'), '处理中');
      expect(statusLabel('whatever'), 'whatever');
      expect(priorityLabel('urgent'), '紧急');
      expect(priorityLabel('normal'), '普通');
    });
  });
}
