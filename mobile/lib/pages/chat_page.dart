import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core.dart';
import '../globals.dart';
import '../prompts.dart';
import '../services/asr.dart';
import '../services/audio_trim.dart';
import '../services/llm.dart';
import '../services/tts_audio.dart';
import '../widgets/common.dart';
import 'custom_lang_page.dart';
import 'eval_page.dart';
import 'tone_page.dart';

class ChatPage extends StatefulWidget {
  final VoidCallback onGoScenarios;
  final VoidCallback onGoVoice;
  const ChatPage({super.key, required this.onGoScenarios, required this.onGoVoice});

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  final TextEditingController _input = TextEditingController();
  final FocusNode _inputFocus = FocusNode();
  final ScrollController _scroll = ScrollController();
  bool _recording = false;
  int _recSec = 0;
  Timer? _recTimer;
  bool _transcribing = false;
  bool _thinking = false;
  bool _streaming = false;
  String _streamText = '';
  bool _evaluating = false;
  final Map<int, String> _trans = {};
  final Set<int> _translating = {};

  AppState get st => gState;

  @override
  void initState() {
    super.initState();
    // 用户点输入框准备打字时，提前确保朗读连接在线
    _inputFocus.addListener(() {
      if (_inputFocus.hasFocus && gState.cfg['autoplay'] == true) {
        TtsService.ensureConnected();
      }
    });
    // 自定义语言：后台让 AI 把情景名/开场白翻译成该语言（内置 6 种语言用静态翻译，无需请求）
    if (gState.aiNeedsScenarioI18n) LlmService.ensureScenarioI18n(gState);
  }

  @override
  void dispose() {
    _recTimer?.cancel();
    _inputFocus.dispose();
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _scrollToBottom({bool force = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      final max = _scroll.position.maxScrollExtent;
      if (force || max - _scroll.position.pixels < 220) {
        _scroll.animateTo(max, duration: const Duration(milliseconds: 160), curve: Curves.easeOut);
      }
    });
  }

  // ---------- 发送 / 流式回复 ----------
  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty || _streaming || _thinking) return;
    if (_recording) return;
    _input.clear();
    await gTts.stop();
    await st.addUserMessage(text);
    if (!mounted) return;
    setState(() {
      _thinking = true;
      _streaming = false;
      _streamText = '';
    });
    _scrollToBottom(force: true);
    final buf = StringBuffer();
    // 流式朗读：老师文字还在流式输出时，出现第一句就立刻合成播放（大幅缩短首句等待）
    TtsSession? tts;
    try {
      await for (final d in LlmService.chatStream(st)) {
        buf.write(d);
        if (tts == null && st.cfg['autoplay'] == true) {
          tts = gTts.startSession(st);
        }
        tts?.addText(d);
        if (!mounted) break;
        setState(() {
          _thinking = false;
          _streaming = true;
          _streamText = buf.toString();
        });
        _scrollToBottom();
      }
      final full = buf.toString().trim();
      if (full.isEmpty) {
        tts?.close();
        throw LlmException(st.tr('AI 没有返回内容', 'The AI returned nothing'));
      }
      st.msgs.add({'role': 'assistant', 'content': full});
      await st.saveHistory();
      if (!mounted) {
        tts?.close();
        return;
      }
      setState(() {
        _thinking = false;
        _streaming = false;
        _streamText = '';
      });
      _scrollToBottom();
      if (tts != null) {
        tts.close();
      } else if (st.cfg['autoplay'] == true) {
        gTts.speak(st, full);
      }
    } catch (e) {
      tts?.close();
      if (!mounted) return;
      setState(() {
        _thinking = false;
        _streaming = false;
        _streamText = '';
      });
      showToast(context, e.toString(), error: true);
    }
  }

  // ---------- 录音 → 本地 Whisper 识别 ----------
  Future<void> _toggleMic() async {
    if (_transcribing) return;
    if (_recording) {
      _recTimer?.cancel();
      setState(() => _recording = false);
      final path = await gRec.stop();
      if (path == null) return;
      setState(() => _transcribing = true);
      try {
        final bytes = await File(path).readAsBytes();
        final samples = wavToSamples(bytes);
        try {
          File(path).deleteSync();
        } catch (_) {}
        if (samples.length < 1600) {
          if (mounted) showToast(context, st.tr('没听到声音，再试一次吧', 'No sound detected — try again'));
          return;
        }
        final text = await gWhisper.transcribe(st, samples);
        if (!mounted) return;
        if (text.trim().isEmpty) {
          showToast(context, st.tr('没听清，请再说一次', "Didn't catch that — try again"));
          return;
        }
        _input.text = text.trim();
        await _send();
      } catch (e) {
        if (mounted) showToast(context, e.toString().replaceFirst('Exception: ', ''), error: true);
      } finally {
        if (mounted) setState(() => _transcribing = false);
      }
      return;
    }
    // 开始录音
    bool ok = false;
    try {
      ok = await gRec.hasPermission();
    } catch (_) {
      ok = false;
    }
    if (!ok) {
      if (mounted) {
        showToast(context, st.tr('需要麦克风权限：请在系统设置里允许 EN Speak 使用麦克风', 'Microphone permission is required — allow it in system settings'), error: true);
      }
      return;
    }
    if (_streaming || _thinking) {
      showToast(context, st.tr('老师正在回复中，稍等一下再说话', 'The tutor is still replying — wait a moment'));
      return;
    }
    await gTts.stop();
    await AudioTrim.setMode('record'); // iOS：录音会话 + 强制外放（避免 iPhone 走听筒）
    if (st.cfg['autoplay'] == true) TtsService.ensureConnected();
    try {
      await gRec.start(st.tmpDir);
      _recSec = 0;
      _recTimer?.cancel();
      _recTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted && _recording) setState(() => _recSec++);
      });
      if (mounted) setState(() => _recording = true);
    } catch (e) {
      if (mounted) showToast(context, e.toString(), error: true);
    }
  }

  Future<void> _cancelRecording() async {
    _recTimer?.cancel();
    await gRec.cancel();
    if (mounted) setState(() => _recording = false);
  }

  // ---------- 评估 ----------
  Future<void> _evaluate() async {
    if (_evaluating) return;
    if (_recording) {
      showToast(context, st.tr('正在录音，请先结束录音', 'Stop recording first'));
      return;
    }
    if (_thinking || _streaming) {
      showToast(context, st.tr('老师正在回复中，稍等一下再评分', 'Wait until the tutor finishes replying'));
      return;
    }
    await gTts.stop();
    setState(() => _evaluating = true);
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (c) => PopScope(
        canPop: false,
        child: Center(
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(22),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5)),
                  const SizedBox(width: 14),
                  Text(st.tr('正在评估口语能力…', 'Evaluating your speaking…')),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    Map<String, dynamic>? report;
    String? err;
    try {
      report = await LlmService.evaluate(st);
    } catch (e) {
      err = e.toString();
    }
    if (!mounted) return;
    Navigator.of(context, rootNavigator: true).pop();
    setState(() => _evaluating = false);
    if (err != null) {
      showToast(context, err, error: true);
      return;
    }
    if (report != null) {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => EvalPage(report: report!)));
    }
  }

  Future<void> _clearChat() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(st.tr('清空对话', 'Clear chat')),
        content: Text(st.tr('清空当前情景的对话历史？此操作不可恢复。', 'Clear this conversation history? This cannot be undone.')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(st.tr('取消', 'Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: Text(st.tr('清空', 'Clear'))),
        ],
      ),
    );
    if (ok != true) return;
    await gTts.stop();
    await st.clearChat();
    if (mounted) setState(() { _trans.clear(); });
  }

  Future<void> _translate(int idx, String text) async {
    final lang = await showPickSheet<String>(
      context,
      title: st.tr('翻译成…', 'Translate into…'),
      options: [for (final l in K.userLangs) SheetOption(value: l['id'].toString(), title: st.langLabel(l['id'].toString()))],
    );
    if (lang == null || !mounted) return;
    setState(() => _translating.add(idx));
    try {
      final out = await LlmService.translate(st, text, lang);
      if (mounted) setState(() => _trans[idx] = '${st.langName(lang)}|$out');
    } catch (e) {
      if (mounted) showToast(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _translating.remove(idx));
    }
  }

  // ---------- 选择器 ----------
  Future<void> _pickUserLang() async {
    final cur = st.userLang;
    final v = await showPickSheet<String>(
      context,
      title: st.tr('我的语言（语音识别 / 例句 / 提示）', 'My language (speech recognition / opener / hints)'),
      current: cur,
      options: [
        for (final l in K.userLangs) SheetOption(value: l['id'].toString(), title: st.langLabel(l['id'].toString())),
        SheetOption(value: '__manage__', title: st.tr('➕ 自定义 / 管理语言…', '➕ Custom / manage languages…')),
      ],
    );
    if (v == '__manage__') { await _manageCustomLangs(); return; }
    if (v == null || v == cur) return;
    if (_recording) await _cancelRecording();
    await gTts.stop();
    await st.setLanguages(v, st.aiLang);
    if (mounted) setState(() { _trans.clear(); });
  }

  Future<void> _pickAiLang() async {
    final cur = st.aiLang;
    final v = await showPickSheet<String>(
      context,
      title: st.tr('AI 回答 / 学习语言（回复 / 朗读 / 情景名与示例）', 'AI reply / learning language'),
      current: cur,
      options: [
        for (final l in K.aiLangs) SheetOption(value: l['id'].toString(), title: st.langLabel(l['id'].toString())),
        SheetOption(
          value: '__add__',
          title: st.tr('➕ 自定义学习语言…', '➕ Custom learning language…'),
          subtitle: st.tr('添加下拉里没有的语言：韩语、葡萄牙语、意大利语…（自选音色）', 'Add a language not listed: Korean, Portuguese, Italian… (pick a voice)'),
        ),
      ],
    );
    if (v == null) return;
    if (v == '__add__') {
      final id = await Navigator.of(context).push<String>(MaterialPageRoute(builder: (_) => const CustomLangEditPage()));
      if (id == null || !mounted) return;
      if (_recording) await _cancelRecording();
      await gTts.stop();
      final newUser = st.userLang == 'zh' ? 'zh' : id;
      await st.setLanguages(newUser, id);
      if (mounted) setState(() { _trans.clear(); });
      if (mounted) showToast(context, '${st.tr('学习语言：', 'Learning language: ')}${st.langName(id)}');
      if (gState.aiNeedsScenarioI18n) LlmService.ensureScenarioI18n(gState);
      return;
    }
    if (v == cur) return;
    if (_recording) await _cancelRecording();
    await gTts.stop();
    // 学习语言切到哪，识别/默认示例也跟着切；「我的语言」选的是中文则保持中文（双语练习）
    final newUser = st.userLang == 'zh' ? 'zh' : v;
    await st.setLanguages(newUser, v);
    if (mounted) setState(() { _trans.clear(); });
    if (mounted) showToast(context, '${st.tr('学习语言：', 'Learning language: ')}${st.langName(v)}');
    if (gState.aiNeedsScenarioI18n) LlmService.ensureScenarioI18n(gState);
  }

  Future<void> _manageCustomLangs() async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CustomLangPage()));
  }

  Future<void> _pickStyle() async {
    final cur = st.cfg['style'].toString();
    final cs = Map<String, dynamic>.from(st.cfg['custom_style'] as Map? ?? {});
    final cname = (cs['name'] ?? '').toString().trim();
    final opts = <SheetOption<String>>[
      for (final s in K.styles) SheetOption(value: s['id'].toString(), title: '${s['icon'] ?? ''} ${st.styleLabel(s)}', subtitle: st.isEn ? (s['desc_en'] ?? s['desc'] ?? '').toString() : (s['desc'] ?? '').toString()),
      SheetOption(value: 'custom', title: '✍️ ${cname.isEmpty ? st.tr('自定义语气…', 'Custom tone…') : cname}', subtitle: st.tr('写你想要的语气（名称 + 描述）', 'Describe any tone you want (name + description)')),
    ];
    final v = await showPickSheet<String>(context, title: st.tr('回答风格', 'Speaking style'), current: cur, options: opts);
    if (v == null) return;
    if (v == 'custom') {
      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const TonePage()));
      return;
    }
    await st.setStyle(v);
    if (mounted) showToast(context, '${st.tr('风格：', 'Style: ')}${st.styleLabel(K.style(v))}');
  }

  Future<void> _pickLevel() async {
    final cur = st.cfg['level'].toString();
    final v = await showPickSheet<String>(
      context,
      title: st.tr('口语难度（CEFR 国际标准）', 'Speaking level (CEFR)'),
      current: cur,
      options: [
        for (final lv in K.levels)
          SheetOption(value: lv['id'].toString(), title: '${lv['icon'] ?? ''} ${st.levelLabel(lv)}', subtitle: st.isEn ? (lv['desc_en'] ?? '').toString() : (lv['desc'] ?? '').toString()),
      ],
    );
    if (v == null || v == cur) return;
    await st.setLevel(v);
    if (mounted) showToast(context, '${st.tr('难度：', 'Level: ')}${st.levelLabel(K.level(v))}');
  }

  // ---------- 构建 UI ----------
  @override
  Widget build(BuildContext context) {
    final sc = st.currentScenario;
    final cs = Theme.of(context).colorScheme;
    final isVoiceOnly = sc['voice_only'] == true;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 12,
        title: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: cs.primaryContainer.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(12)),
              child: Text(st.scIcon(sc), style: const TextStyle(fontSize: 20)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(st.scName(sc), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700), overflow: TextOverflow.ellipsis),
                  Text(
                    isVoiceOnly
                        ? st.tr('语音自由对话 · 请到「🎧 语音」页', 'Voice Free Talk · open the 🎧 tab')
                        : '${st.scSub(sc)} · ${st.tr('情景模拟', 'role-play')}',
                    style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(tooltip: st.tr('结束并评分', 'End & score'), onPressed: _evaluating ? null : _evaluate, icon: const Icon(Icons.bar_chart_rounded)),
          PopupMenuButton<String>(
            onSelected: (v) {
              if (v == 'clear') _clearChat();
              if (v == 'scenarios') widget.onGoScenarios();
            },
            itemBuilder: (_) => [
              PopupMenuItem(value: 'scenarios', child: Text(st.tr('情景列表', 'Scenarios'))),
              PopupMenuItem(value: 'clear', child: Text(st.tr('清空对话', 'Clear chat'))),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          _buildChips(),
          Expanded(
            child: isVoiceOnly
                ? _buildVoiceOnlyHint()
                : (st.msgs.isEmpty && !_streaming && !_thinking ? _buildWelcome() : _buildChatList()),
          ),
          _buildComposer(),
        ],
      ),
    );
  }

  Widget _buildChips() {
    final stl = st.cfg['style'] == 'custom'
        ? '✍️ ${((st.cfg['custom_style'] as Map)['name'] ?? '').toString().trim().isEmpty ? st.tr('自定义', 'Custom') : (st.cfg['custom_style'] as Map)['name']}'
        : '${K.style(st.cfg['style'].toString())['icon'] ?? ''} ${st.styleLabel(K.style(st.cfg['style'].toString()))}';
    final lv = K.level(st.cfg['level'].toString());
    return SizedBox(
      height: 46,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
        children: [
          _chip('👤', st.langName(st.userLang), _pickUserLang, tip: st.tr('我说', 'I speak')),
          _chip('🤖', st.langName(st.aiLang), _pickAiLang, tip: st.tr('AI 回答 / 学习语言', 'AI replies / learning language')),
          _chip('🎭', stl, _pickStyle),
          _chip('📶', '${lv['icon'] ?? ''} ${st.levelLabel(lv)}', _pickLevel),
        ],
      ),
    );
  }

  Widget _chip(String icon, String text, VoidCallback onTap, {String? tip}) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: Tooltip(
        message: tip ?? '',
        child: ActionChip(
          visualDensity: VisualDensity.compact,
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          backgroundColor: cs.surfaceContainerHighest.withValues(alpha: 0.55),
          side: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.7)),
          label: Text('$icon $text ▾', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
          onPressed: onTap,
        ),
      ),
    );
  }

  Widget _buildVoiceOnlyHint() {
    final cs = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('🎧', style: TextStyle(fontSize: 52)),
            const SizedBox(height: 12),
            Text(st.tr('当前是「语音自由对话」情景', 'Voice Free Talk is active'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Text(
              st.tr('这个情景是纯语音模式：不显示对话文字，去「🎧 语音」页对着大麦克风说话吧。\n（历史记录与这边共用，可以随时回来查看）',
                  'This scenario is voice-only: no conversation text — talk to the big mic on the 🎧 Voice tab.\n(The history is shared, you can come back here anytime.)'),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13.5, height: 1.6, color: cs.onSurfaceVariant),
            ),
            const SizedBox(height: 18),
            FilledButton.icon(onPressed: widget.onGoVoice, icon: const Icon(Icons.headphones_rounded), label: Text(st.tr('去语音页', 'Open Voice tab'))),
            const SizedBox(height: 8),
            TextButton(onPressed: () => st.selectScenario('0'), child: Text(st.tr('切回自由对话', 'Back to Free Talk'))),
          ],
        ),
      ),
    );
  }

  // ---------- 欢迎页 ----------
  Widget _buildWelcome() {
    final cs = Theme.of(context).colorScheme;
    final sc = st.currentScenario;
    final isFree = sc['id'] == '0';
    final say = st.langSay(st.userLang);
    final sayAi = st.langSay(st.aiLang);
    final opener = st.scOpener(sc);
    final quick = K.scenarios.where((s) => s['id'] != '0' && s['voice_only'] != true).take(4).toList();
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
      children: [
        Center(
          child: Container(
            width: 72,
            height: 72,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: cs.primaryContainer.withValues(alpha: 0.55), borderRadius: BorderRadius.circular(22)),
            child: Text(isFree ? '💬' : st.scIcon(sc), style: const TextStyle(fontSize: 34)),
          ),
        ),
        const SizedBox(height: 14),
        Text(
          isFree ? st.tr('Hi，准备好开口说$say了吗？', 'Hi! Ready to practise speaking ${st.langSay(st.userLang)}?') : st.scName(sc),
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        Text(
          isFree
              ? st.tr('选一个情景，或者直接自由对话。点击下方麦克风说$say，老师会用$sayAi自然回应你、纠正你的表达，并用地道发音朗读。',
                  'Pick a scenario or just chat freely. Tap the mic and speak — the tutor replies in $sayAi naturally, corrects your mistakes and reads the reply aloud.')
              : (st.scDesc(sc).isNotEmpty ? st.scDesc(sc) : st.tr('点击下方麦克风开始对话', 'Tap the mic below to start')),
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 13.5, height: 1.6, color: cs.onSurfaceVariant),
        ),
        const SizedBox(height: 12),
        if (isFree)
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 6,
            runSpacing: 6,
            children: [
              _pill(st.tr('🗣 本地语音识别', '🗣 Local speech recognition')),
              _pill(st.tr('✍️ 智能语法纠错', '✍️ Smart grammar correction')),
              _pill(st.tr('🔊 微软神经语音', '🔊 Microsoft neural voice')),
            ],
          ),
        if (opener.isNotEmpty) ...[
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(st.tr('试试这样说', 'Try saying'), style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
              const SizedBox(width: 8),
              Flexible(
                child: ActionChip(
                  label: Text(opener, overflow: TextOverflow.ellipsis),
                  onPressed: () {
                    _input.text = opener;
                    _input.selection = TextSelection.collapsed(offset: opener.length);
                  },
                ),
              ),
            ],
          ),
        ],
        if (isFree) ...[
          const SizedBox(height: 20),
          Center(child: Text(st.tr('选一个情景开始', 'Pick a scenario to start'), style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant))),
          const SizedBox(height: 8),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.75,
            children: quick.map((s) {
              return InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () async {
                  await gTts.stop();
                  await st.selectScenario(s['id'].toString());
                },
                child: AppCard(
                  padding: const EdgeInsets.all(10),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: cs.primaryContainer.withValues(alpha: 0.5), borderRadius: BorderRadius.circular(12)),
                        child: Text(st.scIcon(s), style: const TextStyle(fontSize: 20)),
                      ),
                      const SizedBox(height: 6),
                      Text(st.scName(s), style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700), overflow: TextOverflow.ellipsis),
                      Text(st.scSub(s), style: TextStyle(fontSize: 10.5, color: cs.onSurfaceVariant), overflow: TextOverflow.ellipsis),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 6),
          Center(child: TextButton(onPressed: widget.onGoScenarios, child: Text(st.tr('更多情景在「🎭 情景」页 →', 'More scenarios in the 🎭 tab →')))),
        ] else ...[
          const SizedBox(height: 18),
          Center(
            child: OutlinedButton.icon(onPressed: widget.onGoScenarios, icon: const Icon(Icons.theater_comedy_outlined, size: 18), label: Text(st.tr('切换其他情景', 'Choose another scenario'))),
          ),
        ],
      ],
    );
  }

  Widget _pill(String text) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: cs.surfaceContainerHighest.withValues(alpha: 0.5), borderRadius: BorderRadius.circular(20)),
      child: Text(text, style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant)),
    );
  }

  // ---------- 消息列表 ----------
  Widget _buildChatList() {
    final msgs = st.msgs;
    final showPending = _thinking || _streaming;
    return ListView.builder(
      controller: _scroll,
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
      itemCount: msgs.length + (showPending ? 1 : 0),
      itemBuilder: (_, i) {
        if (i >= msgs.length) return _buildStreamBubble();
        return _buildMessage(i);
      },
    );
  }

  Widget _buildMessage(int index) {
    final st = gState;
    final m = st.msgs[index];
    final cs = Theme.of(context).colorScheme;
    final content = (m['content'] ?? '').toString();
    if (m['role'] == 'user') {
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          margin: const EdgeInsets.only(top: 8, left: 46),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: const BoxDecoration(
            gradient: LinearGradient(colors: [Color(0xFF6366F1), Color(0xFF8B5CF6)]),
            borderRadius: BorderRadius.only(topLeft: Radius.circular(18), topRight: Radius.circular(18), bottomLeft: Radius.circular(18), bottomRight: Radius.circular(5)),
          ),
          child: Text(content, style: const TextStyle(color: Colors.white, fontSize: 15, height: 1.45)),
        ),
      );
    }
    final cjk = K.lang(st.aiLang)['cjk'] == true;
    final parts = parseReply(content, cjkTarget: cjk);
    final tr = _trans[index];
    String trLang = '';
    String trText = '';
    if (tr != null && tr.contains('|')) {
      trLang = tr.substring(0, tr.indexOf('|'));
      trText = tr.substring(tr.indexOf('|') + 1);
    }
    return Padding(
      padding: const EdgeInsets.only(top: 10, right: 26),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppCard(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
            child: _replyBody(parts, streaming: false),
          ),
          Padding(
            padding: const EdgeInsets.only(top: 2, left: 2),
            child: Row(
              children: [
                _actBtn(Icons.volume_up_outlined, st.tr('朗读', 'Read'), onTap: () async {
                  await gTts.stop();
                  gTts.speak(st, content);
                }),
                _actBtn(Icons.copy_rounded, st.tr('复制', 'Copy'), onTap: () async {
                  await Clipboard.setData(ClipboardData(text: content));
                  if (mounted) showToast(context, st.tr('已复制', 'Copied'));
                }),
                if (_translating.contains(index))
                  const Padding(padding: EdgeInsets.symmetric(horizontal: 10), child: SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)))
                else
                  _actBtn(Icons.translate_rounded, st.tr('翻译', 'Translate'), onTap: () => _translate(index, content)),
              ],
            ),
          ),
          if (tr != null && trText.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: cs.surfaceContainerHighest.withValues(alpha: 0.55), borderRadius: BorderRadius.circular(12)),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('🌐 $trLang', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: cs.primary)),
                    const SizedBox(height: 3),
                    Text(trText, style: TextStyle(fontSize: 13.5, height: 1.55, color: cs.onSurfaceVariant)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _actBtn(IconData icon, String label, {required VoidCallback onTap}) {
    final cs = Theme.of(context).colorScheme;
    return TextButton.icon(
      onPressed: onTap,
      style: TextButton.styleFrom(
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        minimumSize: const Size(0, 34),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        foregroundColor: cs.onSurfaceVariant,
      ),
      icon: Icon(icon, size: 15),
      label: Text(label, style: const TextStyle(fontSize: 12)),
    );
  }

  Widget _replyBody(ReplyParts parts, {required bool streaming}) {
    final cs = Theme.of(context).colorScheme;
    if (parts.isEmpty) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
          const SizedBox(width: 8),
          Text(st.tr('老师正在思考…', 'The tutor is thinking…'), style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant)),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (parts.fix.isNotEmpty)
          Container(
            width: double.infinity,
            margin: EdgeInsets.only(bottom: parts.body.isNotEmpty ? 10 : 0),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: const Color(0x1A10B981), borderRadius: BorderRadius.circular(10)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.check_circle, size: 14, color: Color(0xFF059669)),
                    const SizedBox(width: 5),
                    Text(st.tr('更正的表达', 'Corrected'), style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFF047857))),
                  ],
                ),
                const SizedBox(height: 4),
                Text(parts.fix, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, height: 1.45)),
              ],
            ),
          ),
        if (parts.body.isNotEmpty)
          Text('${parts.body}${streaming ? ' ▍' : ''}', style: const TextStyle(fontSize: 15, height: 1.55)),
        if (parts.note.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('💡 ${parts.note}', style: TextStyle(fontSize: 13, height: 1.5, color: cs.onSurfaceVariant)),
          ),
      ],
    );
  }

  Widget _buildStreamBubble() {
    final cjk = K.lang(st.aiLang)['cjk'] == true;
    final parts = _thinking ? const ReplyParts('', '', '') : parseReply(_streamText, cjkTarget: cjk);
    return Padding(
      padding: const EdgeInsets.only(top: 10, right: 26),
      child: AppCard(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
        child: _replyBody(parts, streaming: true),
      ),
    );
  }

  // ---------- 输入区 ----------
  String _fmtSec(int s) => '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';

  Widget _buildComposer() {
    final cs = Theme.of(context).colorScheme;
    Widget child;
    if (_recording) {
      child = Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(color: cs.errorContainer.withValues(alpha: 0.55), borderRadius: BorderRadius.circular(16)),
        child: Row(
          children: [
            const Icon(Icons.fiber_manual_record, color: Colors.red, size: 16),
            const SizedBox(width: 8),
            Expanded(child: Text('${st.tr('录音中', 'Recording')} ${_fmtSec(_recSec)} · ${st.tr('说完点停止', 'tap stop when done')}', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5))),
            TextButton(onPressed: _cancelRecording, child: Text(st.tr('取消', 'Cancel'))),
            FilledButton.icon(onPressed: _toggleMic, icon: const Icon(Icons.stop_rounded, size: 18), label: Text(st.tr('停止', 'Stop'))),
          ],
        ),
      );
    } else if (_transcribing) {
      child = Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(color: cs.surfaceContainerHighest.withValues(alpha: 0.55), borderRadius: BorderRadius.circular(16)),
        child: Row(
          children: [
            const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.2)),
            const SizedBox(width: 12),
            Text(st.tr('正在识别语音…', 'Recognising speech…'), style: const TextStyle(fontWeight: FontWeight.w600)),
          ],
        ),
      );
    } else {
      child = Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: TextField(
              controller: _input,
              focusNode: _inputFocus,
              minLines: 1,
              maxLines: 4,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => _send(),
              decoration: InputDecoration(
                hintText: st.tr('输入${st.langSay(st.userLang)}句子，或点右侧麦克风说话…', 'Type in ${st.langSay(st.userLang)} or tap the mic…'),
                filled: true,
                fillColor: cs.surfaceContainerHighest.withValues(alpha: 0.5),
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.6))),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.6))),
              ),
            ),
          ),
          const SizedBox(width: 4),
          IconButton.filledTonal(
            onPressed: _toggleMic,
            tooltip: st.tr('语音输入', 'Voice input'),
            icon: const Icon(Icons.mic_rounded),
            style: IconButton.styleFrom(minimumSize: const Size(46, 46)),
          ),
          const SizedBox(width: 2),
          IconButton.filled(
            onPressed: _streaming || _thinking ? null : _send,
            tooltip: st.tr('发送', 'Send'),
            icon: const Icon(Icons.arrow_upward_rounded),
            style: IconButton.styleFrom(minimumSize: const Size(46, 46)),
          ),
        ],
      );
    }
    return SafeArea(
      top: false,
      child: Padding(padding: const EdgeInsets.fromLTRB(10, 4, 10, 8), child: child),
    );
  }
}
