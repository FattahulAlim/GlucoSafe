import 'dart:convert';
import 'dart:math' as math;

import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class RecordedRequest {
  const RecordedRequest({
    required this.method,
    required this.path,
    required this.headers,
    required this.body,
  });

  final String method;
  final String path;
  final Map<String, String> headers;
  final Map<String, dynamic>? body;
}

class _UserRecord {
  _UserRecord({
    required this.id,
    required this.name,
    required this.email,
    required this.password,
    required this.createdAt,
  });

  final int id;
  String name;
  String email;
  String password;
  String? photoUrl;
  final String createdAt;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'email': email,
    'photo_url': photoUrl,
    'created_at': createdAt,
  };
}

class _ScreeningRecord {
  _ScreeningRecord({
    required this.id,
    required this.userId,
    required this.createdAt,
    required this.riskPercent,
    required this.riskLabel,
    required this.bmi,
    required this.fields,
    required this.recommendations,
  });

  final int id;
  final int userId;
  final String createdAt;
  final double riskPercent;
  final String riskLabel;
  final double bmi;
  final Map<String, dynamic> fields;
  final List<Map<String, dynamic>> recommendations;

  Map<String, dynamic> toHistoryJson() => {
    'id': id,
    'created_at': createdAt,
    'risk_percent': riskPercent,
    'risk_label': riskLabel,
    'risk_percentage': riskPercent,
    'risk_level': riskLabel,
    'bmi': bmi,
    'height_cm': fields['height_cm'],
    'weight_kg': fields['weight_kg'],
  };

  Map<String, dynamic> toDetailJson() => {
    ...fields,
    'id': id,
    'user_id': userId,
    'created_at': createdAt,
    'risk_percent': riskPercent,
    'risk_label': riskLabel,
    'bmi': bmi,
  };
}

class _ForcedFailure {
  const _ForcedFailure({
    required this.pathPrefix,
    required this.status,
    required this.message,
  });

  final String pathPrefix;
  final int status;
  final String message;
}

/// Backend HTTP palsu in-memory yang meniru kontrak REST API Express GlucoSafe.
class FakeBackend {
  final List<_UserRecord> _users = [];
  final List<_ScreeningRecord> _screenings = [];
  final List<RecordedRequest> requests = [];
  final List<_ForcedFailure> _failures = [];
  int _nextUserId = 1;
  int _nextScreeningId = 1;

  late final MockClient client = MockClient(_handleRequest);

  /// Menambahkan akun awal secara langsung (tanpa lewat UI register).
  int seedUser({
    required String name,
    required String email,
    required String password,
  }) {
    final user = _UserRecord(
      id: _nextUserId++,
      name: name,
      email: email.trim().toLowerCase(),
      password: password,
      createdAt: DateTime.utc(2026, 12, 1, 8, 0, 0).toIso8601String(),
    );
    _users.add(user);
    return user.id;
  }

  /// Membuat JWT offline dengan klaim `userId` dan `exp`.
  String issueToken(
    int userId, {
    Duration expiresIn = const Duration(days: 7),
  }) {
    final exp =
        DateTime.now().toUtc().add(expiresIn).millisecondsSinceEpoch ~/ 1000;
    final header = base64Url.encode(
      utf8.encode(jsonEncode({'alg': 'HS256', 'typ': 'JWT'})),
    );
    final payload = base64Url.encode(
      utf8.encode(jsonEncode({'userId': userId, 'exp': exp})),
    );
    return '$header.$payload.e2e-signature';
  }

  /// Memaksa request berikutnya ke [pathPrefix] gagal dengan [status].
  void failNext(
    String pathPrefix, {
    int status = 502,
    String message =
        'Layanan prediksi tidak tersedia saat ini. Coba beberapa saat lagi.',
  }) {
    _failures.add(
      _ForcedFailure(pathPrefix: pathPrefix, status: status, message: message),
    );
  }

  Future<http.Response> _handleRequest(http.Request request) async {
    final path = request.url.path;
    final method = request.method.toUpperCase();
    Map<String, dynamic>? body;
    if (request.body.isNotEmpty) {
      final decoded = jsonDecode(request.body);
      if (decoded is Map<String, dynamic>) body = decoded;
    }

    requests.add(
      RecordedRequest(
        method: method,
        path: path,
        headers: Map<String, String>.from(request.headers),
        body: body,
      ),
    );

    final failureIndex = _failures.indexWhere(
      (f) => path.startsWith(f.pathPrefix),
    );
    if (failureIndex != -1) {
      final failure = _failures.removeAt(failureIndex);
      return _json({
        'success': false,
        'message': failure.message,
      }, status: failure.status);
    }

    if (method == 'GET' && path == '/api/health') {
      return _json({'success': true, 'message': 'GlucoSafe API is running'});
    }
    if (method == 'POST' && path == '/api/auth/register') {
      return _register(body ?? {});
    }
    if (method == 'POST' && path == '/api/auth/login') {
      return _login(body ?? {});
    }
    if (method == 'POST' && path == '/api/auth/forgot-password') {
      return _json({
        'success': true,
        'message': 'Link reset sudah dikirim ke email',
      });
    }

    final user = _authenticate(request.headers);
    if (user == null) {
      return _json({
        'success': false,
        'message': 'Token autentikasi diperlukan.',
      }, status: 401);
    }

    if (method == 'GET' && path == '/api/users/me') {
      return _json({
        'success': true,
        'message': 'Profil pengguna berhasil diambil.',
        'data': user.toJson(),
      });
    }
    if (method == 'PUT' && path == '/api/users/me') {
      return _updateProfile(user, body ?? {});
    }
    if (method == 'PATCH' && path == '/api/users/me/password') {
      return _changePassword(user, body ?? {});
    }
    if ((method == 'POST' || method == 'DELETE') &&
        path == '/api/users/fcm-token') {
      return _json({'success': true, 'message': 'OK'});
    }
    if (method == 'POST' && path == '/api/screenings/predict') {
      return _predict(body ?? {});
    }
    if (method == 'POST' && path == '/api/screenings') {
      return _submitScreening(user, body ?? {});
    }
    if (method == 'GET' &&
        (path == '/api/screenings' || path == '/api/screenings/history')) {
      return _history(user, request.url.queryParameters);
    }

    final recMatch = RegExp(r'^/api/screenings/(\d+)/recommendations$')
        .firstMatch(path);
    if (method == 'GET' && recMatch != null) {
      final id = int.parse(recMatch.group(1)!);
      return _recommendations(user, id);
    }

    final detailMatch = RegExp(r'^/api/screenings/(\d+)$').firstMatch(path);
    if (method == 'GET' && detailMatch != null) {
      final id = int.parse(detailMatch.group(1)!);
      return _detail(user, id);
    }

    return _json({
      'success': false,
      'message': 'Endpoint tidak ditemukan: $method $path',
    }, status: 404);
  }

  _UserRecord? _authenticate(Map<String, String> headers) {
    final auth = headers['Authorization'] ?? headers['authorization'];
    if (auth == null || !auth.startsWith('Bearer ')) return null;
    final token = auth.substring('Bearer '.length).trim();
    final parts = token.split('.');
    if (parts.length != 3) return null;
    try {
      final payload = jsonDecode(
        utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
      );
      if (payload is! Map<String, dynamic>) return null;
      final userId = payload['userId'];
      final exp = payload['exp'];
      if (exp is num) {
        final expiry = DateTime.fromMillisecondsSinceEpoch(
          exp.toInt() * 1000,
          isUtc: true,
        );
        if (!DateTime.now().toUtc().isBefore(expiry)) return null;
      }
      for (final u in _users) {
        if (u.id == userId) return u;
      }
    } catch (_) {
      return null;
    }
    return null;
  }

  http.Response _register(Map<String, dynamic> body) {
    final name = (body['name'] as String? ?? '').trim();
    final email = (body['email'] as String? ?? '').trim().toLowerCase();
    final password = body['password'] as String? ?? '';
    if (name.isEmpty || email.isEmpty || password.length < 8) {
      return _json({
        'success': false,
        'message': 'Nama, email, dan password minimal 8 karakter wajib diisi dengan benar.',
      }, status: 400);
    }
    if (_users.any((u) => u.email == email)) {
      return _json({
        'success': false,
        'message': 'Email sudah terdaftar.',
      }, status: 409);
    }
    final id = seedUser(name: name, email: email, password: password);
    return _json({
      'success': true,
      'message': 'Registrasi berhasil.',
      'data': {'id': id, 'name': name, 'email': email},
    }, status: 201);
  }

  http.Response _login(Map<String, dynamic> body) {
    final email = (body['email'] as String? ?? '').trim().toLowerCase();
    final password = body['password'] as String? ?? '';
    for (final u in _users) {
      if (u.email == email && u.password == password) {
        return _json({
          'success': true,
          'message': 'Login berhasil.',
          'data': {
            'token': issueToken(u.id),
            'user': {
              'id': u.id,
              'name': u.name,
              'email': u.email,
              'photo_url': u.photoUrl,
            },
          },
        });
      }
    }
    return _json({
      'success': false,
      'message': 'Email atau password salah.',
    }, status: 401);
  }

  http.Response _updateProfile(_UserRecord user, Map<String, dynamic> body) {
    final name = (body['name'] as String? ?? '').trim();
    final email = (body['email'] as String? ?? '').trim().toLowerCase();
    if (name.isEmpty || email.isEmpty) {
      return _json({
        'success': false,
        'message': 'Nama dan email wajib diisi.',
      }, status: 400);
    }
    if (_users.any((u) => u.email == email && u.id != user.id)) {
      return _json({
        'success': false,
        'message': 'Email sudah terdaftar oleh pengguna lain.',
      }, status: 409);
    }
    user.name = name;
    user.email = email;
    return _json({
      'success': true,
      'message': 'Profil berhasil diperbarui.',
      'data': user.toJson(),
    });
  }

  http.Response _changePassword(_UserRecord user, Map<String, dynamic> body) {
    final current = body['currentPassword'] as String? ?? '';
    final next = body['newPassword'] as String? ?? '';
    final confirm = body['confirmNewPassword'] as String? ?? '';
    if (next.length < 8 || next != confirm) {
      return _json({
        'success': false,
        'message': 'Kata sandi baru tidak valid.',
      }, status: 400);
    }
    if (user.password != current) {
      return _json({
        'success': false,
        'message': 'Kata sandi lama tidak sesuai.',
      }, status: 401);
    }
    user.password = next;
    return _json({
      'success': true,
      'message': 'Kata sandi berhasil diperbarui.',
    });
  }

  (double, String, double, List<Map<String, dynamic>>) _evaluate(
    Map<String, dynamic> body,
  ) {
    final heightCm = (body['height_cm'] as num?)?.toDouble() ?? 170;
    final weightKg = (body['weight_kg'] as num?)?.toDouble() ?? 65;
    final heightM = heightCm / 100.0;
    final bmi = double.parse(
      (weightKg / (heightM * heightM)).toStringAsFixed(1),
    );

    double score = 10.0;
    if (body['high_bp'] == 1) score += 20;
    if (body['high_chol'] == 1) score += 15;
    if (bmi >= 30) score += 15;
    if ((body['gen_hlth'] as num? ?? 2) >= 4) score += 10;
    if (body['diff_walk'] == 1) score += 5;
    score = math.min(score, 95.0);

    final label = score < 20
        ? 'Rendah'
        : score < 45
        ? 'Sedang'
        : 'Tinggi';

    final recs = <Map<String, dynamic>>[
      if (label == 'Tinggi')
        {
          'category': 'Pemeriksaan',
          'title': 'Segera Konsultasi ke Dokter',
          'description': 'Risiko Anda tergolong tinggi. Segera konsultasikan kondisi kesehatan Anda ke dokter atau fasilitas kesehatan terdekat.',
        }
      else if (label == 'Sedang')
        {
          'category': 'Pemeriksaan',
          'title': 'Tes Gula Darah dalam 1 Bulan',
          'description': 'Risiko Anda tergolong sedang. Lakukan pemeriksaan gula darah dalam 1 bulan ke depan.',
        }
      else
        {
          'category': 'Pemeriksaan',
          'title': 'Cek Gula Darah Berkala',
          'description': 'Lakukan pemeriksaan gula darah minimal sekali setahun meski belum ada gejala.',
        },
      {
        'category': 'Nutrisi',
        'title': 'Jaga Pola Makan Seimbang',
        'description': 'Perbanyak konsumsi sayur, buah, dan batasi minuman manis setiap hari.',
      },
    ];

    return (score, label, bmi, recs);
  }

  http.Response _predict(Map<String, dynamic> body) {
    final (score, label, bmi, recs) = _evaluate(body);
    return _json({
      'success': true,
      'message': 'Prediksi berhasil.',
      'data': {
        'risk_percent': score,
        'risk_label': label,
        'bmi': bmi,
        'recommendations': recs,
      },
    });
  }

  http.Response _submitScreening(_UserRecord user, Map<String, dynamic> body) {
    final (calcScore, calcLabel, bmi, recs) = _evaluate(body);
    final score = (body['risk_percent'] as num?)?.toDouble() ?? calcScore;
    final label = body['risk_label'] as String? ?? calcLabel;
    final id = _nextScreeningId++;
    final createdAt = DateTime.now().toUtc().toIso8601String();

    final record = _ScreeningRecord(
      id: id,
      userId: user.id,
      createdAt: createdAt,
      riskPercent: score,
      riskLabel: label,
      bmi: bmi,
      fields: Map<String, dynamic>.from(body),
      recommendations: recs,
    );
    _screenings.insert(0, record);

    return _json({
      'success': true,
      'message': 'Skrining berhasil disimpan.',
      'data': {
        'id': id,
        'created_at': createdAt,
        'risk_percent': score,
        'risk_label': label,
        'bmi': bmi,
        'recommendations': recs,
      },
    }, status: 201);
  }

  http.Response _history(
    _UserRecord user,
    Map<String, String> queryParameters,
  ) {
    final owned = _screenings.where((s) => s.userId == user.id).toList();
    final hasPagination =
        queryParameters.containsKey('page') ||
        queryParameters.containsKey('limit');

    if (!hasPagination) {
      return _json({
        'success': true,
        'message': 'Riwayat screening berhasil diambil.',
        'data': owned.map((s) => s.toHistoryJson()).toList(),
      });
    }

    final page = int.tryParse(queryParameters['page'] ?? '1') ?? 1;
    final limit = int.tryParse(queryParameters['limit'] ?? '20') ?? 20;
    final start = (page - 1) * limit;
    final slice = start < owned.length
        ? owned.skip(start).take(limit).toList()
        : <_ScreeningRecord>[];

    return _json({
      'success': true,
      'message': 'Riwayat screening berhasil diambil.',
      'data': slice.map((s) => s.toHistoryJson()).toList(),
      'pagination': {
        'page': page,
        'limit': limit,
        'total': owned.length,
        'hasMore': start + slice.length < owned.length,
      },
    });
  }

  http.Response _detail(_UserRecord user, int id) {
    for (final s in _screenings) {
      if (s.id == id && s.userId == user.id) {
        return _json({
          'success': true,
          'message': 'Detail screening berhasil diambil.',
          'data': s.toDetailJson(),
        });
      }
    }
    return _json({
      'success': false,
      'message': 'Hasil screening tidak ditemukan.',
    }, status: 404);
  }

  http.Response _recommendations(_UserRecord user, int id) {
    for (final s in _screenings) {
      if (s.id == id && s.userId == user.id) {
        return _json({
          'success': true,
          'message': 'Rekomendasi berhasil diambil.',
          'data': [
            for (var i = 0; i < s.recommendations.length; i++)
              {'id': i + 1, ...s.recommendations[i]},
          ],
        });
      }
    }
    return _json({
      'success': true,
      'message': 'Rekomendasi berhasil diambil.',
      'data': <Map<String, dynamic>>[],
    });
  }

  http.Response _json(Map<String, dynamic> body, {int status = 200}) {
    return http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
  }
}
