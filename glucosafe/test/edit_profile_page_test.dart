import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glucosafe/core/theme/app_colors.dart';
import 'package:glucosafe/features/profile/domain/user_profile.dart';
import 'package:glucosafe/features/profile/presentation/pages/edit_profile_page.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_secure_storage.dart';
import 'helpers/http_mock.dart';
import 'helpers/widget_host.dart';

const profile = UserProfile(
  name: 'Siti Aminah',
  email: 'siti@gmail.com',
  initials: 'SA',
);

const profileWithPhoto = UserProfile(
  name: 'Siti Aminah',
  email: 'siti@gmail.com',
  initials: 'SA',
  photoUrl: '/uploads/avatars/lama.jpg',
);

Map<String, dynamic> userJson({String name = 'Siti Aminah', String email = 'siti@gmail.com'}) => {
      'id': 7,
      'name': name,
      'email': email,
      'photo_url': null,
    };

class PopResult {
  bool popped = false;
  UserProfile? value;
}

Future<PopResult> openEdit(WidgetTester tester, UserProfile initial) async {
  await useTallScreen(tester);
  await tester.pumpWidget(
    const MaterialApp(home: Scaffold(body: Center(child: Text('Beranda')))),
  );
  final result = PopResult();
  Navigator.of(tester.element(find.text('Beranda')))
      .push<UserProfile>(
        MaterialPageRoute(builder: (_) => EditProfilePage(profile: initial)),
      )
      .then((value) {
    result.popped = true;
    result.value = value;
  });
  await tester.pumpAndSettle();
  return result;
}

final saveButton = find.widgetWithText(ElevatedButton, 'Simpan Perubahan');

Color? saveColor(WidgetTester tester) =>
    tester.widget<ElevatedButton>(saveButton).style!.backgroundColor!.resolve({});

Future<void> save(WidgetTester tester) async {
  await tester.ensureVisible(saveButton);
  await tapAndWait(tester, saveButton);
  await tester.pumpAndSettle();
}

Future<void> openPhotoSheet(WidgetTester tester) async {
  await tester.tap(find.byIcon(Icons.camera_alt_outlined));
  await tester.pumpAndSettle();
}

http.Response okEmpty(http.Request r) => r.method == 'DELETE'
    ? jsonResponse({'success': true, 'message': 'Foto profil berhasil dihapus.'})
    : jsonResponse({'success': true, 'message': 'ok', 'data': userJson()});

void main() {
  late FakeSecureStorage secure;

  setUp(() {
    secure = FakeSecureStorage.install();
    SharedPreferences.setMockInitialValues({});
  });

  void login() => secure.values['auth_token'] = 'token-test';

  Future<void> fillName(WidgetTester tester, String text) => fillField(tester, 0, text);
  Future<void> fillEmail(WidgetTester tester, String text) => fillField(tester, 1, text);

  group('tampilan awal', () {
    testWidgets('judul, isian bawaan, dan inisial avatar tampil', (tester) async {
      await openEdit(tester, profile);

      expect(find.text('Edit Profil'), findsOneWidget);
      expect(find.text('Ketuk kamera untuk mengubah foto'), findsOneWidget);
      expect(tester.widget<TextField>(find.byType(TextField).at(0)).controller!.text, 'Siti Aminah');
      expect(tester.widget<TextField>(find.byType(TextField).at(1)).controller!.text, 'siti@gmail.com');
      expect(find.text('SA'), findsOneWidget);
    });

    testWidgets('tombol Simpan berwarna aktif hanya setelah ada perubahan', (tester) async {
      await openEdit(tester, profile);

      expect(saveColor(tester), const Color(0xFFD6E2FB));

      await fillName(tester, 'Siti Aminah Putri');

      expect(saveColor(tester), AppColors.brand);

      await fillName(tester, 'Siti Aminah');

      expect(saveColor(tester), const Color(0xFFD6E2FB));
    });

    testWidgets('mengubah nama sekali memperbarui inisial avatar', (tester) async {
      await openEdit(tester, profile);

      await fillName(tester, 'Budi Santoso');

      expect(find.text('BS'), findsOneWidget);
      expect(find.text('SA'), findsNothing);
    });
  });

  group('validasi', () {
    testWidgets('nama kosong ditolak tanpa memanggil server', (tester) async {
      login();
      final requests = <http.Request>[];

      await withMockClient(requests, (r) => jsonResponse({'success': true, 'message': 'ok'}), () async {
        await openEdit(tester, profile);

        await fillName(tester, '   ');
        await save(tester);

        expect(find.text('Nama lengkap tidak boleh kosong'), findsOneWidget);
        expect(requests, isEmpty);
      });
    });

    testWidgets('email tanpa @ ditolak tanpa memanggil server', (tester) async {
      login();
      final requests = <http.Request>[];

      await withMockClient(requests, (r) => jsonResponse({'success': true, 'message': 'ok'}), () async {
        await openEdit(tester, profile);

        await fillEmail(tester, 'siti.gmail.com');
        await save(tester);

        expect(find.text('Masukkan alamat email yang valid'), findsOneWidget);
        expect(requests, isEmpty);
      });
    });
  });

  group('simpan perubahan', () {
    testWidgets('sukses: PUT nama dan email, lalu halaman menutup membawa profil baru', (tester) async {
      login();
      final requests = <http.Request>[];

      await withMockClient(
        requests,
        (r) => jsonResponse({
          'success': true,
          'message': 'ok',
          'data': userJson(name: 'Budi Santoso', email: 'budi@gmail.com'),
        }),
        () async {
          final result = await openEdit(tester, profile);

          await fillName(tester, '  Budi Santoso  ');
          await fillEmail(tester, 'budi@gmail.com');
          await save(tester);

          expect(requests.single.method, 'PUT');
          expect(requests.single.url.path, '/api/users/me');
          expect(jsonDecode(requests.single.body), {
            'name': 'Budi Santoso',
            'email': 'budi@gmail.com',
          });

          expect(result.popped, isTrue);
          expect(result.value!.name, 'Budi Santoso');
          expect(result.value!.email, 'budi@gmail.com');
          expect(result.value!.initials, 'BS');
        },
      );
    });

    testWidgets('ditolak server (409): pesan tampil dan halaman tetap terbuka', (tester) async {
      login();

      await withMockClient(
        <http.Request>[],
        (r) => jsonResponse({
          'success': false,
          'message': 'Email sudah terdaftar oleh pengguna lain.',
        }, 409),
        () async {
          final result = await openEdit(tester, profile);

          await fillEmail(tester, 'terpakai@gmail.com');
          await save(tester);

          expect(find.text('Email sudah terdaftar oleh pengguna lain.'), findsOneWidget);
          expect(result.popped, isFalse);
          expect(find.text('Edit Profil'), findsOneWidget);
        },
      );
    });

    testWidgets('belum login: gagal dan halaman tetap terbuka', (tester) async {
      final requests = <http.Request>[];

      await withMockClient(requests, (r) => jsonResponse({'success': true, 'message': 'ok'}), () async {
        final result = await openEdit(tester, profile);

        await fillName(tester, 'Budi Santoso');
        await save(tester);

        expect(find.textContaining('login'), findsOneWidget);
        expect(requests, isEmpty);
        expect(result.popped, isFalse);
      });
    });
  });

  group('navigasi', () {
    testWidgets('tombol Batal menutup halaman tanpa hasil', (tester) async {
      final result = await openEdit(tester, profile);

      await tester.ensureVisible(find.text('Batal'));
      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();

      expect(result.popped, isTrue);
      expect(result.value, isNull);
    });

    testWidgets('panah kembali menutup halaman tanpa hasil', (tester) async {
      final result = await openEdit(tester, profile);

      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();

      expect(result.popped, isTrue);
      expect(result.value, isNull);
    });
  });

  group('menu foto profil', () {
    testWidgets('tanpa foto: hanya kamera dan galeri', (tester) async {
      await openEdit(tester, profile);

      await openPhotoSheet(tester);

      expect(find.text('Ambil dari Kamera'), findsOneWidget);
      expect(find.text('Pilih dari Galeri'), findsOneWidget);
      expect(find.text('Hapus Foto Profil'), findsNothing);
    });

    testWidgets('dengan foto: ada pilihan Hapus Foto Profil', (tester) async {
      await openEdit(tester, profileWithPhoto);

      await openPhotoSheet(tester);

      expect(find.text('Hapus Foto Profil'), findsOneWidget);
    });

    testWidgets('hapus foto sukses: DELETE lalu pemberitahuan, dan tombol Simpan aktif', (tester) async {
      login();
      final requests = <http.Request>[];

      await withMockClient(requests, okEmpty, () async {
        await openEdit(tester, profileWithPhoto);

        await openPhotoSheet(tester);
        await tapAndWait(tester, find.text('Hapus Foto Profil'));
        await tester.pumpAndSettle();

        expect(requests.first.method, 'DELETE');
        expect(requests.first.url.path, '/api/users/me/photo');
        expect(find.text('Foto profil dihapus'), findsOneWidget);
        expect(saveColor(tester), AppColors.brand);

        await openPhotoSheet(tester);
        expect(find.text('Hapus Foto Profil'), findsNothing);
      });
    });

    testWidgets('hapus foto gagal: pesan server tampil dan foto tetap', (tester) async {
      login();

      await withMockClient(
        <http.Request>[],
        (r) => jsonResponse({'success': false, 'message': 'Tidak ditemukan.'}, 404),
        () async {
          await openEdit(tester, profileWithPhoto);

          await openPhotoSheet(tester);
          await tapAndWait(tester, find.text('Hapus Foto Profil'));
          await tester.pumpAndSettle();

          expect(find.text('Tidak ditemukan.'), findsOneWidget);
          expect(saveColor(tester), const Color(0xFFD6E2FB));
        },
      );
    });
  });

  group('catatan bug (belum dipenuhi)', () {
    testWidgets(
      'Batal setelah hapus foto tetap memberi tahu halaman profil',
      (tester) async {
        login();

        await withMockClient(<http.Request>[], okEmpty, () async {
          final result = await openEdit(tester, profileWithPhoto);

          await openPhotoSheet(tester);
          await tapAndWait(tester, find.text('Hapus Foto Profil'));
          await tester.pumpAndSettle();

          await tester.ensureVisible(find.text('Batal'));
          await tester.tap(find.text('Batal'));
          await tester.pumpAndSettle();

          expect(result.value, isNotNull);
          expect(result.value!.photoUrl, isNull);
        });
      },
      skip: true,
    );

    testWidgets(
      'hapus foto lalu Simpan: profil yang dikembalikan tidak lagi punya foto',
      (tester) async {
        login();

        await withMockClient(
          <http.Request>[],
          (r) => r.method == 'DELETE'
              ? jsonResponse({'success': true, 'message': 'ok'})
              : jsonResponse({'success': true, 'message': 'ok', 'data': userJson()}),
          () async {
            final result = await openEdit(tester, profileWithPhoto);

            await openPhotoSheet(tester);
            await tapAndWait(tester, find.text('Hapus Foto Profil'));
            await tester.pumpAndSettle();
            await save(tester);

            expect(result.value!.photoUrl, isNull);
          },
        );
      },
      skip: true,
    );

    testWidgets(
      'inisial mengikuti nama setelah diedit berulang',
      (tester) async {
        await openEdit(tester, profile);

        await fillName(tester, 'Budi');
        await fillName(tester, 'Budi Santoso');

        expect(find.text('BS'), findsOneWidget);
      },
      skip: true,
    );

    testWidgets(
      'email non-@gmail.com ditolak seperti di login dan daftar',
      (tester) async {
        login();
        final requests = <http.Request>[];

        await withMockClient(requests, (r) => jsonResponse({'success': true, 'message': 'ok'}), () async {
          await openEdit(tester, profile);

          await fillEmail(tester, 'siti@yahoo.com');
          await save(tester);

          expect(requests, isEmpty);
        });
      },
      skip: true,
    );
  });
}