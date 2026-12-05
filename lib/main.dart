import 'package:flutter/material.dart';
import 'screens/pace_calculator_screen.dart';
import 'screens/races_screen.dart';
import 'screens/track_calculator_screen.dart';
import 'screens/treadmill_screen.dart';
import 'screens/vo2max_screen.dart';

void main() {
  runApp(const RunningInfoApp());
}

class RunningInfoApp extends StatelessWidget {
  const RunningInfoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: '러닝정보',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFFF6F7F9),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF427EE0),
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFFF6F7F9),
          foregroundColor: Color(0xFF111111),
          elevation: 0,
          scrolledUnderElevation: 0,
        ),
      ),
      home: const MainShell(),
    );
  }
}

class _MenuItem {
  final String title;
  final String shortLabel;
  final IconData icon;
  final Color accentColor;
  final Widget screen;

  const _MenuItem({
    required this.title,
    required this.shortLabel,
    required this.icon,
    required this.accentColor,
    required this.screen,
  });
}

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  final GlobalKey<ScaffoldState> _scaffoldKey = GlobalKey<ScaffoldState>();
  int _currentIndex = 0;

  static const List<_MenuItem> _menus = [
    _MenuItem(
      title: '페이스 계산기',
      shortLabel: '페이스',
      icon: Icons.speed,
      accentColor: Color(0xFF427EE0),
      screen: PaceCalculatorScreen(),
    ),
    _MenuItem(
      title: '트랙/인터벌',
      shortLabel: '트랙',
      icon: Icons.stadium_outlined,
      accentColor: Color(0xFFB53B24),
      screen: TrackCalculatorScreen(),
    ),
    _MenuItem(
      title: 'VO2Max',
      shortLabel: 'VO2Max',
      icon: Icons.favorite_outline,
      accentColor: Color(0xFFE3242B),
      screen: Vo2MaxScreen(),
    ),
    _MenuItem(
      title: '트레드밀&러닝머신',
      shortLabel: '트레드밀',
      icon: Icons.directions_run,
      accentColor: Color(0xFF2E3546),
      screen: TreadmillScreen(),
    ),
    _MenuItem(
      title: '대회정보',
      shortLabel: '대회정보',
      icon: Icons.emoji_events_outlined,
      accentColor: Color(0xFF7B4EC4),
      screen: RacesScreen(),
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final current = _menus[_currentIndex];

    return Scaffold(
      key: _scaffoldKey,
      appBar: AppBar(
        titleSpacing: 16,
        title: Row(
          children: [
            const Text(
              '러닝정보',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: Color(0xFF111111),
                letterSpacing: -0.4,
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 10),
              child: Text(
                '|',
                style: TextStyle(
                  fontSize: 18,
                  color: Color(0xFFBBBBBB),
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
                  color: Color(0xFF333333),
                ),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.menu, size: 28),
            onPressed: () => _scaffoldKey.currentState?.openEndDrawer(),
            tooltip: '메뉴 열기',
          ),
          const SizedBox(width: 4),
        ],
      ),
      endDrawer: Drawer(
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 20, 20, 12),
                child: Text(
                  '러닝정보 메뉴',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const Divider(),
              ...List.generate(_menus.length, (i) {
                final m = _menus[i];
                final selected = i == _currentIndex;
                return ListTile(
                  leading: Icon(
                    m.icon,
                    color: selected ? m.accentColor : const Color(0xFF666666),
                  ),
                  title: Text(
                    m.title,
                    style: TextStyle(
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: selected ? m.accentColor : const Color(0xFF222222),
                    ),
                  ),
                  selected: selected,
                  onTap: () {
                    setState(() => _currentIndex = i);
                    Navigator.pop(context);
                  },
                );
              }),
            ],
          ),
        ),
      ),
      body: SafeArea(
        child: IndexedStack(
          index: _currentIndex,
          children: _menus.map((m) => m.screen).toList(),
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        indicatorColor: current.accentColor.withOpacity(0.14),
        onDestinationSelected: (idx) {
          setState(() => _currentIndex = idx);
        },
        destinations: _menus
            .map(
              (m) => NavigationDestination(
                icon: Icon(m.icon),
                selectedIcon: Icon(m.icon, color: m.accentColor),
                label: m.shortLabel,
              ),
            )
            .toList(),
      ),
    );
  }
}
