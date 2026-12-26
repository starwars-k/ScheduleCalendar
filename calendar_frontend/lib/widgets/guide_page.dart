import 'package:calendar_frontend/app_theme.dart';
import 'package:calendar_frontend/payroll_page.dart';
import 'package:calendar_frontend/widgets/payroll_tutorial_overlay.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

class GuidePage extends StatelessWidget {
  final bool isJapanese;
  final String backendBaseUrl;
  final String authToken;
  final String currency;

  const GuidePage({
    super.key,
    required this.isJapanese,
    required this.backendBaseUrl,
    required this.authToken,
    required this.currency,
  });

  @override
  Widget build(BuildContext context) {
    final palette = AppThemePalette.of(context);
    return Scaffold(
      backgroundColor: palette.groupedBackground,
      appBar: AppBar(
        backgroundColor: palette.groupedBackground,
        foregroundColor: palette.text,
        title: Text(isJapanese ? 'ガイド' : 'Guide'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            color: palette.surface,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            child: ListTile(
              leading: Icon(CupertinoIcons.question_circle, color: palette.accent),
              title: Text(
                isJapanese ? '給与計算ガイド' : 'Payroll Guide',
                style: TextStyle(
                  color: palette.text,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Text(
                isJapanese
                    ? '給与計算の使い方をステップごとに案内します'
                    : 'Learn payroll calculation step by step',
                style: TextStyle(color: palette.secondaryText),
              ),
              trailing: Icon(
                CupertinoIcons.chevron_forward,
                size: 16,
                color: palette.secondaryText,
              ),
              onTap: () {
                PayrollTutorialController.instance.start(enteredFromGuide: true);
                Navigator.of(context).push(
                  CupertinoPageRoute<void>(
                    builder: (_) => PayrollPage(
                      events: const [],
                      currency: currency,
                      isJapanese: isJapanese,
                      backendBaseUrl: backendBaseUrl,
                      authToken: authToken,
                      onYearChanged: (_) async {},
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
