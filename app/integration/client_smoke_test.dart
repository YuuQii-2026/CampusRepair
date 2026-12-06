// 客户端联调：用 App 里真正的接口层（ApiClient 加 RepairRepository）连真实后端，走一遍完整业务。
// 需要先启动后端，地址由环境变量 SMOKE_BASE_URL 指定，默认 http://127.0.0.1:3919，数据库建议用临时文件。
// 这个文件在 integration 目录里，默认的 flutter test 不会跑它，单独运行：flutter test integration/client_smoke_test.dart
import 'dart:io';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:campus_repair/core/api_client.dart';
import 'package:campus_repair/core/repository.dart';

final String base = Platform.environment['SMOKE_BASE_URL'] ?? 'http://127.0.0.1:3919';

Future<RepairRepository> loginAs(String username) async {
  final api = ApiClient(baseUrl: base);
  final res = await api.post('/auth/login', data: {'username': username, 'password': '123456'});
  api.token = res['token'] as String;
  return RepairRepository(api);
}

Matcher apiStatus(int status) => throwsA(isA<ApiException>().having((e) => e.status, 'status', status));

void main() {
  late File photo;

  setUpAll(() async {
    photo = File('${Directory.systemTemp.path}/water_leak.png');
    await photo.writeAsBytes(base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+aN1kAAAAASUVORK5CYII='));
  });

  test('报修 → 智能派单 → 签到 → 结果照片 → 耗材 → 完工 → 评价', () async {
    final student = await loginAs('student1');
    final worker = await loginAs('worker1');
    final admin = await loginAs('admin');

    final meta = await student.meta();
    expect(meta.categories, contains('水电'));
    final roomId = meta.buildings.first.rooms.first.id;

    final ai = await student.classify('水龙头漏水', ['water_leak.jpg']);
    expect(ai.category, '水电');
    expect(ai.imageAnalyzed, isFalse);

    final created = await student.createOrder(
      description: '宿舍水龙头漏水，地上都是水',
      priority: 'urgent',
      locationId: roomId,
      lat: 30.5,
      lng: 114.3,
      photos: [LocalPhoto(photo.path, 'water_leak.png')],
    );
    expect(created.status, 'open');
    expect(created.isUrgent, isTrue);
    expect(created.category, '水电');
    expect(created.reportPhotos.length, 1);

    final path = created.reportPhotos.first.url;
    final anonymous = ApiClient(baseUrl: base);
    await expectLater(anonymous.fetchPhoto(path), apiStatus(401));
    expect(await student.api.fetchPhoto(path), orderedEquals(await photo.readAsBytes()));

    // 越权访问被拒绝
    await expectLater(student.adminOrders(), apiStatus(403));
    await expectLater(student.workerPool(), apiStatus(403));
    await expectLater(worker.adminOrders(), apiStatus(403));

    final assigned = await admin.adminAssign(created.id);
    expect(assigned.status, 'assigned');
    expect(assigned.workerName, '王师傅');

    final mine = await worker.workerOrders();
    expect(mine.any((x) => x.id == created.id), isTrue);

    var o = await worker.checkin(created.id, lat: 30.5, lng: 114.3);
    expect(o.status, 'processing');
    o = await worker.uploadRepairPhotos(created.id, [LocalPhoto(photo.path, 'fix.png')]);
    expect(o.repairPhotos.length, 1);
    o = await worker.addMaterials(created.id, [
      {'materialId': 1, 'quantity': 2},
    ]);
    expect(o.materials.single.quantity, 2);
    o = await worker.completeOrder(created.id, '更换水龙头');
    expect(o.status, 'done');

    o = await student.review(created.id, 5, '很及时');
    expect(o.status, 'reviewed');
    expect(o.review?.rating, 5);
    expect(o.logs.map((l) => l.action), containsAll(['提交报修', '智能派单', '现场签到', '维修完成', '服务评价']));

    final notices = await student.notifications();
    expect(notices.unread, greaterThan(0));
    await student.markAllRead();
    expect((await student.notifications()).unread, 0);

    final dash = await admin.dashboard();
    expect(dash.overview.total, greaterThanOrEqualTo(1));
    expect(dash.byCategory, isNotEmpty);
    expect(dash.byMonth.first.label, matches(RegExp(r'^\d{4}-\d{2}$')));
    final stats = await admin.adminWorkerStats();
    expect(stats.firstWhere((w) => w.name == '王师傅').doneCount, greaterThanOrEqualTo(1));
    expect((await admin.adminOrders()).any((x) => x.id == created.id), isTrue);
    expect((await admin.adminWorkers()).length, greaterThanOrEqualTo(3));
  });

  test('抢单池：两人抢同一单，只有一人成功，失败的收到 409；督办会累加次数', () async {
    final student = await loginAs('student1');
    final admin = await loginAs('admin');
    final w1 = await loginAs('worker1');
    final w2 = await loginAs('worker2');

    final order = await student.createOrder(description: '图书馆插座没电了', priority: 'normal', locationText: '图书馆大厅');
    expect(order.location, '图书馆大厅');
    expect((await w1.workerPool()).any((x) => x.id == order.id), isTrue);

    final results = await Future.wait([
      w1.grab(order.id).then<int>((_) => 200).catchError((Object e) => (e as ApiException).status ?? -1),
      w2.grab(order.id).then<int>((_) => 200).catchError((Object e) => (e as ApiException).status ?? -1),
    ]);
    expect(results..sort(), [200, 409]);

    final urged = await admin.adminUrge(order.id, '今天内处理');
    expect(urged.urgeCount, 1);
  });
}
