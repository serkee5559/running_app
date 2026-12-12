import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../services/firebase_run_service.dart';
import '../services/health_sync_service.dart';
import '../services/kakao_auth_service.dart';
import '../widgets/forui_components.dart';
import 'my_run_screen.dart';
import 'policy_detail_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  static const String appVersion = '1.0.0';
  static const String buildNumber = '1';

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  static const Color _tealPrimary = Color(0xFF3592FD);
  static const String _recordsKey = 'my_run_records_v1';
  static const String _appleKey = 'sync_apple_v1';
  static const String _androidKey = 'sync_android_v1';

  final KakaoAuthService _kakaoAuth = KakaoAuthService();
  final FirebaseRunService _firebaseRuns = FirebaseRunService();
  final HealthSyncService _healthSync = HealthSyncService();

  KakaoUserProfile? _profile;
  bool _isSyncing = false;
  bool _appleHealthConnected = false;
  bool _healthConnectConnected = false;

  bool get _isIOS =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
  bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final savedProfile = await _kakaoAuth.getSavedProfile();
    if (!mounted) return;
    setState(() {
      _profile = savedProfile;
      _appleHealthConnected = prefs.getBool(_appleKey) ?? false;
      _healthConnectConnected = prefs.getBool(_androidKey) ?? false;
    });
    if (savedProfile != null) {
      final remoteSync =
          await _firebaseRuns.fetchSyncSettings(savedProfile.userId);
      if (mounted && remoteSync != null) {
        setState(() {
          _appleHealthConnected = remoteSync.apple;
          _healthConnectConnected = remoteSync.android;
        });
      }
    }
  }

  Future<void> _saveSyncSettingsToFirebase() async {
    if (_profile == null) return;
    await _firebaseRuns.saveSyncSettings(
      userId: _profile!.userId,
      garmin: false,
      apple: _appleHealthConnected,
      android: _healthConnectConnected,
    );
  }

  Future<void> _mergeAndSaveRecords(List<RunRecord> incoming) async {
    if (incoming.isEmpty) return;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_recordsKey);
    List<RunRecord> current = [];
    if (raw != null && raw.isNotEmpty) {
      try {
        current = (jsonDecode(raw) as List<dynamic>)
            .map((e) => RunRecord.fromJson(e as Map<String, dynamic>))
            .toList();
      } catch (_) {}
    }

    final currentById = {for (final r in current) r.id: r};
    final incomingById = {for (final r in incoming) r.id: r};

    // 기존 기록에 새 소스 정보(Apple Health -> Garmin/Strava)를 우선 반영
    final combined = <RunRecord>[
      ...incoming,
      ...current.where((r) => !incomingById.containsKey(r.id)),
    ];

    final deduplicated = HealthSyncService.deduplicateRunsByPriority(combined);
    final deduplicatedIds = deduplicated.map((r) => r.id).toSet();

    await prefs.setString(
      _recordsKey,
      jsonEncode(deduplicated.map((e) => e.toJson()).toList()),
    );

    if (_profile != null) {
      for (final rec in deduplicated) {
        final prev = currentById[rec.id];
        if (prev == null || prev.source != rec.source) {
          await _firebaseRuns.saveRun(_profile!.userId, rec);
        }
      }
      for (final old in current) {
        if (old.id.startsWith('health_') && !deduplicatedIds.contains(old.id)) {
          await _firebaseRuns.deleteRun(_profile!.userId, old.id);
        }
      }
    }
  }

  Future<void> _handleKakaoLogin() async {
    if (!kIsWeb && !_isIOS && !_isAndroid) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('카카오 로그인은 iOS, Android, Chrome(웹)에서 지원됩니다.'),
          duration: Duration(seconds: 3),
        ),
      );
      return;
    }
    if (!KakaoAuthService.isConfigured) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('카카오 로그인 설정이 필요합니다.'),
          duration: Duration(seconds: 3),
        ),
      );
      return;
    }

    try {
      final profile = await _kakaoAuth.login();
      if (profile != null && mounted) {
        setState(() => _profile = profile);
        final remoteRuns = await _firebaseRuns.fetchUserRuns(profile.userId);
        if (remoteRuns.isNotEmpty) {
          final deduplicated =
              HealthSyncService.deduplicateRunsByPriority(remoteRuns);
          final prefs = await SharedPreferences.getInstance();
          await prefs.setString(
            _recordsKey,
            jsonEncode(deduplicated.map((e) => e.toJson()).toList()),
          );
        }
        final remoteSync =
            await _firebaseRuns.fetchSyncSettings(profile.userId);
        if (mounted && remoteSync != null) {
          setState(() {
            _appleHealthConnected = remoteSync.apple;
            _healthConnectConnected = remoteSync.android;
          });
        }
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('${profile.nickname}님, 로그인되었습니다.')),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('카카오 로그인 실패: $e')),
        );
      }
    }
  }

  Future<void> _handleKakaoLogout() async {
    await _kakaoAuth.logout();
    if (mounted) {
      setState(() => _profile = null);
    }
  }

  Future<HealthSyncResult?> _syncHealthWorkouts({
    bool showDialogOnEmptyOrError = true,
  }) async {
    if (_isSyncing) return null;
    setState(() => _isSyncing = true);
    HealthSyncResult? result;
    try {
      final res = await _healthSync.fetchRecentRunningWorkouts(days: 90);
      result = res;
      if (res.authorized && res.records.isNotEmpty) {
        await _mergeAndSaveRecords(res.records);
      }
      if (mounted) {
        if (showDialogOnEmptyOrError &&
            (!res.authorized || res.records.isEmpty)) {
          await showDialog<void>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: Text(res.authorized ? '불러올 기록 없음' : '건강 권한 확인 필요'),
              content: Text(res.message),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('확인'),
                ),
              ],
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(res.message),
              duration: const Duration(seconds: 4),
            ),
          );
        }
      }
    } finally {
      if (mounted) {
        setState(() => _isSyncing = false);
      }
    }
    return result;
  }

  Future<void> _toggleProvider(String provider) async {
    if (_isSyncing) return;
    final prefs = await SharedPreferences.getInstance();
    String msg = '';

    if (provider == 'apple') {
      final next = !_appleHealthConnected;
      if (next) {
        final res = await _syncHealthWorkouts(showDialogOnEmptyOrError: true);
        final connected = res != null && res.authorized;
        await prefs.setBool(_appleKey, connected);
        if (mounted) setState(() => _appleHealthConnected = connected);
      } else {
        await prefs.setBool(_appleKey, false);
        if (mounted) setState(() => _appleHealthConnected = false);
        msg = 'Apple 건강 연동이 해제되었습니다.';
      }
    } else {
      final next = !_healthConnectConnected;
      if (next) {
        final res = await _syncHealthWorkouts(showDialogOnEmptyOrError: true);
        final connected = res != null && res.authorized;
        await prefs.setBool(_androidKey, connected);
        if (mounted) setState(() => _healthConnectConnected = connected);
      } else {
        await prefs.setBool(_androidKey, false);
        if (mounted) setState(() => _healthConnectConnected = false);
        msg = 'Android 헬스 커넥트 연동이 해제되었습니다.';
      }
    }

    await _saveSyncSettingsToFirebase();

    if (mounted && msg.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg), duration: const Duration(seconds: 3)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          '설정',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // 계정 로그인 섹션
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '계정 연결',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF222222),
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    '카카오톡으로 로그인하면 달리기 기록이 안전하게 저장됩니다.',
                    style: TextStyle(fontSize: 12.5, color: Color(0xFF666666)),
                  ),
                  const SizedBox(height: 14),
                  if (_profile == null)
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton.icon(
                        onPressed: _handleKakaoLogin,
                        icon: const Icon(Icons.chat_bubble, size: 18),
                        label: const Text(
                          '카카오톡으로 시작하기',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFFEE500),
                          foregroundColor: const Color(0xFF191919),
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    )
                  else
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 18,
                          backgroundColor: const Color(0xFFFEE500),
                          backgroundImage: (_profile!.profileImageUrl != null &&
                                  _profile!.profileImageUrl!.isNotEmpty)
                              ? NetworkImage(_profile!.profileImageUrl!)
                              : null,
                          child: (_profile!.profileImageUrl == null ||
                                  _profile!.profileImageUrl!.isEmpty)
                              ? const Icon(
                                  Icons.chat_bubble,
                                  color: Color(0xFF191919),
                                  size: 18,
                                )
                              : null,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${_profile!.nickname}님',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 15,
                                ),
                              ),
                              const Text(
                                '기록 자동 저장 중',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: _tealPrimary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                        TextButton(
                          onPressed: _handleKakaoLogout,
                          child: const Text('로그아웃'),
                        ),
                      ],
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // 건강 기록 연동 섹션 (iOS: Apple 건강만, Android: 헬스 커넥트만)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        '건강 기록 연동',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF222222),
                        ),
                      ),
                      if (_isIOS || _isAndroid)
                        TextButton.icon(
                          onPressed: _isSyncing ? null : _syncHealthWorkouts,
                          icon: const Icon(Icons.sync, size: 16),
                          label:
                              Text(_isSyncing ? '불러오는 중...' : '기록 불러오기'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _isIOS
                        ? 'Apple 건강에 연동된 러닝 기록(가민·애플워치 포함)을 불러옵니다.'
                        : _isAndroid
                            ? '헬스 커넥트에 연동된 러닝 기록(가민·워치 포함)을 불러옵니다.'
                            : '모바일 기기(iOS Apple 건강 / Android 헬스 커넥트)에서 건강 기록을 불러올 수 있습니다.',
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: Color(0xFF666666),
                    ),
                  ),
                  if (_isIOS) ...[
                    const SizedBox(height: 12),
                    _SettingsProviderTile(
                      icon: Icons.favorite,
                      color: const Color(0xFFFF2D55),
                      title: 'Apple 건강',
                      subtitle: 'HealthKit 러닝 거리·시간 연동',
                      connected: _appleHealthConnected,
                      onTap: () => _toggleProvider('apple'),
                    ),
                  ],
                  if (_isAndroid) ...[
                    const SizedBox(height: 12),
                    _SettingsProviderTile(
                      icon: Icons.monitor_heart_outlined,
                      color: const Color(0xFF34A853),
                      title: '헬스 커넥트',
                      subtitle: 'Health Connect 운동 세션 연동',
                      connected: _healthConnectConnected,
                      onTap: () => _toggleProvider('android'),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),

            // 약관 및 정책 섹션
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '약관 및 정책',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF222222),
                    ),
                  ),
                  const SizedBox(height: 8),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const CircleAvatar(
                      backgroundColor: Color(0xFFF0F9FD),
                      child: Icon(
                        Icons.privacy_tip_outlined,
                        color: _tealPrimary,
                        size: 20,
                      ),
                    ),
                    title: const Text(
                      '개인정보처리방침',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14.5,
                      ),
                    ),
                    subtitle: const Text(
                      '시행일자: 2026년 12월 12일',
                      style: TextStyle(fontSize: 12, color: Color(0xFF777777)),
                    ),
                    trailing: const Icon(
                      Icons.chevron_right_rounded,
                      color: Color(0xFF8A94A0),
                    ),
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const PolicyDetailScreen(
                            title: '개인정보처리방침',
                            content: PolicyTexts.privacyPolicy,
                          ),
                        ),
                      );
                    },
                  ),
                  const Divider(height: 1, color: Color(0xFFF1F3F6)),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const CircleAvatar(
                      backgroundColor: Color(0xFFF0F9FD),
                      child: Icon(
                        Icons.location_on_outlined,
                        color: _tealPrimary,
                        size: 20,
                      ),
                    ),
                    title: const Text(
                      '위치정보 이용약관 및 수집·이용 동의',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14.5,
                      ),
                    ),
                    subtitle: const Text(
                      '시행일자: 2026년 12월 12일',
                      style: TextStyle(fontSize: 12, color: Color(0xFF777777)),
                    ),
                    trailing: const Icon(
                      Icons.chevron_right_rounded,
                      color: Color(0xFF8A94A0),
                    ),
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const PolicyDetailScreen(
                            title: '위치정보 이용약관 및 수집·이용 동의',
                            content: PolicyTexts.locationTerms,
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // 앱 정보 및 버전 섹션
            FCardBox(
              padding: const EdgeInsets.all(16),
              borderRadius: 20,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const FSectionHeader(title: '앱 정보'),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: FColors.surfaceTint,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(
                          Icons.info_outline_rounded,
                          color: FColors.primary,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '달리GO 버전',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 14.5,
                                color: FColors.textPrimary,
                              ),
                            ),
                            SizedBox(height: 2),
                            Text(
                              '현재 설치된 앱 버전 (Build ${SettingsScreen.buildNumber})',
                              style: TextStyle(
                                fontSize: 12,
                                color: FColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const FBadgePill(
                        label: 'v${SettingsScreen.appVersion}+${SettingsScreen.buildNumber}',
                        backgroundColor: FColors.surfaceTint,
                        textColor: FColors.primary,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }
}

class _SettingsProviderTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final bool connected;
  final VoidCallback onTap;

  const _SettingsProviderTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.connected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(vertical: 4),
      leading: CircleAvatar(
        backgroundColor: color.withOpacity(0.12),
        child: Icon(icon, color: color),
      ),
      title: Text(
        title,
        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
      ),
      subtitle: Text(
        subtitle,
        style: const TextStyle(fontSize: 12, color: Color(0xFF777777)),
      ),
      trailing: TextButton(
        onPressed: onTap,
        style: TextButton.styleFrom(
          foregroundColor: connected ? Colors.white : color,
          backgroundColor: connected ? color : color.withOpacity(0.12),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
        ),
        child: Text(
          connected ? '연동됨' : '연결',
          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}
