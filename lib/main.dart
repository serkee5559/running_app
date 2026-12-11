import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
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
  int _currentIndex = 0; // 나의 달리기 기본 진입
  int _settingsVersion = 0;
  bool _isChromeCompact = false;

  @override
  void initState() {
    super.initState();
    KakaoAuthService().syncSavedProfileIfLoggedIn();
  }

  void _setChromeCompact(bool compact) {
    if (_isChromeCompact == compact) return;
    setState(() => _isChromeCompact = compact);
  }

  bool _handleScrollNotification(ScrollNotification notification) {
    if (notification.metrics.axis != Axis.vertical) return false;
    if (notification.metrics.maxScrollExtent <= 0) return false;

    if (notification is UserScrollNotification) {
      if (notification.direction == ScrollDirection.reverse) {
        _setChromeCompact(true);
      } else if (notification.direction == ScrollDirection.forward) {
        _setChromeCompact(false);
      }
    } else if (notification is ScrollUpdateNotification) {
      if (notification.metrics.pixels <= 8.0) {
        _setChromeCompact(false);
      } else if (notification.dragDetails != null &&
          notification.scrollDelta != null) {
        if (notification.scrollDelta! > 4.0 &&
            notification.metrics.pixels > 24.0) {
          _setChromeCompact(true);
        } else if (notification.scrollDelta! < -4.0) {
          _setChromeCompact(false);
        }
      }
    }
    return false;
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
              _isChromeCompact = false;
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

  Widget _buildHeaderBar(_MenuItem current) {
    return Padding(
      padding: const EdgeInsets.only(left: 16, right: 4),
      child: Row(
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
          const Spacer(),
          IconButton(
            icon: const Icon(Icons.settings_outlined, size: 24),
            onPressed: _openSettings,
            tooltip: '설정',
            color: AppColors.textPrimary,
          ),
          IconButton(
            icon: const Icon(Icons.menu, size: 28),
            onPressed: () => _scaffoldKey.currentState?.openEndDrawer(),
            tooltip: '메뉴 열기',
            color: AppColors.textPrimary,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final current = _menus[_currentIndex];
    final topPadding = MediaQuery.of(context).padding.top;

    return Scaffold(
      key: _scaffoldKey,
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
                    setState(() {
                      _currentIndex = i;
                      _isChromeCompact = false;
                    });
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
      body: Column(
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            height: _isChromeCompact ? topPadding : topPadding + kToolbarHeight,
            color: AppColors.background,
            child: ClipRect(
              child: OverflowBox(
                alignment: Alignment.bottomCenter,
                minHeight: topPadding + kToolbarHeight,
                maxHeight: topPadding + kToolbarHeight,
                child: AnimatedSlide(
                  duration: const Duration(milliseconds: 240),
                  curve: Curves.easeOutCubic,
                  offset: _isChromeCompact ? const Offset(0, -1) : Offset.zero,
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 180),
                    opacity: _isChromeCompact ? 0.0 : 1.0,
                    child: Padding(
                      padding: EdgeInsets.only(top: topPadding),
                      child: SizedBox(
                        height: kToolbarHeight,
                        child: _buildHeaderBar(current),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: NotificationListener<ScrollNotification>(
              onNotification: _handleScrollNotification,
              child: current.builder(
                _currentIndex == 0
                    ? ValueKey('my_run_$_settingsVersion')
                    : null,
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: AnimatedScale(
          scale: _isChromeCompact ? 0.76 : 1.0,
          alignment: Alignment.bottomCenter,
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          child: AnimatedOpacity(
            opacity: _isChromeCompact ? 0.88 : 1.0,
            duration: const Duration(milliseconds: 200),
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
                          color: Colors.white.withOpacity(0.92),
                          borderRadius: BorderRadius.circular(28),
                          border: Border.all(
                            color: AppColors.borderLight,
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
                                  setState(() {
                                    _currentIndex = idx;
                                    _isChromeCompact = false;
                                  });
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
        ),
      ),
    );
  }
}
