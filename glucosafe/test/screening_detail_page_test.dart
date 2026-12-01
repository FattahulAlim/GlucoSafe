import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glucosafe/core/theme/app_colors.dart';
import 'package:glucosafe/features/screening/presentation/pages/screening_detail_page.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_secure_storage.dart';
import 'helpers/http_mock.dart';
import 'helpers/widget_host.dart';

http.Response okJson(Object? data) =>
    jsonResponse({'success': true, 'message': 'ok', 'data': data});

Map<String, dynamic> detailJson({
  String label = 'Tinggi',
  Object? risk = 72.5,
  String? createdAt = '2026-12-01T10:00:00',
}) => {
      'id': 7,
      'created_at': createdAt,
      'risk_percent': risk,
      'risk_label': label,
      'bmi': '24.80',
      'height_cm': '168.00',
      'weight_kg': 70,
      'sex': 0,
      'high_bp': 1,
      'stroke': null,
      'user_id': 3,
      'updated_at': '2026-12-01T10:00:00',
    };

final recommendationsJson = [
  {'category': 'Nutrisi', 'title': 'Kurangi gula', 'description': 'Batasi minuman manis.'},
  {'category': 'Pemeriksaan', 'title': 'Cek gula darah', 'description': ''},
];

/// Menjawab detail dan rekomendasi sesuai alamatnya.
http.Response Function(http.Request) server({
  http.Response? detail,
  http.Response? recommendations,
}) {
  return (request) {
    if (request.url.path.endsWith('/recommendations')) {
      return recommendations ?? okJson(<dynamic>[]);
    }
    return detail ?? okJson(detailJson());
  };
}

Color? pillColor(WidgetTester tester, String text) {
  final container = tester.widget<Container>(
    find.ancestor(of: find.text(text), matching: find.byType(Container)).first,
  );
  return (container.decoration as BoxDecoration).color;
}

void main() {
  late FakeSecureStorage secure;

  setUp(() {
    secure = FakeSecureStorage.install();
    SharedPreferences.setMockInitialValues({});
  });

  void login() => secure.values['auth_token'] = 'token-test';

  Future<void> openDetail(WidgetTester tester, {double width = 400}) async {
    await pumpPage(tester, const ScreeningDetailPage(screeningId: 7), width: width);
    await tester.pumpAndSettle();
  }

  group('data berhasil dimuat', () {
    testWidgets('menampilkan ringkasan hasil dan memanggil dua alamat dengan token', (tester) async {
      login();
      final requests = <http.Request>[];

      await withMockClient(requests, server(), () async {
        await openDetail(tester);

        expect(find.text('Detail Skrining'), findsOneWidget);
        expect(find.text('72.5%'), findsOneWidget);
        expect(find.text('Risiko Tinggi'), findsOneWidget);
        expect(find.text('1 Desember 2026'), findsOneWidget);
        expect(find.text('24.8'), findsOneWidget);
        expect(find.text('168 cm'), findsOneWidget);
        expect(find.text('70 kg'), findsOneWidget);
        expect(
          find.text('Persentase adalah perkiraan model dari jawaban, bukan diagnosis medis.'),
          findsOneWidget,
        );

        expect(
          requests.map((r) => r.url.path),
          containsAll(['/api/screenings/7', '/api/screenings/7/recommendations']),
        );
        expect(requests.every((r) => r.headers['Authorization'] == 'Bearer token-test'), isTrue);
      });
    });

    testWidgets('jawaban skrining memakai label dan format yang benar, kolom internal disembunyikan', (tester) async {
      login();

      await withMockClient(<http.Request>[], server(), () async {
        await openDetail(tester);

        expect(find.text('Jawaban skrining'), findsOneWidget);
        expect(find.text('Jenis kelamin'), findsOneWidget);
        expect(find.text('Perempuan'), findsOneWidget);
        expect(find.text('Pernah didiagnosis tekanan darah tinggi'), findsOneWidget);
        expect(find.text('Ya'), findsOneWidget);

        expect(find.text('User Id'), findsNothing);
        expect(find.text('Updated At'), findsNothing);
        expect(find.text('Pernah terkena stroke'), findsNothing); // nilainya null
      });
    });

    testWidgets('daftar rekomendasi tampil beserta jumlahnya', (tester) async {
      login();

      await withMockClient(
        <http.Request>[],
        server(recommendations: okJson(recommendationsJson)),
        () async {
          await openDetail(tester);

          expect(find.text('2 rekomendasi'), findsOneWidget);
          expect(find.text('Kurangi gula'), findsOneWidget);
          expect(find.text('Batasi minuman manis.'), findsOneWidget);
          expect(find.text('Cek gula darah'), findsOneWidget);
        },
      );
    });

    testWidgets('tanpa rekomendasi: tampil keterangan kosong', (tester) async {
      login();

      await withMockClient(<http.Request>[], server(), () async {
        await openDetail(tester);

        expect(find.text('0 rekomendasi'), findsOneWidget);
        expect(find.text('Belum ada rekomendasi untuk hasil skrining ini.'), findsOneWidget);
      });
    });

    testWidgets('tanggal kosong: tampil "Tanggal tidak tersedia"', (tester) async {
      login();

      await withMockClient(
        <http.Request>[],
        server(detail: okJson(detailJson(createdAt: null))),
        () async {
          await openDetail(tester, width: 500);

          expect(find.text('Tanggal tidak tersedia'), findsOneWidget);
        },
      );
    });
  });

  group('warna label risiko', () {
    for (final c in [
      ('Tinggi', AppColors.redBg),
      ('SEDANG', AppColors.yellowBg), // huruf besar tetap dikenali
      ('Rendah', AppColors.greenBg),
    ]) {
      testWidgets('label ${c.$1} memakai warna yang sesuai', (tester) async {
        login();

        await withMockClient(
          <http.Request>[],
          server(detail: okJson(detailJson(label: c.$1))),
          () async {
            await openDetail(tester);

            expect(pillColor(tester, 'Risiko ${c.$1}'), c.$2);
          },
        );
      });
    }
  });

  group('galat', () {
    testWidgets('belum login: pesan tampil dan server tidak dipanggil', (tester) async {
      final requests = <http.Request>[];

      await withMockClient(requests, server(), () async {
        await openDetail(tester);

        expect(find.text('Pengguna belum login.'), findsOneWidget);
        expect(find.text('Coba Lagi'), findsOneWidget);
        expect(requests, isEmpty);
      });
    });

    testWidgets('skrining tidak ditemukan (404): pesan server tampil dengan tombol Coba Lagi', (tester) async {
      login();

      await withMockClient(
        <http.Request>[],
        server(
          detail: jsonResponse({'success': false, 'message': 'Skrining tidak ditemukan.'}, 404),
        ),
        () async {
          await openDetail(tester);

          expect(find.text('Skrining tidak ditemukan.'), findsOneWidget);
          expect(find.text('Coba Lagi'), findsOneWidget);
          expect(find.text('Risiko Tinggi'), findsNothing);
        },
      );
    });

    testWidgets('rekomendasi gagal: seluruh halaman menjadi galat (perilaku saat ini)', (tester) async {
      login();

      await withMockClient(
        <http.Request>[],
        server(
          recommendations: jsonResponse({'success': false, 'message': 'Rekomendasi gagal.'}, 500),
        ),
        () async {
          await openDetail(tester);

          expect(find.text('Rekomendasi gagal.'), findsOneWidget);
          expect(find.text('72.5%'), findsNothing);
        },
      );
    });

    testWidgets('Coba Lagi memuat ulang dan berhasil', (tester) async {
      login();
      var detailCalls = 0;

      await withMockClient(
        <http.Request>[],
        (r) {
          if (r.url.path.endsWith('/recommendations')) return okJson(<dynamic>[]);
          detailCalls++;
          return detailCalls == 1
              ? jsonResponse({'success': false, 'message': 'Server sibuk.'}, 500)
              : okJson(detailJson());
        },
        () async {
          await openDetail(tester);
          expect(find.text('Server sibuk.'), findsOneWidget);

          await tester.tap(find.text('Coba Lagi'));
          await tester.pumpAndSettle();

          expect(find.text('Risiko Tinggi'), findsOneWidget);
          expect(find.text('Coba Lagi'), findsNothing);
        },
      );
    });

    testWidgets('respons bukan JSON (500 HTML): halaman menampilkan galat dengan Coba Lagi', (tester) async {
      login();

      await withMockClient(
        <http.Request>[],
        server(detail: http.Response('<html>Internal Server Error</html>', 500)),
        () async {
          await openDetail(tester);

          expect(find.text('Coba Lagi'), findsOneWidget);
        },
      );
    });
  });

  group('navigasi', () {
    testWidgets('tombol Kembali menutup halaman', (tester) async {
      login();

      await withMockClient(<http.Request>[], server(), () async {
        await useTallScreen(tester);
        await pumpOnTopOfHome(tester, const ScreeningDetailPage(screeningId: 7));

        await tester.ensureVisible(find.text('Kembali'));
        await tester.tap(find.text('Kembali'));
        await tester.pumpAndSettle();

        expect(find.text('Detail Skrining'), findsNothing);
        expect(find.text('Beranda'), findsOneWidget);
      });
    });

    testWidgets('tombol Beranda kembali ke halaman paling awal', (tester) async {
      login();

      await withMockClient(<http.Request>[], server(), () async {
        await pumpOnTopOfHome(tester, const ScreeningDetailPage(screeningId: 7));

        await tester.ensureVisible(find.text('Beranda'));
        await tester.tap(find.text('Beranda'));
        await tester.pumpAndSettle();

        expect(find.text('Detail Skrining'), findsNothing);
        expect(find.text('Beranda'), findsOneWidget);
      });
    });

    testWidgets('panah kembali di header menutup halaman', (tester) async {
      login();

      await withMockClient(<http.Request>[], server(), () async {
        await pumpOnTopOfHome(tester, const ScreeningDetailPage(screeningId: 7));

        await tester.tap(find.byTooltip('Kembali'));
        await tester.pumpAndSettle();

        expect(find.text('Detail Skrining'), findsNothing);
      });
    });
  });

  group('catatan bug (belum dipenuhi)', () {
    testWidgets(
      'pesan galat tidak boleh teknis (FormatException)',
      (tester) async {
        login();

        await withMockClient(
          <http.Request>[],
          server(detail: http.Response('<html>Error</html>', 500)),
          () async {
            await openDetail(tester);

            expect(find.textContaining('FormatException'), findsNothing);
          },
        );
      },
      skip: true,
    );

    testWidgets(
      'data detail dengan tipe salah menampilkan galat, bukan crash (menunggu bukti)',
      (tester) async {
        login();

        await withMockClient(
          <http.Request>[],
          server(detail: okJson({'id': 7, 'risk_percent': 50, 'risk_label': 123})),
          () async {
            await openDetail(tester);

            expect(find.text('Coba Lagi'), findsOneWidget);
          },
        );
      },
      skip: false,
    );

    testWidgets(
      'data tanpa risk_percent dan risk_label tidak tampil sebagai "Risiko Rendah"',
      (tester) async {
        login();

        await withMockClient(
          <http.Request>[],
          server(detail: okJson({'id': 7})),
          () async {
            await openDetail(tester);

            expect(find.text('Risiko Rendah'), findsNothing);
          },
        );
      },
      skip: true,
    );

    testWidgets(
      'label risiko tak dikenal tidak boleh berwarna hijau',
      (tester) async {
        login();

        await withMockClient(
          <http.Request>[],
          server(detail: okJson(detailJson(label: 'Sangat Tinggi'))),
          () async {
            await openDetail(tester);

            expect(pillColor(tester, 'Risiko Sangat Tinggi'), isNot(AppColors.greenBg));
          },
        );
      },
      skip: true,
    );

    testWidgets(
      'tanggal UTC ditampilkan dalam zona waktu perangkat (hanya terlihat di zona WIB)',
      (tester) async {
        login();
        const months = [
          'Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni',
          'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember',
        ];
        final local = DateTime.parse('2026-11-30T20:00:00.000Z').toLocal();

        await withMockClient(
          <http.Request>[],
          server(detail: okJson(detailJson(createdAt: '2026-11-30T20:00:00.000Z'))),
          () async {
            await openDetail(tester);

            expect(
              find.text('${local.day} ${months[local.month - 1]} ${local.year}'),
              findsOneWidget,
            );
          },
        );
      },
      skip: true,
    );
  });
}