import 'package:flutter/material.dart';

import '../core.dart';
import '../globals.dart';
import '../widgets/common.dart';

/// 自定义语气编辑页（对应桌面「自定义语气」弹窗）
class TonePage extends StatefulWidget {
  const TonePage({super.key});
  @override
  State<TonePage> createState() => _TonePageState();
}

class _TonePageState extends State<TonePage> {
  late final TextEditingController _name;
  late final TextEditingController _prompt;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final cs = Map<String, dynamic>.from(gState.cfg['custom_style'] as Map? ?? {});
    _name = TextEditingController(text: (cs['name'] ?? '').toString());
    _prompt = TextEditingController(text: (cs['prompt'] ?? '').toString());
  }

  @override
  void dispose() {
    _name.dispose();
    _prompt.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final st = gState;
    final prompt = _prompt.text.trim();
    if (prompt.isEmpty) {
      showToast(context, st.tr('请先写一下语气描述', 'Please describe the tone first'));
      return;
    }
    setState(() => _saving = true);
    await st.setCustomStyle(_name.text.trim(), prompt);
    if (!mounted) return;
    final nm = (st.cfg['custom_style']['name'] ?? '').toString().trim();
    showToast(context, '${st.tr('风格：', 'Style: ')}✍️ ${nm.isEmpty ? st.tr('自定义语气', 'Custom tone') : nm}');
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final st = gState;
    return Scaffold(
      appBar: AppBar(title: Text(st.tr('自定义语气', 'Custom tone'))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          AppCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(st.tr('语气名称', 'Tone name'), style: const TextStyle(fontWeight: FontWeight.w600)),
                Text(st.tr('显示在风格列表里，如：热情大哥', 'Shown in the style list, e.g. Enthusiastic Buddy'), style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                const SizedBox(height: 6),
                TextField(
                  controller: _name,
                  maxLength: 20,
                  decoration: InputDecoration(hintText: st.tr('热情大哥', 'Enthusiastic Buddy'), border: const OutlineInputBorder(), counterText: ''),
                ),
                const SizedBox(height: 16),
                Text(st.tr('语气描述', 'Tone description'), style: const TextStyle(fontWeight: FontWeight.w600)),
                Text(st.tr('告诉老师该怎么说话（怎么称呼、口头禅、语气、要不要开玩笑、怎么纠错…）', 'Tell the tutor how to talk: tone, catchphrases, jokes, how to correct you…'), style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                const SizedBox(height: 6),
                TextField(
                  controller: _prompt,
                  maxLines: 6,
                  maxLength: 600,
                  decoration: InputDecoration(
                    hintText: st.tr(
                        '像一个热情豪爽的东北大哥：说话直接、爱用俏皮话和口头禅，会开点无伤大雅的玩笑，同时认真帮我纠正错误、多鼓励我。',
                        'Like a warm, outgoing big brother: direct, playful slang and catchphrases, light-hearted jokes — while still correcting my mistakes carefully and encouraging me.'),
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  st.tr('保存后立即生效；音色不会自动切换，可在「设置 → 老师的声音」里挑一个配这个语气的音色。',
                      'Takes effect immediately. The voice is not changed automatically — pick a matching voice in Settings → Tutor voice.'),
                  style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _saving ? null : _save,
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            child: Text(st.tr('保存并使用', 'Save & use')),
          ),
        ],
      ),
    );
  }
}
