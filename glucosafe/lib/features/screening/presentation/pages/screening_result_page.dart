import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../domain/recommendation_item.dart';
import '../../domain/risk_level.dart';
import '../../domain/screening_answer_formatter.dart';
import '../../domain/screening_form.dart';
import '../../domain/screening_result.dart';
import '../../domain/screening_state.dart';
import '../../../../core/services/screening_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/headbar.dart';
import '../../../history/presentation/pages/history_page.dart';
import '../../../profile/presentation/pages/profile_page.dart';
import 'screening_step1_page.dart';

/// Halaman Hasil Skrining GlucoSafe.
/// Menerima data hasil langsung dari backend (ScreeningResult).

class ScreeningResultPage extends StatefulWidget {
  const ScreeningResultPage({
    super.key,
    this.result,
    this.form,
    this.indicatorCount = 15,
    this.onSaveToHistory,
    this.onRestartScreening,
  });

  final ScreeningResult? result;
  final ScreeningForm? form;
  final int indicatorCount;
  final VoidCallback? onSaveToHistory;
  final VoidCallback? onRestartScreening;

  @override
  State<ScreeningResultPage> createState() => _ScreeningResultPageState();
}

class _ScreeningResultPageState extends State<ScreeningResultPage> {
  bool _isSaving = false;

  void _showMessage(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _handleSave() async {
    if (widget.onSaveToHistory != null) {
      widget.onSaveToHistory!();
      return;
    }

    final screeningResult = widget.result;
    if (screeningResult == null) return;

    setState(() => _isSaving = true);

    try {
      final form = screeningFormNotifier.value;
      final response = await ScreeningService().saveScreening(
        form: form,
        riskPercent: screeningResult.riskPercent,
        riskLabel: screeningResult.riskLabel,
      );

      if (!mounted) return;
      setState(() => _isSaving = false);

      if (response.success) {
        resetScreeningForm();
        _showMessage(context, 'Hasil skrining berhasil disimpan ke riwayat.');
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (context) => const HistoryPage()),
          (route) => false,
        );
      } else {
        _showMessage(
          context,
          response.message.isNotEmpty
              ? response.message
              : 'Gagal menyimpan ke riwayat.',
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      _showMessage(context, 'Terjadi kesalahan: ${e.toString()}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final screeningResult = widget.result;
    if (screeningResult == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Hasil Skrining')),
        body: const Center(child: Text('Hasil skrining belum tersedia.')),
      );
    }
    final actualPercent = screeningResult.riskPercent;
    final actualStatus = 'Risiko ${screeningResult.riskLabel}';
    final recList = screeningResult.recommendations;

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            // Header Bar
            HeadBar(
              title: 'Hasil Skrining',
              showBackButton: true,
              onBack: () => Navigator.maybePop(context),
              onProfile: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (context) => const ProfilePage()),
              ),
            ),

            // Scrollable Content
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 16,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Main Result Summary Card
                    _ResultSummaryCard(
                      percent: actualPercent,
                      statusText: actualStatus,
                      riskLabel: screeningResult.riskLabel,
                      indicatorCount: widget.indicatorCount,
                    ),

                    const SizedBox(height: 24),

                    if (widget.form case final screeningForm?) ...[
                      _ScreeningAnswersCard(form: screeningForm),
                      const SizedBox(height: 24),
                    ],

                    // Section Title: Rekomendasi Langkah Nyata
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Expanded(
                          child: Text(
                            'Rekomendasi Langkah Nyata',
                            style: TextStyle(
                              fontSize: 16,
                              height: 22 / 16,
                              fontWeight: FontWeight.w700,
                              color: AppColors.ink,
                            ),
                          ),
                        ),
                        Flexible(
                          child: Text(
                            '${recList.length} Rekomendasi',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              height: 18 / 13,
                              fontWeight: FontWeight.w600,
                              color: AppColors.greenText,
                            ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 12),

                    // Recommendation Cards List
                    if (recList.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          'Tidak ada rekomendasi tambahan untuk hasil ini.',
                          style: TextStyle(color: AppColors.slate),
                        ),
                      )
                    else
                      ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: recList.length,
                        separatorBuilder: (context, index) =>
                            const SizedBox(height: 12),
                        itemBuilder: (context, index) =>
                            _RecommendationCard(item: recList[index]),
                      ),

                    const SizedBox(height: 20),

                    // Medical Disclaimer Note
                    const Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.info_outline_rounded,
                          size: 16,
                          color: AppColors.mute,
                        ),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Ini adalah alat skrining awal berbasis data survei mandiri, bukan pengganti diagnosis medis.',
                            style: TextStyle(
                              fontSize: 12,
                              height: 16 / 12,
                              color: AppColors.mute,
                            ),
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 20),

                    // Action Button: Simpan ke Riwayat
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: ElevatedButton.icon(
                        onPressed: _isSaving ? null : _handleSave,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.brand,
                          foregroundColor: Colors.white,
                          disabledBackgroundColor: AppColors.disabled,
                          disabledForegroundColor: Colors.white,
                          elevation: 1,
                          shadowColor: const Color(0x1F000000),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: _isSaving
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  valueColor: AlwaysStoppedAnimation<Color>(
                                    Colors.white,
                                  ),
                                ),
                              )
                            : const Icon(
                                Icons.bookmark_outline_rounded,
                                size: 20,
                              ),
                        label: Text(
                          _isSaving ? 'Menyimpan...' : 'Simpan ke Riwayat',
                          style: const TextStyle(
                            fontSize: 16,
                            height: 22 / 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(height: 12),

                    // Action Button: Skrining Ulang
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: OutlinedButton.icon(
                        onPressed:
                            widget.onRestartScreening ??
                            () {
                              Navigator.pushAndRemoveUntil(
                                context,
                                MaterialPageRoute(
                                  builder: (context) =>
                                      const ScreeningStep1Page(),
                                ),
                                (route) => route.isFirst,
                              );
                            },
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.brand,
                          side: const BorderSide(
                            color: AppColors.brand,
                            width: 1.5,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        icon: const Icon(Icons.refresh_rounded, size: 20),
                        label: const Text(
                          'Skrining Ulang',
                          style: TextStyle(
                            fontSize: 16,
                            height: 22 / 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(height: 16),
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

/// Alias class name jika dipanggil sebagai `HasilSkriningPage`
typedef HasilSkriningPage = ScreeningResultPage;

// ───────────────────────── Card Ringkasan Hasil ─────────────────────────
class _ResultSummaryCard extends StatelessWidget {
  const _ResultSummaryCard({
    required this.percent,
    required this.statusText,
    required this.riskLabel,
    required this.indicatorCount,
  });

  final double percent;
  final String statusText;
  final String riskLabel;
  final int indicatorCount;

  @override
  Widget build(BuildContext context) {
    final risk = riskFromLabel(riskLabel, fallbackPercent: percent);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0F0F172A),
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          // Donut Progress Chart
          SizedBox(
            width: 170,
            height: 170,
            child: Stack(
              alignment: Alignment.center,
              children: [
                CustomPaint(
                  size: const Size(170, 170),
                  painter: _ResultGaugePainter(
                    percent: percent,
                    color: risk.color,
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${percent.round()}%',
                      style: const TextStyle(
                        fontSize: 40,
                        height: 44 / 40,
                        letterSpacing: -1,
                        fontWeight: FontWeight.w800,
                        color: AppColors.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    const SizedBox(
                      width: 90,
                      child: Text(
                        'Skor skrining\noleh model',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          height: 16 / 12,
                          color: AppColors.slate,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // Status Badge Pill
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: risk.bgColor,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: risk.color,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  statusText,
                  style: TextStyle(
                    fontSize: 14,
                    height: 18 / 14,
                    fontWeight: FontWeight.w700,
                    color: risk.badgeText,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // Alert Warning Box
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: risk.bgColor,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: risk.color.withValues(alpha: 0.25),
                width: 1,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 20,
                  height: 20,
                  margin: const EdgeInsets.only(top: 2),
                  decoration: BoxDecoration(
                    color: risk.color,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: const Text(
                    'i',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    risk.message.replaceAll('\n', ' '),
                    style: const TextStyle(
                      fontSize: 13,
                      height: 18 / 13,
                      color: AppColors.ink,
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // Penjelasan hasil
          Text(
            _riskExplanation(riskLabel),
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 14,
              height: 20 / 14,
              color: AppColors.slate,
            ),
          ),

          const SizedBox(height: 16),

          const Text(
            'Persentase ini adalah perkiraan model dari jawabanmu, '
            'bukan kepastian atau diagnosis diabetes.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              height: 16 / 12,
              color: AppColors.mute,
            ),
          ),

          const SizedBox(height: 16),

          // Indicator Count Chip
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.pillBg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: AppColors.greenBg,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Icon(
                    Icons.fact_check_outlined,
                    size: 18,
                    color: AppColors.greenText,
                  ),
                ),
                const SizedBox(width: 10),
                Flexible(
                  child: Text(
                    'Dinilai dari $indicatorCount indikator kesehatan pada jawabanmu',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 13,
                      height: 18 / 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.slate,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

String _riskExplanation(String riskLabel) => switch (riskLabel.toLowerCase()) {
  'rendah' => 'Model mengelompokkan hasil jawabanmu ke kategori risiko rendah. Tetap jaga pola hidup sehat dan periksa gula darah secara berkala.',
  'sedang' => 'Model mengelompokkan hasil jawabanmu ke kategori risiko sedang. Perbaiki kebiasaan sehat dan pertimbangkan pemeriksaan gula darah.',
  'tinggi' => 'Model mengelompokkan hasil jawabanmu ke kategori risiko tinggi. Disarankan berkonsultasi dengan tenaga kesehatan untuk pemeriksaan lebih lanjut.',
  _ => 'Kategori ini merupakan hasil penilaian model berdasarkan jawaban skriningmu.',
};

class _ScreeningAnswersCard extends StatelessWidget {
  const _ScreeningAnswersCard({required this.form});

  final ScreeningForm form;

  @override
  Widget build(BuildContext context) {
    final groups = <String, List<MapEntry<String, String>>>{
      'Data diri': [
        _answer('sex', form.sex),
        _answer('age', form.age),
        _answer('height_cm', form.heightCm),
        _answer('weight_kg', form.weightKg),
        _answer('bmi', form.bmiRounded),
      ],
      'Riwayat kesehatan': [
        _answer('high_bp', form.highBp),
        _answer('high_chol', form.highChol),
        _answer('stroke', form.stroke),
        _answer('heart_disease', form.heartDiseaseOrAttack),
        _answer('diff_walk', form.diffWalk),
      ],
      'Kebiasaan sehari-hari': [
        _answer('smoker', form.smoker),
        _answer('phys_activity', form.physActivity),
        _answer('fruits', form.fruits),
        _answer('veggies', form.veggies),
      ],
      'Kondisi kesehatan': [
        _answer('gen_hlth', form.genHlth),
        _answer('ment_hlth', form.mentHlth),
        _answer('phys_hlth', form.physHlth),
      ],
    };

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0F0F172A),
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Ringkasan jawaban skrining',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Berikut data yang kamu isi dan digunakan dalam penilaian.',
            style: TextStyle(fontSize: 13, color: AppColors.slate),
          ),
          for (final group in groups.entries) ...[
            const SizedBox(height: 16),
            Text(
              group.key,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: AppColors.greenText,
              ),
            ),
            for (final answer in group.value)
              _AnswerRow(label: answer.key, value: answer.value),
          ],
        ],
      ),
    );
  }

  MapEntry<String, String> _answer(String key, dynamic value) =>
      MapEntry(screeningAnswerLabel(key), formatScreeningAnswer(key, value));
}

class _AnswerRow extends StatelessWidget {
  const _AnswerRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(label, style: const TextStyle(color: AppColors.slate)),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                color: AppColors.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ───────────────────────── Recommendation Card ─────────────────────────
class _RecommendationCard extends StatelessWidget {
  const _RecommendationCard({required this.item});

  final RecommendationItem item;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.cardBg,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A0F172A),
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Icon Box Kiri
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: item.iconBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(item.icon, size: 24, color: item.iconColor),
              ),
              const SizedBox(width: 12),

              // Title
              Expanded(
                child: Text(
                  item.title,
                  style: const TextStyle(
                    fontSize: 15,
                    height: 20 / 15,
                    fontWeight: FontWeight.w700,
                    color: AppColors.ink,
                  ),
                ),
              ),

              const SizedBox(width: 8),

              // Category Badge Pill Right
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.pillBg,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    item.category,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      height: 14 / 11,
                      fontWeight: FontWeight.w600,
                      color: AppColors.slate,
                    ),
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 10),

          // Description Text
          Text(
            item.description,
            style: const TextStyle(
              fontSize: 13,
              height: 18 / 13,
              color: AppColors.slate,
            ),
          ),
        ],
      ),
    );
  }
}

// ───────────────────────── Painter Ring ─────────────────────────
class _ResultGaugePainter extends CustomPainter {
  _ResultGaugePainter({required this.percent, required this.color});

  final double percent;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final strokeWidth = 14.0;
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width - strokeWidth) / 2;

    // Background track ring
    final bgPaint = Paint()
      ..color = AppColors.trackLight
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    // Foreground progress arc
    final fgPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    // Full circle from top (-pi / 2)
    const startAngle = -math.pi / 2;
    const sweepAngleFull = 2 * math.pi;

    canvas.drawCircle(center, radius, bgPaint);

    final sweepAngleProgress =
        sweepAngleFull * (percent.clamp(0.0, 100.0) / 100.0);
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      startAngle,
      sweepAngleProgress,
      false,
      fgPaint,
    );
  }

  @override
  bool shouldRepaint(covariant _ResultGaugePainter oldDelegate) {
    return oldDelegate.percent != percent || oldDelegate.color != color;
  }
}
