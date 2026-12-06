import 'dart:typed_data';

import 'package:dio/dio.dart';

const String kDefaultBaseUrl = 'http://10.0.2.2:3000';

class ApiException implements Exception {
  ApiException(this.message, {this.status});

  final String message;
  final int? status;

  @override
  String toString() => message;
}

// 所有网络请求都经过这里：统一加登录令牌，统一把错误转成中文提示
class ApiClient {
  ApiClient({String baseUrl = kDefaultBaseUrl})
      : _dio = Dio(
          BaseOptions(
            baseUrl: baseUrl,
            connectTimeout: const Duration(seconds: 5),
            sendTimeout: const Duration(seconds: 15),
            receiveTimeout: const Duration(seconds: 15),
          ),
        ) {
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          final t = token;
          if (t != null) options.headers['Authorization'] = 'Bearer $t';
          handler.next(options);
        },
      ),
    );
  }

  final Dio _dio;
  String? token;

  // 令牌失效（401）时回调，由 AuthState 负责退出登录
  void Function()? onUnauthorized;

  String get baseUrl => _dio.options.baseUrl;

  set baseUrl(String value) => _dio.options.baseUrl = normalizeBaseUrl(value);

  static String normalizeBaseUrl(String input) {
    var s = input.trim();
    if (s.isEmpty) return kDefaultBaseUrl;
    if (!s.startsWith('http://') && !s.startsWith('https://')) s = 'http://$s';
    while (s.endsWith('/')) {
      s = s.substring(0, s.length - 1);
    }
    return s;
  }

  // 后端返回的照片地址是相对路径（/uploads/xxx.jpg），这里补全成完整地址
  String resolveUrl(String path) => path.startsWith('http') ? path : '$baseUrl$path';

  Future<Uint8List> fetchPhoto(String path) async {
    if (!RegExp(r'^/uploads/[A-Za-z0-9_-]+\.(?:jpe?g|png|webp)$', caseSensitive: false).hasMatch(path)) {
      throw ApiException('照片地址无效');
    }
    try {
      final response = await _dio.get<List<int>>(
        path,
        options: Options(responseType: ResponseType.bytes),
      );
      final bytes = response.data;
      if (bytes == null || bytes.isEmpty) throw ApiException('照片为空');
      return bytes is Uint8List ? bytes : Uint8List.fromList(bytes);
    } on DioException catch (e) {
      throw _toException(e);
    }
  }

  Future<Map<String, dynamic>> get(String path, {Map<String, dynamic>? query}) {
    // GET 没有副作用，内网瞬时丢包时只重试一次，避免页面偶发卡在加载态。
    return _send(() => _dio.get<dynamic>(path, queryParameters: query), retryable: true);
  }

  Future<Map<String, dynamic>> post(String path, {Object? data}) {
    return _send(() => _dio.post<dynamic>(path, data: data ?? <String, dynamic>{}));
  }

  Future<Map<String, dynamic>> postForm(String path, FormData form) {
    return _send(
      () => _dio.post<dynamic>(
        path,
        data: form,
        options: Options(
          sendTimeout: Duration(seconds: 45),
          receiveTimeout: Duration(seconds: 30),
        ),
      ),
    );
  }

  Future<Map<String, dynamic>> _send(
    Future<Response<dynamic>> Function() request, {
    bool retryable = false,
  }) async {
    for (var attempt = 0; ; attempt++) {
      try {
        final res = await request();
        final data = res.data;
        return data is Map<String, dynamic> ? data : <String, dynamic>{};
      } on DioException catch (e) {
        if (retryable && attempt == 0 && _isTransient(e)) {
          await Future<void>.delayed(const Duration(milliseconds: 250));
          continue;
        }
        throw _toException(e);
      }
    }
  }

  bool _isTransient(DioException e) => switch (e.type) {
        DioExceptionType.connectionTimeout ||
        DioExceptionType.receiveTimeout ||
        DioExceptionType.connectionError => true,
        _ => false,
      };

  ApiException _toException(DioException e) {
    final status = e.response?.statusCode;
    final data = e.response?.data;
    if (status != null) {
      if (status == 401 && token != null) onUnauthorized?.call();
      final message = data is Map && data['error'] is String ? data['error'] as String : '请求失败（$status）';
      return ApiException(message, status: status);
    }
    switch (e.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return ApiException('连接服务器超时，请检查网络和服务器地址');
      default:
        return ApiException('无法连接服务器（$baseUrl），请检查服务器地址和网络');
    }
  }
}
