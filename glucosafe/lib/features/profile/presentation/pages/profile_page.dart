import 'package:flutter/material.dart';

import '../../domain/user_profile.dart';
import '../../../../core/models/api_response.dart';
import '../../../../core/models/user.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/headbar.dart';
import '../../../../core/widgets/logout_dialog.dart';
import '../../../../core/services/screening_service.dart';
import '../../../../core/services/storage_service.dart';
import '../../../../core/services/auth_service.dart';
import '../../../../core/services/user_service.dart';
import '../../../auth/presentation/pages/login_page.dart';
import '../../../screening/domain/risk_level.dart';
import '../../../screening/domain/screening_result.dart';
import '../widgets/profile_action_button.dart';
import '../widgets/profile_avatar.dart';
import '../widgets/profile_info_tile.dart';
import './edit_profile_page.dart';
import './change_password_page.dart';

/// Halaman Profil Pengguna GlucoSafe.
/// Menampilkan informasi akun pengguna, ringkasan pemeriksaan,
/// serta opsi edit profil dan keluar dari akun.
class ProfilePage extends StatefulWidget {
  const ProfilePage({
    super.key,
    this.profile,
    this.onBack,
    this.loadUser,
    this.loadHistory,
  });

  /// Data profil pengguna yang ditampilkan. Jika null, mengambil dari backend/storage.
  final UserProfile? profile;

  /// Callback kustom ketika tombol kembali ditekan
  final VoidCallback? onBack;

  /// Pengambil profil pengguna opsional (untuk pengujian).
  final Future<ApiResponse<User>> Function()? loadUser;

  /// Pengambil data riwayat pemeriksaan opsional (untuk pengujian).
  final Future<ApiResponse<List<ScreeningResult>>> Function()? loadHistory;

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  static const List<String> _monthNames = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'Mei',
    'Jun',
    'Jul',
    'Agu',
    'Sep',
    'Okt',
    'Nov',
    'Des',
  ];

  final StorageService _storageService = StorageService();
  final UserService _userService = UserService();
  final AuthService _authService = AuthService();

  UserProfile _currentProfile = const UserProfile(
    name: 'Pengguna',
    email: '',
    initials: 'P',
  );
  Risk? _lastRisk;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    if (widget.profile != null) {
      _currentProfile = widget.profile!;
      _isLoading = false;
    } else {
      _loadProfile();
    }
  }

  Future<void> _loadProfile() async {
    // 1. Muat dari local storage dulu agar tampil cepat jika sudah tersedia
    final localUser = await _storageService.getUser();
    if (localUser != null && mounted) {
      setState(() {
        _currentProfile = _currentProfile.copyWith(
          name: localUser.name,
          email: localUser.email,
          initials: UserProfile.extractInitials(localUser.name),
          photoUrl: localUser.photoUrl,
        );
      });
    }

    // 2. Refresh profil & riwayat pemeriksaan secara paralel dari backend
    final loadUser = widget.loadUser ?? _userService.getProfile;
    final loadHistory = widget.loadHistory ?? ScreeningService().getHistory;
    try {
      final results = await Future.wait<Object>([loadUser(), loadHistory()]);
      if (!mounted) return;

      final profileRes = results[0];
      final historyRes = results[1];

      var nextProfile = _currentProfile;
      Risk? nextRisk = _lastRisk;

      if (profileRes is ApiResponse &&
          profileRes.success &&
          profileRes.data != null) {
        final u = profileRes.data;
        nextProfile = nextProfile.copyWith(
          name: u.name as String,
          email: u.email as String,
          initials: UserProfile.extractInitials(u.name as String),
          photoUrl: u.photoUrl as String?,
        );
      }

      if (historyRes is ApiResponse<List<ScreeningResult>> &&
          historyRes.success &&
          historyRes.data != null) {
        final records = [...historyRes.data!];
        if (records.isEmpty) {
          nextProfile = nextProfile.copyWith(
            inspectionCount: 0,
            lastInspectionDate: 'Belum ada',
            lastRiskStatus: '',
          );
          nextRisk = null;
        } else {
          records.sort(_newestFirst);
          final latest = records.first;
          final risk = riskFromLabel(
            latest.riskLabel,
            fallbackPercent: latest.riskPercent,
          );
          nextProfile = nextProfile.copyWith(
            inspectionCount: records.length,
            lastInspectionDate: _formatShortDate(latest.createdAt?.toLocal()),
            lastRiskStatus: risk.label,
          );
          nextRisk = risk;
        }
      }

      setState(() {
        _currentProfile = nextProfile;
        _lastRisk = nextRisk;
        _isLoading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  static int _newestFirst(ScreeningResult a, ScreeningResult b) {
    final da = a.createdAt;
    final db = b.createdAt;
    if (da != null && db != null) {
      final c = db.compareTo(da);
      if (c != 0) return c;
    } else if (da != null) {
      return -1;
    } else if (db != null) {
      return 1;
    }
    return b.id.compareTo(a.id);
  }

  static String _formatShortDate(DateTime? d) {
    if (d == null) return '-';
    return '${d.day} ${_monthNames[d.month - 1]} ${d.year}';
  }

  Future<void> _handleEditProfile() async {
    final updatedProfile = await Navigator.push<UserProfile>(
      context,
      MaterialPageRoute(
        builder: (context) => EditProfilePage(profile: _currentProfile),
      ),
    );

    if (!mounted) return;
    if (updatedProfile != null) {
      setState(() {
        _currentProfile = updatedProfile;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Profil berhasil diperbarui'),
          backgroundColor: AppColors.brand2,
        ),
      );
    } else if (widget.profile == null) {
      // Sinkronkan ulang jika user upload/hapus foto lalu menekan Batal/Kembali
      await _loadProfile();
    }
  }

  void _handleChangePassword() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ChangePasswordPage()),
    );
  }

  void _handleLogout() {
    LogoutDialog.show(
      context,
      onConfirmLogout: () async {
        await _authService.logout();
        if (!mounted) return;
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => const LoginPage()),
          (route) => false,
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final badgeBg = _lastRisk?.bgColor ?? const Color(0xFFCCFBF1);
    final badgeFg = _lastRisk?.badgeText ?? AppColors.brand2;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFD),
      body: SafeArea(
        child: Column(
          children: [
            // Header Bar
            HeadBar(
              title: 'Profil',
              showBackButton: true,
              onBack: widget.onBack ?? () => Navigator.maybePop(context),
              showLogo: true,
              showProfile: true,
              onProfile: () {}, // Sudah di halaman profil
            ),

            // Konten Profil
            Expanded(
              child: _isLoading
                  ? const Center(
                      child: CircularProgressIndicator(color: AppColors.brand),
                    )
                  : SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 20,
                      ),
                      child: Column(
                        children: [
                          // Kartu 1: Profil Pengguna (Avatar, Nama, Email)
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              vertical: 28,
                              horizontal: 20,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(20),
                              boxShadow: const [
                                BoxShadow(
                                  color: Color(0x0A0F172A),
                                  blurRadius: 16,
                                  offset: Offset(0, 4),
                                ),
                              ],
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                ProfileAvatar(
                                  initials: _currentProfile.initials,
                                  photoUrl: _currentProfile.photoUrl,
                                  size: 92,
                                  showVerifiedBadge: _currentProfile.isVerified,
                                ),
                                const SizedBox(height: 16),
                                Text(
                                  _currentProfile.name,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: 22,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: -0.3,
                                    color: AppColors.ink,
                                  ),
                                ),
                                if (_currentProfile.email.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    _currentProfile.email,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w400,
                                      color: Color(0xFF64748B),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),

                          const SizedBox(height: 16),

                          // Kartu 2: Ringkasan Pemeriksaan
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(20),
                              boxShadow: const [
                                BoxShadow(
                                  color: Color(0x0A0F172A),
                                  blurRadius: 16,
                                  offset: Offset(0, 4),
                                ),
                              ],
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                // Item 1: Jumlah pemeriksaan
                                ProfileInfoTile(
                                  icon: Icons.assignment_outlined,
                                  title: 'Jumlah pemeriksaan',
                                  value:
                                      '${_currentProfile.inspectionCount} kali',
                                ),

                                const SizedBox(height: 12),
                                const Divider(
                                  height: 1,
                                  thickness: 1,
                                  color: Color(0xFFF1F5F9),
                                ),
                                const SizedBox(height: 12),

                                // Item 2: Pemeriksaan terakhir
                                ProfileInfoTile(
                                  icon: Icons.calendar_today_outlined,
                                  title: 'Pemeriksaan terakhir',
                                  trailing: Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        _currentProfile.lastInspectionDate,
                                        style: const TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.ink,
                                        ),
                                      ),
                                      if (_currentProfile
                                          .lastRiskStatus
                                          .isNotEmpty) ...[
                                        const SizedBox(height: 4),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 10,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: badgeBg,
                                            borderRadius: BorderRadius.circular(
                                              999,
                                            ),
                                          ),
                                          child: Text(
                                            _currentProfile.lastRiskStatus,
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                              color: badgeFg,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),

                          const SizedBox(height: 24),

                          // Tombol Aksi: Edit Profil
                          ProfileActionButton.outline(
                            text: 'Edit Profil',
                            icon: Icons.edit_outlined,
                            onPressed: _handleEditProfile,
                          ),

                          const SizedBox(height: 12),

                          // Tombol Aksi: Ganti Kata Sandi
                          ProfileActionButton.outline(
                            text: 'Ganti Kata Sandi',
                            icon: Icons.lock_outline,
                            onPressed: _handleChangePassword,
                          ),

                          const SizedBox(height: 12),

                          // Tombol Aksi: Keluar dari Akun
                          ProfileActionButton.destructive(
                            text: 'Keluar dari Akun',
                            icon: Icons.logout_rounded,
                            onPressed: _handleLogout,
                          ),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
