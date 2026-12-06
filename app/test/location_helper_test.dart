import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';

import 'package:campus_repair/core/location_helper.dart';

Position position({
  Duration age = Duration.zero,
  double accuracy = 15,
  double latitude = 31.23,
}) => Position(
  latitude: latitude,
  longitude: 121.47,
  timestamp: DateTime.now().subtract(age),
  accuracy: accuracy,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 0,
  headingAccuracy: 0,
  speed: 0,
  speedAccuracy: 0,
);

class FakeLocation extends GeolocatorPlatform {
  bool enabled = true;
  LocationPermission permission = LocationPermission.whileInUse;
  Position? cached;
  bool cacheError = false;
  bool cacheHangs = false;
  Object? defaultError;
  Object? nativeError;
  int permissionRequests = 0;
  final requests = <LocationSettings>[];
  String? openedSettings;

  @override
  Future<bool> isLocationServiceEnabled() async => enabled;
  @override
  Future<LocationPermission> checkPermission() async => permission;
  @override
  Future<LocationPermission> requestPermission() async {
    permissionRequests++;
    return permission;
  }

  @override
  Future<Position?> getLastKnownPosition({
    bool forceLocationManager = false,
  }) async {
    if (cacheError) throw PlatformException(code: 'cache_unavailable');
    if (cacheHangs) return Completer<Position?>().future;
    return cached;
  }

  @override
  Future<Position> getCurrentPosition({
    LocationSettings? locationSettings,
  }) async {
    final settings = locationSettings!;
    requests.add(settings);
    final native = settings is AndroidSettings && settings.forceLocationManager;
    final error = native ? nativeError : defaultError;
    if (error != null) throw error;
    return position();
  }

  @override
  Future<bool> openAppSettings() async {
    openedSettings = 'app';
    return true;
  }

  @override
  Future<bool> openLocationSettings() async {
    openedSettings = 'location';
    return true;
  }
}

void main() {
  late GeolocatorPlatform original;
  late FakeLocation fake;
  setUp(() {
    original = GeolocatorPlatform.instance;
    fake = FakeLocation();
    GeolocatorPlatform.instance = fake;
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
  });
  tearDown(() {
    GeolocatorPlatform.instance = original;
    debugDefaultTargetPlatformOverride = null;
  });

  test('缓存读取报错不阻断实时定位', () async {
    fake.cacheError = true;
    final point = await currentPoint();
    expect(point.lat, 31.23);
    expect(fake.requests, hasLength(1));
  });

  testWidgets('缓存不返回时在两秒后仍进入实时定位', (tester) async {
    fake.cacheHangs = true;
    final pending = currentPoint();
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    expect((await pending).lat, 31.23);
    expect(fake.requests, hasLength(1));
    debugDefaultTargetPlatformOverride = null;
  });

  test('融合定位报错后使用 Android 原生服务', () async {
    fake.defaultError = PlatformException(code: 'play_services_unavailable');
    expect((await currentPoint()).lng, 121.47);
    expect(fake.requests, hasLength(2));
    final fallback = fake.requests.last as AndroidSettings;
    expect(fallback.forceLocationManager, isTrue);
    expect(fallback.timeLimit, const Duration(seconds: 20));
  });

  test('融合定位超时也会尝试原生定位', () async {
    fake.defaultError = TimeoutException('first provider');
    expect((await currentPoint()).lat, 31.23);
    expect(fake.requests, hasLength(2));
  });

  test('近期且精度合格的缓存无需再次启动实时请求', () async {
    fake.cached = position(age: const Duration(seconds: 30));
    expect((await currentPoint()).lat, 31.23);
    expect(fake.requests, isEmpty);
  });

  test('过期或无效坐标缓存不作为当前位置', () async {
    fake.cached = position(age: const Duration(hours: 1), latitude: 30);
    expect((await currentPoint()).lat, 31.23);
    fake.cached = position(latitude: double.nan);
    expect((await currentPoint()).lat, 31.23);
    expect(fake.requests, hasLength(2));
  });

  test('永久拒绝权限时直达应用设置，不反复请求权限或定位', () async {
    fake.permission = LocationPermission.deniedForever;
    try {
      await currentPoint();
      fail('expected permission error');
    } on LocationException catch (error) {
      expect(error.appSettings, isTrue);
      await error.openSettings();
      expect(fake.openedSettings, 'app');
    }
    expect(fake.permissionRequests, 0);
    expect(fake.requests, isEmpty);
  });

  test('定位服务关闭时打开系统定位设置', () async {
    fake.enabled = false;
    try {
      await currentPoint();
      fail('expected disabled service');
    } on LocationException catch (error) {
      expect(error.message, contains('定位服务'));
      await error.openSettings();
      expect(fake.openedSettings, 'location');
    }
    expect(fake.requests, isEmpty);
  });

  test('实时请求时权限被撤回不启动第二个服务', () async {
    fake.defaultError = const PermissionDeniedException('revoked');
    await expectLater(
      currentPoint(),
      throwsA(
        isA<LocationException>().having(
          (error) => error.appSettings,
          'app settings',
          isTrue,
        ),
      ),
    );
    expect(fake.requests, hasLength(1));
  });

  test('两个定位服务均超时会给出可识别的错误', () async {
    fake.defaultError = TimeoutException('first');
    fake.nativeError = TimeoutException('second');
    await expectLater(
      currentPoint(),
      throwsA(
        isA<LocationException>().having(
          (error) => error.message,
          'message',
          contains('LOC_TIMEOUT'),
        ),
      ),
    );
  });

  test('原生服务异常保留诊断代码', () async {
    fake.defaultError = PlatformException(code: 'fused_down');
    fake.nativeError = PlatformException(code: 'NO_PROVIDER');
    await expectLater(
      currentPoint(),
      throwsA(
        isA<LocationException>().having(
          (error) => error.message,
          'message',
          contains('NO_PROVIDER'),
        ),
      ),
    );
  });
}
