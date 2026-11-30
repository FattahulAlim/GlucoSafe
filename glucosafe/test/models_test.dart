import 'package:flutter_test/flutter_test.dart';
import 'package:glucosafe/core/models/auth_models.dart';
import 'package:glucosafe/core/models/user.dart';

void main() {
  group('User', () {
    test('fromJson membaca semua kolom termasuk photo_url', () {
      final user = User.fromJson({
        'id': 7,
        'name': 'Siti',
        'email': 'siti@example.com',
        'photo_url': '/uploads/avatars/a.jpg',
      });

      expect(user.id, 7);
      expect(user.name, 'Siti');
      expect(user.email, 'siti@example.com');
      expect(user.photoUrl, '/uploads/avatars/a.jpg');
    });

    test('photo_url kosong menjadi null', () {
      final user = User.fromJson({'id': 1, 'name': 'A', 'email': 'a@b.c', 'photo_url': null});

      expect(user.photoUrl, isNull);
    });

    test('toJson memakai key yang sama dengan backend', () {
      const user = User(id: 7, name: 'Siti', email: 'siti@example.com');

      expect(user.toJson(), {
        'id': 7,
        'name': 'Siti',
        'email': 'siti@example.com',
        'photo_url': null,
      });
    });

    test('kolom wajib yang hilang melempar error', () {
      expect(() => User.fromJson({'id': 1, 'email': 'a@b.c'}), throwsA(isA<TypeError>()));
    });
  });

  group('LoginResponse', () {
    test('fromJson membaca token dan pengguna', () {
      final res = LoginResponse.fromJson({
        'token': 'jwt-abc',
        'user': {'id': 7, 'name': 'Siti', 'email': 'siti@example.com'},
      });

      expect(res.token, 'jwt-abc');
      expect(res.user.name, 'Siti');
    });

    test('data pengguna yang hilang melempar error', () {
      expect(() => LoginResponse.fromJson({'token': 'jwt-abc'}), throwsA(isA<TypeError>()));
    });
  });

  group('body permintaan (harus cocok dengan field yang dibaca backend)', () {
    test('LoginRequest', () {
      const request = LoginRequest(email: 'a@gmail.com', password: 'rahasia123');

      expect(request.toJson(), {'email': 'a@gmail.com', 'password': 'rahasia123'});
    });

    test('RegisterRequest', () {
      const request = RegisterRequest(name: 'Siti', email: 'a@gmail.com', password: 'rahasia123');

      expect(request.toJson(), {'name': 'Siti', 'email': 'a@gmail.com', 'password': 'rahasia123'});
    });

    test('ChangePasswordRequest', () {
      const request = ChangePasswordRequest(
        currentPassword: 'Lama123!',
        newPassword: 'Baru12345!',
        confirmNewPassword: 'Baru12345!',
      );

      expect(request.toJson(), {
        'currentPassword': 'Lama123!',
        'newPassword': 'Baru12345!',
        'confirmNewPassword': 'Baru12345!',
      });
    });
  });
}