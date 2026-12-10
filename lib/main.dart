import 'dart:ui';
import 'package:flutter/material.dart';
import 'screens/calculators_screen.dart';
import 'screens/my_run_screen.dart';
import 'screens/races_screen.dart';
import 'screens/run_tracker_screen.dart';
import 'screens/settings_screen.dart';
import 'services/firebase_run_service.dart';
import 'services/kakao_auth_service.dart';
import 'theme/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  KakaoAuthService.initSdkIfConfigured();
  runApp(const RunningInfoApp());
}

class RunningInfoApp extends StatelessWidget {
  const RunningInfoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '달리고 - 페이스 계산기 & 대회정보',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      home: const MainShell(),
    );
  }
}

class _MenuItem {
  final String title;
  final String shortLabel;
  final IconData icon;
  final Color accentColor;
  final Widget Function(Key? key) builder;

  const _MenuItem({
    required this.title,
    required this.shortLabel,
    required this.icon,
    required this.accentColor,
    required this.builder,
  });
}

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  int _currentIndex = 2; // 계산기 기본 진입
  int _settingsVersion = 0;

  @override
  void initState() {
    super.initState();
    KakaoAuthService().syncSavedProfileIfLoggedIn();
  }

  late final List<_MenuItem> _menus = [
    _MenuItem(
      title: '나의 달리기',
      shortLabel: '나의 달리기',
      icon: Icons.directions_run,
      accentColor: AppColors.teal,
      builder: (key) => MyRunScreen(key: key),
    ),
    _MenuItem(
      title: '러닝',
      shortLabel: '러닝',
      icon: Icons.gps_fixed_rounded,
      accentColor: AppColors.teal,
      builder: (key) => RunTrackerScreen(
        key: key,
        onRunSaved: () {
          if (mounted) {
            setState(() {
              _settingsVersion++;
              _currentIndex = 0;
            });
          }
        },
      ),
    ),
    _MenuItem(
      title: '계산기',
      shortLabel: '계산기',
      icon: Icons.calculate_outlined,
      accentColor: AppColors.blue,
      builder: (key) => CalculatorsScreen(key: key),
    ),
    _MenuItem(
      title: '대회정보',
      shortLabel: '대회정보',
      icon: Icons.emoji_events_outlined,
      accentColor: AppColors.teal,
      builder: (key) => RacesScreen(key: key),
    ),
  ];

  Future<void> _openSettings() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const SettingsScreen(),
      ),
    );
    if (mounted) {
      setState(() => _settingsVersion++);
    }
  }

  @override
  Widget build(BuildContext context) {
    final current = _menus[_currentIndex];

    return Scaffold(
      key: _scaffoldKey,
      appBar: AppBar(
        titleSpacing: 16,
        title: Row(
          children: [
            Container(
              width: 10,
              height: 22,
              margin: const EdgeInsets.only(right: 8),
              decoration: BoxDecoration(
                gradient: AppColors.brandGradient,
                borderRadius: BorderRadius.circular(5),
              ),
            ),
            const Text(
              '달리고',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
                letterSpacing: -0.4,
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 10),
              child: Text(
                '|',
                style: TextStyle(
                  fontSize: 18,
                  color: Color(0xFFB8C6D4),
                  fontWeight: FontWeight.w400,
                ),
              ),
            ),
            Flexible(
              child: Text(
                current.title,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textSecondary,
                ),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.settings_outlined, size: 24),
            onPressed: _openSettings,
            tooltip: '설정',
          ),
          IconButton(
            icon: const Icon(Icons.menu, size: 28),
            onPressed: () => _scaffoldKey.currentState?.openEndDrawer(),
            tooltip: '메뉴 열기',
          ),
          const SizedBox(width: 4),
        ],
      ),
      endDrawer: Drawer(
        backgroundColor: AppColors.background,
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 14),
                child: Row(
                  children: [
                    Container(
                      width: 10,
                      height: 22,
                      margin: const EdgeInsets.only(right: 10),
                      decoration: BoxDecoration(
                        gradient: AppColors.brandGradient,
                        borderRadius: BorderRadius.circular(5),
                      ),
                    ),
                    const Text(
                      '달리고 메뉴',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(color: AppColors.borderLight),
              ...List.generate(_menus.length, (i) {
                final m = _menus[i];
                final selected = i == _currentIndex;
                return ListTile(
                  leading: Icon(
                    m.icon,
                    color: selected ? m.accentColor : AppColors.textSecondary,
                  ),
                  title: Text(
                    m.title,
                    style: TextStyle(
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color:
                          selected ? m.accentColor : AppColors.textPrimary,
                    ),
                  ),
                  selected: selected,
                  onTap: () {
                    setState(() => _currentIndex = i);
                    Navigator.pop(context);
                  },
                );
              }),
              const Divider(color: AppColors.borderLight),
              ListTile(
                leading: const Icon(
                  Icons.settings_outlined,
                  color: AppColors.textSecondary,
                ),
                title: const Text(
                  '설정',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
                onTap: () {
                  Navigator.pop(context);
                  _openSettings();
                },
              ),
            ],
          ),
        ),
      ),
      extendBody: true,
      body: SafeArea(
        bottom: false,
        child: current.builder(
          _currentIndex == 0 ? ValueKey('my_run_$_settingsVersion') : null,
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Transform.translate(
          offset: const Offset(0, 8),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(28),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.10),
                    blurRadius: 20,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(28),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.88),
                      borderRadius: BorderRadius.circular(28),
                      border: Border.all(
                        color: Colors.white.withOpacity(0.9),
                        width: 1.2,
                      ),
                    ),
                    child: Row(
                      children: List.generate(_menus.length, (idx) {
                        final m = _menus[idx];
                        final selected = idx == _currentIndex;
                        return Expanded(
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () {
                              setState(() => _currentIndex = idx);
                              FirebaseUserService.logAppUsage(
                                type: 'screen_view',
                                target: m.title,
                              );
                            },
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              curve: Curves.easeOutCubic,
                              padding: const EdgeInsets.symmetric(
                                vertical: 5,
                                horizontal: 4,
                              ),
                              decoration: BoxDecoration(
                                color: selected
                                    ? m.accentColor.withOpacity(0.12)
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(22),
                              ),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    m.icon,
                                    size: 19,
                                    color: selected
                                        ? m.accentColor
                                        : const Color(0xFF4B5563),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    m.shortLabel,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: selected
                                          ? FontWeight.w800
                                          : FontWeight.w600,
                                      color: selected
                                          ? m.accentColor
                                          : const Color(0xFF4B5563),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
