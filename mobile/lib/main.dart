import 'package:flutter/material.dart';

import 'core.dart';
import 'globals.dart';
import 'services/tts_audio.dart';
import 'pages/chat_page.dart';
import 'pages/scenarios_page.dart';
import 'pages/settings_page.dart';
import 'pages/voice_page.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final st = AppState();
  await st.init();
  gState = st;
  // 预热朗读连接（提前握手，第一句语音更快出声）
  if (st.cfg['autoplay'] == true) {
    TtsService.warm((st.cfg['voice'] ?? '').toString());
  }
  runApp(EnSpeakApp(st: st));
}

class EnSpeakApp extends StatelessWidget {
  final AppState st;
  const EnSpeakApp({super.key, required this.st});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: st,
      builder: (context, _) {
        final dark = st.cfg['theme'] == 'dark';
        return MaterialApp(
          title: 'EN Speak',
          debugShowCheckedModeBanner: false,
          theme: _buildTheme(Brightness.light),
          darkTheme: _buildTheme(Brightness.dark),
          themeMode: dark ? ThemeMode.dark : ThemeMode.light,
          home: const HomeShell(),
        );
      },
    );
  }
}

ThemeData _buildTheme(Brightness b) {
  final scheme = ColorScheme.fromSeed(seedColor: const Color(0xFF6366F1), brightness: b);
  final bg = b == Brightness.light ? const Color(0xFFF3F4FA) : const Color(0xFF0E1017);
  final card = b == Brightness.light ? Colors.white : const Color(0xFF161923);
  final fill = b == Brightness.light ? const Color(0xFFF6F7FC) : const Color(0xFF1B1F2D);
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: bg,
    cardColor: card,
    appBarTheme: AppBarTheme(backgroundColor: bg, elevation: 0, scrolledUnderElevation: 0, centerTitle: false),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: card,
      indicatorColor: scheme.primaryContainer,
      height: 64,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
    ),
    inputDecorationTheme: InputDecorationTheme(filled: true, fillColor: fill),
  );
}

/// 底部 4 Tab：💬 对话 / 🎭 情景 / 🎧 语音 / ⚙️ 设置
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});
  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  int _tab = 0;
  String _lastNonVoice = '0';
  AppState get st => gState;

  @override
  void initState() {
    super.initState();
    if (st.scenario == 'v') {
      _tab = 2;
      _lastNonVoice = '0';
    }
  }

  Future<void> _onTab(int i) async {
    if (i == _tab) return;
    if (_tab == 2) {
      // 离开语音页：停掉朗读/录音；若当前是语音情景则切回上一个情景
      await gTts.stop();
      if (st.scenario == 'v') {
        await st.selectScenario(_lastNonVoice);
      }
    }
    if (i == 2) {
      if (st.scenario != 'v') {
        _lastNonVoice = st.scenario;
        await st.selectScenario('v');
      }
    }
    if (!mounted) return;
    setState(() => _tab = i);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _tab,
        children: [
          ChatPage(onGoScenarios: () => _onTab(1), onGoVoice: () => _onTab(2)),
          ScenariosPage(onGoTab: (i) => _onTab(i)),
          VoicePage(active: _tab == 2),
          const SettingsPage(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: _onTab,
        destinations: [
          NavigationDestination(icon: const Icon(Icons.chat_bubble_outline_rounded), selectedIcon: const Icon(Icons.chat_bubble_rounded), label: st.tr('对话', 'Chat')),
          NavigationDestination(icon: const Icon(Icons.theater_comedy_outlined), selectedIcon: const Icon(Icons.theater_comedy), label: st.tr('情景', 'Scenarios')),
          NavigationDestination(icon: const Icon(Icons.headphones_outlined), selectedIcon: const Icon(Icons.headphones_rounded), label: st.tr('语音', 'Voice')),
          NavigationDestination(icon: const Icon(Icons.settings_outlined), selectedIcon: const Icon(Icons.settings_rounded), label: st.tr('设置', 'Settings')),
        ],
      ),
    );
  }
}
