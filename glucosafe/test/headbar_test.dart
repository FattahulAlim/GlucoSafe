import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glucosafe/core/config/api_config.dart';
import 'package:glucosafe/core/models/user.dart';
import 'package:glucosafe/core/services/storage_service.dart';
import 'package:glucosafe/core/widgets/headbar.dart';
import 'package:shared_preferences/shared_preferences.dart';

// PNG 1x1 transparan valid untuk menguji render Image.network tanpa jaringan nyata.
final List<int> _transparentPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);

class _FakeHttpClient implements HttpClient {
  _FakeHttpClient({required this.statusCode});

  final int statusCode;

  @override
  bool autoUncompress = true;

  @override
  Future<HttpClientRequest> getUrl(Uri url) async =>
      _FakeHttpClientRequest(statusCode: statusCode);

  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) async =>
      _FakeHttpClientRequest(statusCode: statusCode);

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _FakeHttpClientRequest implements HttpClientRequest {
  _FakeHttpClientRequest({required this.statusCode});

  final int statusCode;

  @override
  final HttpHeaders headers = _FakeHttpHeaders();

  @override
  bool followRedirects = true;

  @override
  int maxRedirects = 5;

  @override
  int contentLength = -1;

  @override
  bool persistentConnection = true;

  @override
  Future<HttpClientResponse> close() async =>
      _FakeHttpClientResponse(statusCode: statusCode);

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _FakeHttpHeaders implements HttpHeaders {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _FakeHttpClientResponse extends Stream<List<int>>
    implements HttpClientResponse {
  _FakeHttpClientResponse({required this.statusCode});

  @override
  final int statusCode;

  @override
  String get reasonPhrase => statusCode == 200 ? 'OK' : 'Not Found';

  @override
  int get contentLength => statusCode == 200 ? _transparentPng.length : 0;

  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;

  @override
  final HttpHeaders headers = _FakeHttpHeaders();

  @override
  bool get isRedirect => false;

  @override
  List<RedirectInfo> get redirects => const [];

  @override
  bool get persistentConnection => false;

  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int> event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    final stream = statusCode == 200
        ? Stream<List<int>>.value(_transparentPng)
        : const Stream<List<int>>.empty();
    return stream.listen(
      onData,
      onError: onError,
      onDone: onDone,
      cancelOnError: cancelOnError,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

void main() {
  final findProfileNetworkImage = find.byWidgetPredicate(
    (widget) => widget is Image && widget.image is NetworkImage,
  );

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    StorageService().userNotifier.value = null;
  });

  tearDown(() {
    StorageService().userNotifier.value = null;
  });

  test('ApiConfig.resolvePhotoUrl menormalisasi path relatif dan absolut', () {
    expect(ApiConfig.resolvePhotoUrl(null), isNull);
    expect(ApiConfig.resolvePhotoUrl('   '), isNull);
    expect(
      ApiConfig.resolvePhotoUrl('/uploads/avatars/a.png'),
      '${ApiConfig.baseUrl}/uploads/avatars/a.png',
    );
    expect(
      ApiConfig.resolvePhotoUrl('uploads/avatars/a.png'),
      '${ApiConfig.baseUrl}/uploads/avatars/a.png',
    );
    expect(
      ApiConfig.resolvePhotoUrl('https://cdn.example.com/a.png'),
      'https://cdn.example.com/a.png',
    );
  });

  testWidgets('HeadBar menampilkan ikon orang saat user belum punya foto', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: HeadBar(title: 'Beranda')),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.person_rounded), findsOneWidget);
    expect(findProfileNetworkImage, findsNothing);
  });

  testWidgets(
    'HeadBar menampilkan foto profil pengguna dan sinkron saat foto berubah',
    (tester) async {
      await HttpOverrides.runZoned(() async {
        await StorageService().saveUser(
          const User(
            id: 1,
            name: 'Fattah',
            email: 'fattah@example.com',
            photoUrl: '/uploads/avatars/avatar-1.png',
          ),
        );

        await tester.pumpWidget(
          const MaterialApp(
            home: Scaffold(body: HeadBar(title: 'Beranda')),
          ),
        );
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pumpAndSettle();

        final imageWidget = tester.widget<Image>(findProfileNetworkImage);
        final networkImage = imageWidget.image as NetworkImage;
        expect(
          networkImage.url,
          '${ApiConfig.baseUrl}/uploads/avatars/avatar-1.png',
        );
        expect(find.byIcon(Icons.person_rounded), findsNothing);

        // Saat user menghapus foto profil, HeadBar otomatis kembali ke ikon orang.
        await StorageService().saveUser(
          const User(
            id: 1,
            name: 'Fattah',
            email: 'fattah@example.com',
            photoUrl: null,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byIcon(Icons.person_rounded), findsOneWidget);
        expect(findProfileNetworkImage, findsNothing);
      }, createHttpClient: (_) => _FakeHttpClient(statusCode: 200));
    },
  );

  testWidgets('HeadBar kembali ke ikon orang jika foto gagal dimuat', (
    tester,
  ) async {
    await HttpOverrides.runZoned(() async {
      await StorageService().saveUser(
        const User(
          id: 1,
          name: 'Fattah',
          email: 'fattah@example.com',
          photoUrl: '/uploads/avatars/missing.png',
        ),
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: HeadBar(title: 'Profil')),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.person_rounded), findsOneWidget);
    }, createHttpClient: (_) => _FakeHttpClient(statusCode: 404));
  });
}
