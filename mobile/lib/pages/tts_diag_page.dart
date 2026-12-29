import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core.dart';
import '../globals.dart';
import '../services/tts_diag.dart';
import '../widgets/common.dart';

/// 语音诊断页：显示 TTS 每一步（音频会话 / 合成 / 静音裁剪 / 播放）的日志，可测试朗读、复制日志
class TtsDiagPage extends StatefulWidget {
  const TtsDiagPage({super.key});
  @override
  State<TtsDiagPage> createState() => _TtsDiagPageState();
}

class _TtsDiagPageState extends State<TtsDiagPage> {
  Timer? _timer;
  bool _testing = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 500), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _test() async {
    if (_testing) return;
    setState(() => _testing = true);
    TtsDiag.add('--- 测试朗读 ---');
    try {
      await gTts.stop();
      await gTts.speak(gState, 'Hello, this is a voice test.', onFirstAudio: () {
        TtsDiag.add('onFirstAudio fired');
      });
    } catch (e) {
      TtsDiag.add('test error: $e');
    }
    await Future<void>.delayed(const Duration(milliseconds: 800));
    if (mounted) setState(() => _testing = false);
  }

  @override
  Widget build(BuildContext context) {
    final st = gState;
    final cs = Theme.of(context).colorScheme;
    final logs = TtsDiag.logs.reversed.toList();
    return Scaffold(
      appBar: AppBar(title: Text(st.tr('语音诊断', 'Voice diagnostics'))),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
            child: AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${Platform.operatingSystem} · ${Platform.operatingSystemVersion}',
                      style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant), maxLines: 1, overflow: TextOverflow.ellipsis),
                  const SizedBox(height: 4),
                  Text(
                    '${st.tr('音色', 'Voice')}: ${st.cfg['voice']} · ${st.tr('语速', 'Rate')}: ${st.cfg['rate']}% · ${st.tr('自动朗读', 'Autoplay')}: ${st.cfg['autoplay']} · ${st.tr('语言', 'Lang')}: ${st.aiLang}',
                    style: const TextStyle(fontSize: 12),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      FilledButton.icon(
                        onPressed: _testing ? null : _test,
                        icon: _testing
                            ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(Icons.volume_up, size: 16),
                        label: Text(st.tr('测试朗读', 'Test voice')),
                      ),
                      OutlinedButton.icon(
                        onPressed: () async {
                          await Clipboard.setData(ClipboardData(text: TtsDiag.dump()));
                          if (context.mounted) showToast(context, st.tr('日志已复制', 'Log copied'));
                        },
                        icon: const Icon(Icons.copy, size: 15),
                        label: Text(st.tr('复制日志', 'Copy log')),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => setState(() => TtsDiag.clear()),
                        icon: const Icon(Icons.clear_all, size: 15),
                        label: Text(st.tr('清空', 'Clear')),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: logs.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        st.tr('还没有日志。点「测试朗读」，或回对话发一条消息后再来看。',
                            'No log yet. Tap "Test voice", or send a message first and come back.'),
                        textAlign: TextAlign.center,
                        style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13),
                      ),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                    itemCount: logs.length,
                    itemBuilder: (_, i) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: SelectableText(logs[i], style: const TextStyle(fontSize: 12, fontFamily: 'monospace', height: 1.4)),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
