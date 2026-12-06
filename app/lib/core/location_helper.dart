import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';

class GeoPoint {
  const GeoPoint(this.lat, this.lng);

  final double lat;
  final double lng;

  String get text => '${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)}';
}

class LocationException implements Exception {
  const LocationException(this.message, {this.appSettings = false});

  final String message;
  final bool appSettings;

  Future<bool> openSettings() => appSettings
      ? Geolocator.openAppSettings()
      : Geolocator.openLocationSettings();
}

bool _validPosition(Position position) =>
    position.latitude.isFinite &&
    position.longitude.isFinite &&
    position.latitude.abs() <= 90 &&
    position.longitude.abs() <= 180;

Future<Position?> _recentPosition({bool nativeAndroid = false}) async {
  try {
    final position = await Geolocator.getLastKnownPosition(
      forceAndroidLocationManager: nativeAndroid,
    ).timeout(const Duration(milliseconds: 180));
    if (position != null &&
        _validPosition(position) &&
        DateTime.now().difference(position.timestamp).abs() <=
        const Duration(minutes: 10) &&
        position.accuracy >= 0 &&
        position.accuracy <= 100) {
      return position;
    }
  } catch (_) {
    // 缓存是可选的；读取失败或超时后仍继续请求实时位置。
  }
  return null;
}

Future<Position> _livePosition() async {
  final android = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  try {
    return await Geolocator.getCurrentPosition(
      locationSettings: LocationSettings(
        // 报修定位只需要到楼栋/区域级别；低精度首选能尽快返回可用坐标。
        accuracy: LocationAccuracy.low,
        timeLimit: Duration(seconds: android ? 3 : 8),
      ),
    );
  } on PermissionDeniedException {
    rethrow;
  } on LocationServiceDisabledException {
    rethrow;
  } catch (_) {
    if (!android) rethrow;
    // 部分手机的融合定位服务不可用，改由 Android 原生 LocationManager 获取。
    return Geolocator.getCurrentPosition(
      locationSettings: AndroidSettings(
        forceLocationManager: true,
        accuracy: LocationAccuracy.medium,
        timeLimit: const Duration(seconds: 20),
      ),
    );
  }
}

Future<GeoPoint> currentPoint() async {
  try {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw const LocationException('请先打开手机的定位服务');
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied) {
      throw const LocationException(
        '未授予定位权限，请在应用设置中允许使用位置信息',
        appSettings: true,
      );
    }
    if (permission == LocationPermission.deniedForever) {
      throw const LocationException('定位权限已被永久拒绝，请在应用设置中开启', appSettings: true);
    }

    final position = await _recentPosition() ?? await _livePosition();
    if (!_validPosition(position)) {
      throw const LocationException('手机返回的坐标无效，请检查定位服务后重试（LOC_COORDINATE）');
    }
    return GeoPoint(position.latitude, position.longitude);
  } on LocationException {
    rethrow;
  } on TimeoutException {
    throw const LocationException('暂未收到手机定位信号，请开启系统定位，移至窗边或室外后重试（LOC_TIMEOUT）');
  } on LocationServiceDisabledException {
    throw const LocationException('手机定位服务已关闭，请在快捷设置中打开定位后重试');
  } on PermissionDeniedException {
    throw const LocationException(
      '应用没有定位权限，请在应用设置中允许使用位置信息',
      appSettings: true,
    );
  } on PlatformException catch (error) {
    throw LocationException('手机定位服务异常（${error.code}），请检查定位设置后重试');
  } catch (_) {
    throw const LocationException('手机暂未返回位置，请检查定位设置后重试（LOC_PROVIDER）');
  }
}
