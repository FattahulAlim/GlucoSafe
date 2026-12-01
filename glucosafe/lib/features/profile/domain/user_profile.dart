const Object _unset = Object();

/// Model representasi data profil pengguna GlucoSafe.
class UserProfile {
  final String name;
  final String email;
  final String initials;
  final int inspectionCount;
  final String lastInspectionDate;
  final String lastRiskStatus;
  final bool isVerified;
  final String? photoAsset;
  final String? photoUrl;

  const UserProfile({
    required this.name,
    required this.email,
    required this.initials,
    this.inspectionCount = 0,
    this.lastInspectionDate = 'Belum ada',
    this.lastRiskStatus = '',
    this.isVerified = true,
    this.photoAsset,
    this.photoUrl,
  });

  /// Data profil contoh untuk preview / pengujian statis
  static const UserProfile defaultUser = UserProfile(
    name: 'Rahmawati',
    email: 'rahmawati.santoso@email.com',
    initials: 'RW',
    inspectionCount: 5,
    lastInspectionDate: '14 Okt 2023',
    lastRiskStatus: 'Tidak Berisiko',
    isVerified: true,
  );

  /// Helper untuk mengekstrak inisial nama jika tidak ditentukan secara manual
  static String extractInitials(String fullName) {
    final parts = fullName.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts[0].isEmpty) return 'U';
    if (parts.length == 1) {
      return parts[0].substring(0, parts[0].length >= 2 ? 2 : 1).toUpperCase();
    }
    return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
  }

  UserProfile copyWith({
    String? name,
    String? email,
    String? initials,
    int? inspectionCount,
    String? lastInspectionDate,
    String? lastRiskStatus,
    bool? isVerified,
    Object? photoAsset = _unset,
    Object? photoUrl = _unset,
  }) {
    return UserProfile(
      name: name ?? this.name,
      email: email ?? this.email,
      initials: initials ?? this.initials,
      inspectionCount: inspectionCount ?? this.inspectionCount,
      lastInspectionDate: lastInspectionDate ?? this.lastInspectionDate,
      lastRiskStatus: lastRiskStatus ?? this.lastRiskStatus,
      isVerified: isVerified ?? this.isVerified,
      photoAsset: identical(photoAsset, _unset)
          ? this.photoAsset
          : photoAsset as String?,
      photoUrl: identical(photoUrl, _unset)
          ? this.photoUrl
          : photoUrl as String?,
    );
  }
}
