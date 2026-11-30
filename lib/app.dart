import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'features/add/add_account_sheet.dart';
import 'features/checkin/checkin_page.dart';
import 'features/dashboard/dashboard_page.dart';
import 'features/onboarding/onboarding_page.dart';
import 'features/settings/settings_page.dart';
import 'state/app_state.dart';

class AiQuotaApp extends StatelessWidget {
  const AiQuotaApp({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    const seed = Color(0xFF2F6BFF);
    return MaterialApp(
      title: '聚核',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
          colorSchemeSeed: seed, useMaterial3: true, brightness: Brightness.light),
      darkTheme: ThemeData(
          colorSchemeSeed: seed, useMaterial3: true, brightness: Brightness.dark),
      themeMode: ThemeMode.system,
      home: ListenableBuilder(
        listenable: state,
        builder: (_, __) => state.onboarded
            ? AppShell(state: state)
            : OnboardingPage(state: state),
      ),
    );
  }
}

class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.state});
  final AppState state;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _index = 0;

  @override
  void initState() {
    super.initState();
    // 「打开 App 自动刷新」：有账号且缓存为空/过期时，首帧后自己拉一次。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (widget.state.needsRefresh) widget.state.refreshAll();
      // 启动时静默查一次更新（仅正式包；测试/调试不联网）
      if (kReleaseMode) {
        Future<void>.delayed(const Duration(seconds: 4), () {
          if (mounted) checkAndPromptUpdate(context, silent: true);
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _index,
        children: [
          DashboardPage(
            state: widget.state,
            onAdd: () => showAddAccountSheet(context, widget.state),
          ),
          CheckinPage(state: widget.state),
          SettingsPage(state: widget.state),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(
              icon: Icon(Icons.dashboard_outlined),
              selectedIcon: Icon(Icons.dashboard),
              label: '总览'),
          NavigationDestination(
              icon: Icon(Icons.check_circle_outline),
              selectedIcon: Icon(Icons.check_circle),
              label: '签到'),
          NavigationDestination(
              icon: Icon(Icons.settings_outlined),
              selectedIcon: Icon(Icons.settings),
              label: '设置'),
        ],
      ),
    );
  }
}