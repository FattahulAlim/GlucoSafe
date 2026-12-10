class ApiConfig {
  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'https://backend-glucosafe-production.up.railway.app',
  );

  static const String authPath = '/api/auth';
  static const String forgotPasswordPath = '$authPath/forgot-password';
  static const String resetPasswordPath = '$authPath/reset-password';
  static const String usersPath = '/api/users';
  static const String screeningsPath = '/api/screenings';

  static const Duration timeout = Duration(seconds: 30);

  static Map<String, String> get headers => {
    'Content-Type': 'application/json',
    'Accept': 'application/json',
  };

  static Map<String, String> headersWithAuth(String token) => {
    ...headers,
    'Authorization': 'Bearer $token',
  };

  /// Mengubah path foto relatif dari backend menjadi URL penuh yang valid.
  static String? resolvePhotoUrl(String? photoUrl) {
    if (photoUrl == null) return null;
    final trimmed = photoUrl.trim();
    if (trimmed.isEmpty) return null;
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    return trimmed.startsWith('/') ? '$baseUrl$trimmed' : '$baseUrl/$trimmed';
  }
}
