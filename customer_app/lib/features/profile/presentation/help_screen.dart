import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';

/// Bantuan: pertanyaan yang paling sering muncul, dijawab sesuai perilaku aplikasi.
///
/// Isinya sengaja statis — bukan ditarik dari server. Yang bisa salah kalau tertinggal adalah
/// teksnya, bukan alur pemesanan; menambah endpoint khusus untuk ini belum sebanding.
class HelpScreen extends StatelessWidget {
  const HelpScreen({super.key});

  static const _faq = <(String, String)>[
    (
      'Bagaimana cara memesan?',
      'Pilih layanan Motor di beranda, tentukan titik jemput dan tujuan, lalu tekan tombol '
          'pesan. Kalau punya voucher, pilih dulu supaya potongannya dihitung bersama tarif akhir.',
    ),
    (
      'Bagaimana kalau driver tidak kunjung datang?',
      'Buka order yang sedang berjalan dari tab Aktivitas atau banner di beranda, lalu batalkan '
          'dari sana. Pembatalan tidak memotong saldo untuk perjalanan yang tidak dimulai.',
    ),
    (
      'Bagaimana menambah alamat favorit?',
      'Buka Pengaturan → Alamat tersimpan. Alamat disimpan di perangkat ini, jadi tidak ikut '
          'tersinkron ke ponsel lain.',
    ),
    (
      'Bagaimana mengubah nama atau nomor telepon?',
      'Buka Pengaturan → Profil. Email tidak bisa diubah karena dipakai untuk masuk.',
    ),
    (
      'Di mana melihat riwayat perjalanan?',
      'Tab Aktivitas menampilkan semua order — selesai maupun dibatalkan — beserta detailnya.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: const Text('Bantuan')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          children: [
            const Text('Pertanyaan umum', style: AppTypography.sectionTitle),
            const SizedBox(height: AppSpacing.md),
            for (final (question, answer) in _faq)
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                child: _FaqTile(question: question, answer: answer),
              ),
            const SizedBox(height: AppSpacing.xl),
            const Text('Masih butuh bantuan?', style: AppTypography.sectionTitle),
            const SizedBox(height: AppSpacing.sm),
            const Text(
              'Sampaikan kendala lewat email yang kamu pakai saat mendaftar. Sertakan kode '
              'order bila masalahnya menyangkut satu perjalanan tertentu — kode itu yang '
              'memudahkan kami menemukan catatannya.',
              style: TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
                height: 1.5,
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
          ],
        ),
      ),
    );
  }
}

class _FaqTile extends StatelessWidget {
  const _FaqTile({required this.question, required this.answer});

  final String question;
  final String answer;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.border),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: ExpansionTile(
          shape: const Border(),
          collapsedShape: const Border(),
          tilePadding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
          childrenPadding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            0,
            AppSpacing.lg,
            AppSpacing.lg,
          ),
          title: Text(
            question,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: AppColors.textPrimary,
            ),
          ),
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                answer,
                style: const TextStyle(
                  fontSize: 13,
                  color: AppColors.textSecondary,
                  height: 1.5,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
