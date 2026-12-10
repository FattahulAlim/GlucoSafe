import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../config/api_config.dart';
import '../models/api_response.dart';

class ApiClient {
  static final ApiClient _instance = ApiClient._internal();
  factory ApiClient() => _instance;
  ApiClient._internal();

  /// Override HTTP client untuk integration test (termasuk request dari initState).
  @visibleForTesting
  static http.Client? clientOverride;

  Future<ApiResponse<T>> post<T>(
    String path,
    Map<String, dynamic> body, {
    T Function(dynamic)? fromJson,
    String? token,
  }) async {
    try {
      final url = Uri.parse('${ApiConfig.baseUrl}$path');
      final headers = token != null
          ? ApiConfig.headersWithAuth(token)
          : ApiConfig.headers;

      final response =
          await (clientOverride != null
                  ? clientOverride!.post(
                      url,
                      headers: headers,
                      body: jsonEncode(body),
                    )
                  : http.post(url, headers: headers, body: jsonEncode(body)))
              .timeout(ApiConfig.timeout);

      return _parseResponse<T>(response, fromJson);
    } catch (e) {
      return _handleError<T>(e);
    }
  }

  Future<ApiResponse<T>> get<T>(
    String path, {
    Map<String, dynamic>? queryParameters,
    T Function(dynamic)? fromJson,
    String? token,
  }) async {
    try {
      final baseUri = Uri.parse('${ApiConfig.baseUrl}$path');
      final url = queryParameters != null && queryParameters.isNotEmpty
          ? baseUri.replace(
              queryParameters: {
                ...baseUri.queryParameters,
                ...queryParameters.map((k, v) => MapEntry(k, v.toString())),
              },
            )
          : baseUri;
      final headers = token != null
          ? ApiConfig.headersWithAuth(token)
          : ApiConfig.headers;

      final response =
          await (clientOverride != null
                  ? clientOverride!.get(url, headers: headers)
                  : http.get(url, headers: headers))
              .timeout(ApiConfig.timeout);

      return _parseResponse<T>(response, fromJson, okStatuses: const [200]);
    } catch (e) {
      return _handleError<T>(e);
    }
  }

  Future<ApiResponse<T>> patch<T>(
    String path,
    Map<String, dynamic> body, {
    T Function(dynamic)? fromJson,
    String? token,
  }) async {
    try {
      final url = Uri.parse('${ApiConfig.baseUrl}$path');
      final headers = token != null
          ? ApiConfig.headersWithAuth(token)
          : ApiConfig.headers;

      final response =
          await (clientOverride != null
                  ? clientOverride!.patch(
                      url,
                      headers: headers,
                      body: jsonEncode(body),
                    )
                  : http.patch(url, headers: headers, body: jsonEncode(body)))
              .timeout(ApiConfig.timeout);

      return _parseResponse<T>(response, fromJson);
    } catch (e) {
      return _handleError<T>(e);
    }
  }

  Future<ApiResponse<T>> put<T>(
    String path,
    Map<String, dynamic> body, {
    T Function(dynamic)? fromJson,
    String? token,
  }) async {
    try {
      final url = Uri.parse('${ApiConfig.baseUrl}$path');
      final headers = token != null
          ? ApiConfig.headersWithAuth(token)
          : ApiConfig.headers;

      final response =
          await (clientOverride != null
                  ? clientOverride!.put(
                      url,
                      headers: headers,
                      body: jsonEncode(body),
                    )
                  : http.put(url, headers: headers, body: jsonEncode(body)))
              .timeout(ApiConfig.timeout);

      return _parseResponse<T>(response, fromJson);
    } catch (e) {
      return _handleError<T>(e);
    }
  }

  Future<ApiResponse<T>> delete<T>(
    String path, {
    T Function(dynamic)? fromJson,
    String? token,
  }) async {
    try {
      final url = Uri.parse('${ApiConfig.baseUrl}$path');
      final headers = token != null
          ? ApiConfig.headersWithAuth(token)
          : ApiConfig.headers;

      final response =
          await (clientOverride != null
                  ? clientOverride!.delete(url, headers: headers)
                  : http.delete(url, headers: headers))
              .timeout(ApiConfig.timeout);

      return _parseResponse<T>(response, fromJson, okStatuses: const [200]);
    } catch (e) {
      return _handleError<T>(e);
    }
  }

  ApiResponse<T> _parseResponse<T>(
    http.Response response,
    T Function(dynamic)? fromJson, {
    List<int> okStatuses = const [200, 201],
  }) {
    Map<String, dynamic>? jsonResponse;
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) {
        jsonResponse = decoded;
      }
    } catch (_) {
      jsonResponse = null;
    }

    if (jsonResponse == null) {
      return ApiResponse<T>(
        success: false,
        message:
            'Server sedang mengalami gangguan (${response.statusCode}). Silakan coba lagi.',
      );
    }

    if (okStatuses.contains(response.statusCode)) {
      return ApiResponse<T>.fromJson(jsonResponse, fromJson);
    }

    return ApiResponse<T>(
      success: false,
      message: jsonResponse['message'] as String? ?? 'Terjadi kesalahan',
    );
  }

  ApiResponse<T> _handleError<T>(Object error) {
    if (error is TimeoutException) {
      return ApiResponse<T>(
        success: false,
        message: 'Waktu koneksi habis. Periksa jaringan Anda dan coba lagi.',
      );
    }
    if (error is SocketException) {
      return ApiResponse<T>(
        success: false,
        message:
            'Tidak dapat terhubung ke server. Periksa koneksi internet Anda.',
      );
    }
    if (error is http.ClientException) {
      return ApiResponse<T>(
        success: false,
        message: 'Gagal menghubungi server.',
      );
    }
    return ApiResponse<T>(
      success: false,
      message: 'Terjadi kesalahan: ${error.toString()}',
    );
  }
}
