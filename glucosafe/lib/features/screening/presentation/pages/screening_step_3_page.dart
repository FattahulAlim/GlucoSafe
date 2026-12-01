import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../profile/presentation/pages/profile_page.dart';
import '../../domain/screening_state.dart';
import './screening_step_4_page.dart';

class ScreeningStep3Page extends StatefulWidget {
  const ScreeningStep3Page({super.key});

  @override
  State<ScreeningStep3Page> createState() => _ScreeningStep3PageState();
}

class _ScreeningStep3PageState extends State<ScreeningStep3Page> {
  bool? _isSmoking;
  bool? _isExercising;
  bool? _eatFruits;
  bool? _eatVegetables;

  @override
  void initState() {
    super.initState();
    final form = screeningFormNotifier.value;
    if (form.smoker != null) _isSmoking = form.smoker == 1;
    if (form.physActivity != null) _isExercising = form.physActivity == 1;
    if (form.fruits != null) _eatFruits = form.fruits == 1;
    if (form.veggies != null) _eatVegetables = form.veggies == 1;
  }

  void _saveToNotifier() {
    updateScreeningForm(
      (f) => f.copyWith(
        smoker: _isSmoking == null ? null : (_isSmoking! ? 1 : 0),
        physActivity: _isExercising == null ? null : (_isExercising! ? 1 : 0),
        fruits: _eatFruits == null ? null : (_eatFruits! ? 1 : 0),
        veggies: _eatVegetables == null ? null : (_eatVegetables! ? 1 : 0),
      ),
    );
  }

  Widget _buildToggleQuestion({
    required String question,
    required bool? value,
    required ValueChanged<bool> onChanged,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [
          BoxShadow(
            color: Color(0x05000000),
            blurRadius: 4,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            question,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: 16),
          Container(
            height: 48,
            decoration: BoxDecoration(
              color: AppColors.inactiveBg,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    onTap: () {
                      onChanged(false);
                      _saveToNotifier();
                    },
                    child: Container(
                      decoration: BoxDecoration(
                        color: value == false
                            ? AppColors.brand
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        'Tidak',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: value == false ? Colors.white : AppColors.mute,
                        ),
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: GestureDetector(
                    onTap: () {
                      onChanged(true);
                      _saveToNotifier();
                    },
                    child: Container(
                      decoration: BoxDecoration(
                        color: value == true
                            ? AppColors.brand
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        'Ya',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: value == true ? Colors.white : AppColors.mute,
                        ),
                      ),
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

  @override
  Widget build(BuildContext context) {
    final bool canContinue =
        _isSmoking != null &&
        _isExercising != null &&
        _eatFruits != null &&
        _eatVegetables != null;

    return Scaffold(
      backgroundColor: AppColors.formBg,
      appBar: AppBar(
        backgroundColor: AppColors.formBg,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: AppColors.ink),
          onPressed: () {
            _saveToNotifier();
            Navigator.pop(context);
          },
        ),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: AppColors.brand,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(
                Icons.water_drop,
                color: Colors.white,
                size: 16,
              ),
            ),
            const SizedBox(width: 8),
            const Text(
              'Skrining',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: AppColors.ink,
              ),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16.0),
            child: InkWell(
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ProfilePage()),
              ),
              customBorder: const CircleBorder(),
              child: const CircleAvatar(
                backgroundColor: AppColors.brand,
                radius: 16,
                child: Icon(Icons.person, color: Colors.white, size: 20),
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          // Progress Bar
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: 16.0,
              vertical: 8.0,
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: const [
                    Expanded(
                      child: Text(
                        'LANGKAH 3 DARI 4',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: AppColors.brand,
                        ),
                      ),
                    ),
                    Text(
                      '75% Selesai',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: AppColors.brand,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Container(
                  height: 4,
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: AppColors.progressBg,
                    borderRadius: BorderRadius.circular(2),
                  ),
                  child: FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: 0.75,
                    child: Container(
                      decoration: BoxDecoration(
                        color: AppColors.brand,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Pola Gaya Hidup',
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                      color: AppColors.ink,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Kebiasaan aktivitas fisik dan nutrisi Anda sehari-hari.',
                    style: TextStyle(fontSize: 14, color: AppColors.mute),
                  ),
                  const SizedBox(height: 24),

                  _buildToggleQuestion(
                    question: 'Merokok minimal 100 batang seumur hidup?',
                    value: _isSmoking,
                    onChanged: (val) => setState(() => _isSmoking = val),
                  ),
                  _buildToggleQuestion(
                    question: 'Aktif berolahraga dalam 30 hari terakhir?',
                    value: _isExercising,
                    onChanged: (val) => setState(() => _isExercising = val),
                  ),
                  _buildToggleQuestion(
                    question: 'Konsumsi buah minimal 1x sehari?',
                    value: _eatFruits,
                    onChanged: (val) => setState(() => _eatFruits = val),
                  ),
                  _buildToggleQuestion(
                    question: 'Konsumsi sayur minimal 1x sehari?',
                    value: _eatVegetables,
                    onChanged: (val) => setState(() => _eatVegetables = val),
                  ),
                ],
              ),
            ),
          ),

          // Bottom Buttons
          SafeArea(
            top: false,
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: const BoxDecoration(color: AppColors.formBg),
              child: Row(
                children: [
                  Expanded(
                    flex: 1,
                    child: ElevatedButton(
                      onPressed: () {
                        _saveToNotifier();
                        Navigator.pop(context);
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.inactiveBg,
                        foregroundColor: AppColors.ink,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text(
                        'Kembali',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton(
                      onPressed: canContinue
                          ? () {
                              _saveToNotifier();
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => const ScreeningStep4Page(),
                                ),
                              );
                            }
                          : null,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.brand,
                        foregroundColor: Colors.white,
                        disabledBackgroundColor: AppColors.disabled,
                        disabledForegroundColor: Colors.white,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text(
                        'Lanjut',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
