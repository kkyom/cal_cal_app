/// 영양성분표 스캔과 음식 사진 분석이 함께 쓰는 "사진 촬영 / 앨범에서 선택"
/// 선택지와 무료 인식 한도 관련 위젯.
library;

import 'package:flutter/material.dart';

import 'nutrition_scan_quota.dart';
import 'theme/theme.dart';

/// 남은 무료 인식 횟수(또는 구독 중) 표시 칩.
class ScanQuotaChip extends StatelessWidget {
  const ScanQuotaChip({super.key, required this.quota});

  final NutritionScanQuotaStatus quota;

  @override
  Widget build(BuildContext context) {
    final text = quota.isSubscribed
        ? 'AI 인식 무제한 이용 중'
        : '오늘 남은 무료 인식 ${quota.remaining}/$kFreeDailyScanLimit회';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.accentBlue10,
        borderRadius: BorderRadius.circular(AppRadius.pill),
      ),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: AppFontSize.caption,
          fontWeight: AppFontWeight.bold,
          color: AppColors.accentBlue,
        ),
      ),
    );
  }
}

/// 사진 소스 선택(영양성분표 스캔·음식 사진 분석) 선택지 한 줄(아이콘 + 라벨 + 설명).
class ScanSourceOption extends StatelessWidget {
  const ScanSourceOption({
    super.key,
    required this.icon,
    required this.label,
    required this.description,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String description;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.bgFieldTint,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Icon(icon, color: AppColors.accentBlue, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(
                        fontSize: AppFontSize.body,
                        fontWeight: AppFontWeight.bold,
                        color: Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      description,
                      style: const TextStyle(
                        fontSize: AppFontSize.small,
                        color: Colors.black45,
                        fontWeight: AppFontWeight.semibold,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: Colors.black26, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}

/// 오늘 무료 인식을 다 썼을 때 촬영/앨범 선택지 대신 보여주는 안내.
/// [onSubscribeTap]은 원래 구독 화면으로 이동시켰다 (결제 비활성화로 현재는 다이얼로그만 닫음).
class ScanQuotaExhaustedNotice extends StatelessWidget {
  const ScanQuotaExhaustedNotice({super.key, required this.onSubscribeTap});

  final VoidCallback onSubscribeTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.bgFieldTint,
            borderRadius: BorderRadius.circular(AppRadius.lg),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: const Icon(
                  Icons.bedtime_outlined,
                  color: AppColors.accentBlue,
                  size: 18,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '오늘 무료 인식을 모두 사용했어요',
                      style: TextStyle(
                        fontSize: AppFontSize.body,
                        fontWeight: AppFontWeight.bold,
                        color: Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '내일 다시 $kFreeDailyScanLimit회 무료로 이용할 수 있어요',
                      style: const TextStyle(
                        fontSize: AppFontSize.small,
                        color: Colors.black45,
                        fontWeight: AppFontWeight.semibold,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Material(
          color: AppColors.accentBlue,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          child: InkWell(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            onTap: onSubscribeTap,
            child: const Padding(
              padding: EdgeInsets.symmetric(vertical: 14),
              child: Center(
                child: Text(
                  '구독하고 기능 제한 없이 사용하기',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: AppFontSize.body,
                    fontWeight: AppFontWeight.bold,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
