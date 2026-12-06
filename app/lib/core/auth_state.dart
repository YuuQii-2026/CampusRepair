import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:campus_repair/core/api_client.dart';
import 'package:campus_repair/core/models.dart';

// 登录态：令牌和用户信息保存在本地，启动时回查服务器确认仍然有效
class AuthState extends ChangeNotifier {
  AuthState() {
    api.onUnauthorized = () {
      _clearSession();
    };
  }

  static const _kBaseUrl = 'baseUrl';
  static const _kToken = 'token';
  static const _kUser = 'user';
  static const _systemNotices = MethodChannel('campus_repair/system_notices');

  final ApiClient api = ApiClient();
  AppUser? user;
  SharedPreferences? _prefs;

  Future<SharedPreferences> _store() async => _prefs ??= await SharedPreferences.getInstance();

  Future<void> init() async {
    final prefs = await _store();
    api.baseUrl = prefs.getString(_kBaseUrl) ?? kDefaultBaseUrl;
    final token = prefs.getString(_kToken);
    final cached = prefs.getString(_kUser);
    if (token == null || cached == null) return;
    try {
      api.token = token;
      user = AppUser.fromJson(jsonDecode(cached) as Map<String, dynamic>);
      final res = await api.get('/auth/me');
      final me = AppUser.fromJson(res['user'] as Map<String, dynamic>);
      user = me;
      await prefs.setString(_kUser, jsonEncode(me.toJson()));
    } on ApiException catch (e) {
      // 令牌失效就清掉；其他错误（比如服务器没开）保留本地登录态
      if (e.status == 401) await _clearSession();
    } catch (_) {
      await _clearSession();
    }
    if (user != null) await _syncSystemNotices();
  }

  Future<void> login(String username, String password) async {
    final res = await api.post('/auth/login', data: {'username': username.trim(), 'password': password});
    await _saveSession(res);
  }

  Future<void> register({
    required String username,
    required String password,
    required String name,
    String? phone,
  }) async {
    final res = await api.post(
      '/auth/register',
      data: {'username': username, 'password': password, 'name': name, 'phone': phone},
    );
    await _saveSession(res);
  }

  Future<void> logout() => _clearSession();

  Future<void> setBaseUrl(String input) async {
    api.baseUrl = input;
    notifyListeners();
    final prefs = await _store();
    await prefs.setString(_kBaseUrl, api.baseUrl);
  }

  Future<void> _saveSession(Map<String, dynamic> res) async {
    final me = AppUser.fromJson(res['user'] as Map<String, dynamic>);
    final token = res['token'] as String;
    api.token = token;
    user = me;
    notifyListeners();
    final prefs = await _store();
    await prefs.setString(_kToken, token);
    await prefs.setString(_kUser, jsonEncode(me.toJson()));
    await _syncSystemNotices();
  }

  Future<void> _clearSession() async {
    api.token = null;
    user = null;
    notifyListeners();
    final prefs = await _store();
    await prefs.remove(_kToken);
    await prefs.remove(_kUser);
    await _syncSystemNotices();
  }

  Future<void> _syncSystemNotices() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _systemNotices.invokeMethod<void>('syncSession', user != null);
    } on PlatformException {
      // 通知设置失败不影响登录或退出。
    } on MissingPluginException {
      // 支持未加载 Android 原生入口的测试环境。
    }
  }
}
