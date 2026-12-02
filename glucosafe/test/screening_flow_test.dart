import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glucosafe/features/screening/domain/screening_result.dart';
import 'package:glucosafe/features/screening/domain/screening_state.dart';
import 'package:glucosafe/features/screening/presentation/pages/screening_result_page.dart';
import 'package:glucosafe/features/screening/presentation/pages/screening_step1_page.dart';
import 'package:glucosafe/features/screening/presentation/pages/screening_step_4_page.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_secure_storage.dart';
import 'helpers/http_mock.dart';
import 'helpers/screening_helpers.dart';
import 'helpers/widget_host.dart';

const wide = 500.0;

final lanjut = find.widgetWithText(ElevatedButton, 'Lanjut');
final cekRisiko = find.text('Cek Risiko Saya');

Future<void> klikCekRisiko(WidgetTester tester) async {
  await tapVisible(tester, cekRisiko);
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  late FakeSecureStorage secure;

  setUp(() {
    secure = FakeSecureStorage.install();
    SharedPreferences.setMockInitialValues({});
    resetScreeningForm();
  });

  void login() => secure.values['auth_token'] = 'token-test';

  group('langkah 4: kondisi umum', () {
    testWidgets('tampilan awal: slider bawaan 3 dan 2 hari', (tester) async {
      await pumpPage(tester, const ScreeningStep4Page(), width: wide);

      expect(find.text('LANGKAH 4 DARI 4'), findsOneWidget);
      expect(find.text('100% Selesai'), findsOneWidget);
      expect(find.text('Kondisi Umum'), findsOneWidget);
      expect(find.text('Kondisi kesehatan secara umum'), findsOneWidget);
      expect(find.text('3 Hari'), findsOneWidget);
      expect(find.text('2 Hari'), findsOneWidget);
      expect(cekRisiko, findsOneWidget);
    });

    testWidgets('memilih kondisi umum menyimpan kode 1 sampai 5', (tester) async {
      await pumpPage(tester, const ScreeningStep4Page(), width: wide);

      await tapVisible(tester, find.text('Sangat\nBaik'));
      expect(screeningFormNotifier.value.genHlth, 1);

      await tapVisible(tester, find.text('Baik'));
      expect(screeningFormNotifier.value.genHlth, 2);

      await tapVisible(tester, find.text('Buruk'));
      expect(screeningFormNotifier.value.genHlth, 5);
    });

    testWidgets('menggeser slider memperbarui tampilan dan state', (tester) async {
      await pumpPage(tester, const ScreeningStep4Page(), width: wide);

      tester.widget<Slider>(find.byType(Slider).first).onChanged!(10);
      await tester.pump();
      tester.widget<Slider>(find.byType(Slider).last).onChanged!(20);
      await tester.pump();

      expect(find.text('10 Hari'), findsOneWidget);
      expect(find.text('20 Hari'), findsOneWidget);
      expect(screeningFormNotifier.value.mentHlth, 10);
      expect(screeningFormNotifier.value.physHlth, 20);
    });

    testWidgets('nilai bawaan slider (3 dan 2 hari) ikut tersimpan walau tidak disentuh', (tester) async {
      await pumpPage(tester, const ScreeningStep4Page(), width: wide);

      await tapVisible(tester, find.text('Baik'));

      expect(screeningFormNotifier.value.mentHlth, 3);
      expect(screeningFormNotifier.value.physHlth, 2);
    });

    testWidgets('tanpa memilih kondisi umum: peringatan dan server tidak dipanggil', (tester) async {
      login();
      updateScreeningForm((_) => completeForm);
      final requests = <http.Request>[];

      await withMockClient(requests, okPredict, () async {
        await pumpPage(tester, const ScreeningStep4Page(), width: wide);

        await klikCekRisiko(tester);

        expect(find.text('Pilih kondisi kesehatan umum Anda terlebih dahulu.'), findsOneWidget);
        expect(requests, isEmpty);
      });
    });

    testWidgets('langkah sebelumnya belum lengkap: peringatan dan server tidak dipanggil', (tester) async {
      login();
      final requests = <http.Request>[];

      await withMockClient(requests, okPredict, () async {
        await pumpPage(tester, const ScreeningStep4Page(), width: wide);

        await tapVisible(tester, find.text('Baik'));
        await klikCekRisiko(tester);

        expect(
          find.text('Mohon lengkapi seluruh langkah skrining sebelum melanjutkan.'),
          findsOneWidget,
        );
        expect(requests, isEmpty);
      });
    });

    testWidgets('sukses: POST prediksi dengan token, lalu pindah ke halaman hasil', (tester) async {
      login();
      updateScreeningForm((_) => completeForm);
      final requests = <http.Request>[];

      await withMockClient(requests, okPredict, () async {
        await pumpOnTopOfHome(tester, const ScreeningStep4Page(), width: wide);

        await tapVisible(tester, find.text('Baik'));
        await klikCekRisiko(tester);
        await tester.pumpAndSettle();

        expect(requests.single.method, 'POST');
        expect(requests.single.url.path, '/api/screenings/predict');
        expect(requests.single.headers['Authorization'], 'Bearer token-test');
        expect(find.text('Hasil Skrining'), findsOneWidget);
        expect(find.text('72%'), findsOneWidget);
        expect(find.text('LANGKAH 4 DARI 4'), findsNothing);
      });
    });

    testWidgets('ML tidak terjangkau (502): pesan server tampil dan tetap di langkah 4', (tester) async {
      login();
      updateScreeningForm((_) => completeForm);

      await withMockClient(
        <http.Request>[],
        (r) => jsonResponse({'success': false, 'message': 'Layanan prediksi tidak tersedia.'}, 502),
        () async {
          await pumpPage(tester, const ScreeningStep4Page(), width: wide);

          await tapVisible(tester, find.text('Baik'));
          await klikCekRisiko(tester);

          expect(find.text('Layanan prediksi tidak tersedia.'), findsOneWidget);
          expect(find.text('LANGKAH 4 DARI 4'), findsOneWidget);
          expect(cekRisiko, findsOneWidget); // tombol aktif kembali
        },
      );
    });

    testWidgets('belum login: pesan tampil dan server tidak dipanggil', (tester) async {
      updateScreeningForm((_) => completeForm);
      final requests = <http.Request>[];

      await withMockClient(requests, okPredict, () async {
        await pumpPage(tester, const ScreeningStep4Page(), width: wide);

        await tapVisible(tester, find.text('Baik'));
        await klikCekRisiko(tester);

        expect(find.text('Pengguna belum login. Silakan login terlebih dahulu.'), findsOneWidget);
        expect(requests, isEmpty);
      });
    });

    testWidgets('"Kembali ke Langkah Sebelumnya" menutup halaman', (tester) async {
      await pumpOnTopOfHome(tester, const ScreeningStep4Page(), width: wide);

      await tapVisible(tester, find.text('Kembali ke Langkah Sebelumnya'));
      await tester.pumpAndSettle();

      expect(find.text('LANGKAH 4 DARI 4'), findsNothing);
      expect(find.text('Beranda'), findsOneWidget);
    });
  });

  group('halaman hasil', () {
    final result = ScreeningResult.fromJson(predictJson());

    Future<void> openResult(
      WidgetTester tester, {
      ScreeningResult? hasil,
      VoidCallback? onSave,
      VoidCallback? onRestart,
    }) {
      return pumpPage(
        tester,
        ScreeningResultPage(
          result: hasil ?? result,
          form: fullForm,
          onSaveToHistory: onSave,
          onRestartScreening: onRestart,
        ),
        width: wide,
      );
    }

    testWidgets('menampilkan persentase, status, penjelasan, dan rekomendasi', (tester) async {
      await openResult(tester);

      expect(find.text('Hasil Skrining'), findsOneWidget);
      expect(find.text('72%'), findsOneWidget);
      expect(find.text('Risiko Tinggi'), findsOneWidget);
      expect(
        find.text('Sangat dianjurkan berkonsultasi dengan dokter atau fasilitas kesehatan.'),
        findsOneWidget,
      );
      expect(find.text('Dinilai dari 15 indikator kesehatan pada jawabanmu'), findsOneWidget);
      expect(find.text('2 Rekomendasi'), findsOneWidget);
      expect(find.text('Kurangi gula'), findsOneWidget);
      expect(find.text('Cek gula darah'), findsOneWidget);
      expect(
        find.text('Ini adalah alat skrining awal berbasis data survei mandiri, bukan pengganti diagnosis medis.'),
        findsOneWidget,
      );
    });

    testWidgets('ringkasan jawaban memakai label dan format yang benar', (tester) async {
      await openResult(tester);

      expect(find.text('Ringkasan jawaban skrining'), findsOneWidget);
      expect(find.text('Data diri'), findsOneWidget);
      expect(find.text('Riwayat kesehatan'), findsOneWidget);
      expect(find.text('Kebiasaan sehari-hari'), findsOneWidget);
      expect(find.text('Kondisi kesehatan'), findsOneWidget);
      expect(find.text('Perempuan'), findsOneWidget);
      expect(find.text('25–29 tahun'), findsOneWidget);
      expect(find.text('168 cm'), findsOneWidget);
      expect(find.text('70 kg'), findsOneWidget);
      expect(find.text('24.8'), findsOneWidget);
      expect(find.text('3 hari dari 30 hari terakhir'), findsOneWidget);
      expect(find.text('2 hari dari 30 hari terakhir'), findsOneWidget);
    });

    testWidgets('tanpa data form: ringkasan jawaban tidak tampil', (tester) async {
      await pumpPage(tester, ScreeningResultPage(result: result), width: wide);

      expect(find.text('Ringkasan jawaban skrining'), findsNothing);
      expect(find.text('72%'), findsOneWidget);
    });

    testWidgets('tanpa rekomendasi: keterangan kosong tampil', (tester) async {
      await openResult(tester, hasil: ScreeningResult.fromJson({'risk_percent': 72.4, 'risk_label': 'Tinggi'}));

      expect(find.text('0 Rekomendasi'), findsOneWidget);
      expect(find.text('Tidak ada rekomendasi tambahan untuk hasil ini.'), findsOneWidget);
    });

    testWidgets('tanpa hasil: halaman menampilkan keterangan belum tersedia', (tester) async {
      await pumpPage(tester, const ScreeningResultPage(), width: wide);

      expect(find.text('Hasil skrining belum tersedia.'), findsOneWidget);
    });

    for (final c in [
      (10.0, 'Rendah', 'Kondisi metabolik Anda terpantau stabil dalam batas aman.'),
      (40.0, 'Sedang', 'Ada kecenderungan risiko sedang yang dapat dicegah dengan perbaikan gaya hidup.'),
      (80.0, 'Tinggi', 'Sangat dianjurkan berkonsultasi dengan dokter atau fasilitas kesehatan.'),
    ]) {
      testWidgets('risiko ${c.$2} (${c.$1}%): status dan pesan sesuai', (tester) async {
        await openResult(
          tester,
          hasil: ScreeningResult.fromJson(predictJson(risk: c.$1, label: c.$2)),
        );

        expect(find.text('Risiko ${c.$2}'), findsOneWidget);
        expect(find.text(c.$3), findsOneWidget);
      });
    }

    testWidgets('onSaveToHistory kustom dipanggil tanpa memanggil server', (tester) async {
      var dipanggil = false;
      final requests = <http.Request>[];

      await withMockClient(requests, okPredict, () async {
        await openResult(tester, onSave: () => dipanggil = true);

        await tapVisible(tester, find.text('Simpan ke Riwayat'));

        expect(dipanggil, isTrue);
        expect(requests, isEmpty);
      });
    });

    testWidgets('simpan sukses: data terkirim, form dikosongkan, halaman hasil ditutup', (tester) async {
      login();
      updateScreeningForm((_) => fullForm);
      final requests = <http.Request>[];

      await withMockClient(
        requests,
        (r) => r.method == 'POST'
            ? jsonResponse({'success': true, 'message': 'ok', 'data': predictJson()}, 201)
            : jsonResponse({'success': true, 'message': 'ok', 'data': <dynamic>[]}),
        () async {
          await openResult(tester);

          await tapVisible(tester, find.text('Simpan ke Riwayat'));
          await tester.pump(const Duration(milliseconds: 600));

          final post = requests.first;
          expect(post.method, 'POST');
          expect(post.url.path, '/api/screenings');
          expect(post.headers['Authorization'], 'Bearer token-test');
          final body = jsonDecode(post.body) as Map<String, dynamic>;
          expect(body['risk_percent'], 72.4);
          expect(body['risk_label'], 'Tinggi');
          expect(body['sex'], 0);
          expect(body['gen_hlth'], 2);

          expect(screeningFormNotifier.value.sex, isNull);
          expect(find.text('Simpan ke Riwayat'), findsNothing);
        },
      );
    });

    testWidgets('simpan gagal: pesan server tampil dan jawaban tetap tersimpan', (tester) async {
      login();
      updateScreeningForm((_) => fullForm);

      await withMockClient(
        <http.Request>[],
        (r) => jsonResponse({'success': false, 'message': 'Gagal menyimpan ke server.'}, 500),
        () async {
          await openResult(tester);

          await tapVisible(tester, find.text('Simpan ke Riwayat'));
          await tester.pump(const Duration(milliseconds: 100));

          expect(find.text('Gagal menyimpan ke server.'), findsOneWidget);
          expect(find.text('Simpan ke Riwayat'), findsOneWidget);
          expect(screeningFormNotifier.value.sex, 0);
        },
      );
    });

    testWidgets('onRestartScreening kustom dipanggil', (tester) async {
      var dipanggil = false;
      await openResult(tester, onRestart: () => dipanggil = true);

      await tapVisible(tester, find.text('Skrining Ulang'));

      expect(dipanggil, isTrue);
    });

    testWidgets('Skrining Ulang membuka langkah 1', (tester) async {
      await pumpOnTopOfHome(
        tester,
        ScreeningResultPage(result: result, form: fullForm),
        width: wide,
      );

      await tapVisible(tester, find.text('Skrining Ulang'));
      await tester.pumpAndSettle();

      expect(find.text('LANGKAH 1 DARI 4'), findsOneWidget);
    });
  });

  testWidgets('alur lengkap: langkah 1 sampai 4 menghasilkan permintaan dan hasil yang benar', (tester) async {
    login();
    final requests = <http.Request>[];

    await withMockClient(requests, okPredict, () async {
      await pumpOnTopOfHome(tester, const ScreeningStep1Page(), width: wide);

      // Langkah 1
      await pickOption(tester, 'Pilih jenis kelamin', 'Perempuan');
      await pickOption(tester, 'Pilih rentang usia', '25–29 tahun');
      await fillBody(tester);
      await tapVisible(tester, lanjut);
      await tester.pumpAndSettle();
      expect(find.text('LANGKAH 2 DARI 4'), findsOneWidget);

      // Langkah 2
      await answerAll(tester, ['Ya', 'Tidak', 'Ya', 'Tidak', 'Ya']);
      await tapVisible(tester, lanjut);
      await tester.pumpAndSettle();
      expect(find.text('LANGKAH 3 DARI 4'), findsOneWidget);

      // Langkah 3
      await answerAll(tester, ['Tidak', 'Ya', 'Ya', 'Tidak']);
      await tapVisible(tester, lanjut);
      await tester.pumpAndSettle();
      expect(find.text('LANGKAH 4 DARI 4'), findsOneWidget);

      // Langkah 4
      await tapVisible(tester, find.text('Baik'));
      await klikCekRisiko(tester);
      await tester.pumpAndSettle();

      // Hasil
      expect(requests.single.url.path, '/api/screenings/predict');
      expect(jsonDecode(requests.single.body), expectedBackendBody());
      expect(find.text('Hasil Skrining'), findsOneWidget);
      expect(find.text('72%'), findsOneWidget);
      expect(find.text('Risiko Tinggi'), findsOneWidget);
      expect(find.text('Ringkasan jawaban skrining'), findsOneWidget);
    });
  });

  group('catatan bug (belum dipenuhi)', () {
    testWidgets(
      'Skrining Ulang mengosongkan jawaban sebelumnya',
      (tester) async {
        updateScreeningForm((_) => fullForm);
        await pumpOnTopOfHome(
          tester,
          ScreeningResultPage(result: ScreeningResult.fromJson(predictJson()), form: fullForm),
          width: wide,
        );

        await tapVisible(tester, find.text('Skrining Ulang'));
        await tester.pumpAndSettle();

        expect(
          tester.widget<TextField>(find.byType(TextField).at(0)).controller!.text,
          '',
        );
      },
      skip: true,
    );

    for (final c in [
      (25.0, 'Sedang', 'Ada kecenderungan risiko sedang yang dapat dicegah dengan perbaikan gaya hidup.'),
      (50.0, 'Tinggi', 'Sangat dianjurkan berkonsultasi dengan dokter atau fasilitas kesehatan.'),
    ]) {
      testWidgets(
        'pesan sesuai label server untuk ${c.$1}% (${c.$2})',
        (tester) async {
          await pumpPage(
            tester,
            ScreeningResultPage(
              result: ScreeningResult.fromJson(predictJson(risk: c.$1, label: c.$2)),
            ),
            width: wide,
          );

          expect(find.text(c.$3), findsOneWidget);
        },
        skip: true,
      );
    }
  });
}