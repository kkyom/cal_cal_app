import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'app_identity.dart';
import 'responsive_content.dart';
import 'widgets/widgets.dart';

/// 설정 > 앱 정보. 버전 정보와 오픈소스 라이선스를 보여준다.
class AppInfoScreen extends StatefulWidget {
  const AppInfoScreen({super.key});

  @override
  State<AppInfoScreen> createState() => _AppInfoScreenState();
}

class _AppInfoScreenState extends State<AppInfoScreen> {
  String _version = '';

  @override
  void initState() {
    super.initState();
    _loadVersion();
  }

  Future<void> _loadVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      if (mounted) {
        setState(() => _version = info.version);
      }
    } catch (e) {
      debugPrint('앱 버전 조회 실패: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final version = _version;
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          '앱 정보',
        ),
      ),
      body: ResponsiveContent(
        child: ListView(
          padding: SettingsGroup.listPadding(context),
          children: [
            SettingsGroup(
              children: [
                SettingsRow(
                  icon: LucideIcons.info,
                  title: '버전',
                  value: version.isEmpty ? null : version,
                ),
                SettingsRow(
                  icon: LucideIcons.scrollText,
                  title: '오픈소스 라이선스',
                  onTap: () => showLicensePage(
                    context: context,
                    applicationName: appName,
                    applicationVersion: version,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
