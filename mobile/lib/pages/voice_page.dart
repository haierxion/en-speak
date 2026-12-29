import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../core.dart';
import '../globals.dart';
import '../prompts.dart';
import '../services/asr.dart';
import '../services/audio_trim.dart';
import '../services/llm.dart';
import '../services/tts_audio.dart';
import '../widgets/common.dart';

/// 🎧 语音自由对话页（纯语音模式：只显示麦克风 + 纠错文字 + 「我说过的话」）
class VoicePage extends StatefulWidget {
  final bool active;
  const VoicePage({super.key, required this.active});
  @override
  State<VoicePage> createState() => _VoicePageState();
}

class _VoicePageState extends State<VoicePage> {
  bool _recording = false;
  int _recSec = 0;
  Timer? _recTimer;
  bool _transcribing = false;
  bool _thinking = false;
  bool _speaking = false;
  Timer? _speakPoll;

  AppState get st => gState;

  @override
  void initState() {
    super.initState();
    gTts.onStateChanged = () {
      if (!mounted) return;
      if (_speaking && !gTts.busy) {
        setState(() => _speaking = false);
      }
    };
  }

  @override
  void didUpdateWidget(covariant VoicePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active && !widget.active) {
      _stopAll();
    }
  }

  @override
  void dispose() {
    _recTimer?.cancel();
    _speakPoll?.cancel();
    super.dispose();
  }

  Future<void> _stopAll() async {
    _recTimer?.cancel();
    if (_recording) {
      _recording = false;
      await gRec.cancel();
    }
    await gTts.stop();
    _speaking = false;
    if (mounted) setState(() {});
  }

  Future<void> _toggleMic() async {
    if (_transcribing || _thinking) return;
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
        await _sendVoice(text.trim());
      } catch (e) {
        if (mounted) showToast(context, e.toString().replaceFirst('Exception: ', ''), error: true);
      } finally {
        if (mounted) setState(() => _transcribing = false);
      }
      return;
    }
    bool ok = false;
    try {
      ok = await gRec.hasPermission();
    } catch (_) {}
    if (!ok) {
      if (mounted) showToast(context, st.tr('需要麦克风权限：请在系统设置里允许 EN Speak 使用麦克风', 'Microphone permission is required — allow it in system settings'), error: true);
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

  Future<void> _sendVoice(String text) async {
    await st.addUserMessage(text);
    if (!mounted) return;
    setState(() => _thinking = true);
    final buf = StringBuffer();
    TtsSession? tts;
    try {
      await for (final d in LlmService.chatStream(st)) {
        buf.write(d);
        if (tts == null && st.cfg['autoplay'] == true) {
          tts = gTts.startSession(st, onFirstAudio: () {
            if (mounted) setState(() {});
          });
          if (mounted) {
            setState(() {
              _speaking = true;
              _thinking = false;
            });
          }
        }
        tts?.addText(d);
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
      setState(() => _thinking = false);
      if (tts != null) {
        tts.close();
      } else if (st.cfg['autoplay'] == true) {
        setState(() => _speaking = true);
        gTts.speak(st, full, onFirstAudio: () {
          if (mounted) setState(() {});
        }).whenComplete(() {
          if (mounted) setState(() => _speaking = false);
        });
      }
    } catch (e) {
      tts?.close();
      if (!mounted) return;
      setState(() {
        _thinking = false;
        _speaking = false;
      });
      showToast(context, e.toString(), error: true);
    }
  }

  ReplyParts? _lastCorrection() {
    final msgs = st.msgs;
    if (msgs.isEmpty) return null;
    final last = msgs.last;
    if (last['role'] != 'assistant') return null;
    final cjk = K.lang(st.aiLang)['cjk'] == true;
    final p = parseReply((last['content'] ?? '').toString(), cjkTarget: cjk);
    if (p.fix.isEmpty && p.note.isEmpty) return null;
    return p;
  }

  void _openUserLog() {
    final users = st.msgs.where((m) => m['role'] == 'user').map((m) => (m['content'] ?? '').toString()).toList();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) {
        final cs = Theme.of(c).colorScheme;
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.55,
          minChildSize: 0.3,
          maxChildSize: 0.9,
          builder: (c2, controller) {
            if (users.isEmpty) {
              return Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(st.tr('我说过的话', 'What I said'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                    const SizedBox(height: 16),
                    Text(st.tr('还没有说过话，去说第一句吧', 'Nothing yet — say your first sentence'), style: TextStyle(color: cs.onSurfaceVariant)),
                  ],
                ),
              );
            }
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(st.tr('我说过的话', 'What I said'), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                ),
                Expanded(
                  child: ListView.separated(
                    controller: controller,
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                    itemCount: users.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (_, i) {
                      final isLast = i == users.length - 1;
                      return Text(
                        users[i],
                        style: TextStyle(
                          fontSize: 13.5,
                          height: 1.55,
                          fontWeight: isLast ? FontWeight.w700 : FontWeight.w400,
                          color: isLast ? cs.onSurface : cs.onSurfaceVariant,
                        ),
                      );
                    },
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fix = _lastCorrection();
    final busy = _recording || _transcribing || _thinking || _speaking;
    String status;
    if (_recording) {
      status = st.tr('正在听… 说完点麦克风结束', 'Listening… tap the mic when done');
    } else if (_transcribing) {
      status = st.tr('正在识别…', 'Recognising…');
    } else if (_thinking) {
      status = st.tr('老师正在思考…', 'The tutor is thinking…');
    } else if (_speaking) {
      status = st.tr('正在朗读老师回复…', 'Reading the reply aloud…');
    } else {
      status = st.tr('就绪 · 点击麦克风开始说${st.langSay(st.userLang)}', 'Ready · tap the mic and speak ${st.langSay(st.userLang)}');
    }
    final sec = '${(_recSec ~/ 60).toString().padLeft(2, '0')}:${(_recSec % 60).toString().padLeft(2, '0')}';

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
              child: const Text('🎧', style: TextStyle(fontSize: 19)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(st.tr('语音自由对话', 'Voice Free Talk'), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
                  Text(st.tr('不显示对话文字 · 纠错显示在下方', 'Voice only · corrections shown below'), style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant)),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(tooltip: st.tr('我说过的话', 'What I said'), onPressed: _openUserLog, icon: const Icon(Icons.notes_rounded)),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
                child: Column(
                  children: [
                    const SizedBox(height: 18),
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      width: 112,
                      height: 112,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: cs.primaryContainer.withValues(alpha: _recording ? 0.9 : 0.5),
                        borderRadius: BorderRadius.circular(34),
                        boxShadow: [BoxShadow(color: cs.primary.withValues(alpha: _recording ? 0.35 : 0.12), blurRadius: _recording ? 30 : 16, spreadRadius: _recording ? 2 : 0)],
                      ),
                      child: const Text('🎙️', style: TextStyle(fontSize: 48)),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: List.generate(9, (i) {
                        final on = _recording;
                        return Container(
                          margin: const EdgeInsets.symmetric(horizontal: 3),
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: cs.primary.withValues(alpha: on ? (i.isEven ? 0.95 : 0.45) : 0.35),
                          ),
                        );
                      }),
                    ),
                    const SizedBox(height: 16),
                    Text(status, textAlign: TextAlign.center, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700)),
                    if (_recording)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(sec, style: TextStyle(fontSize: 13, color: cs.error, fontWeight: FontWeight.w700)),
                      ),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: 68,
                      height: 68,
                      child: FilledButton(
                        onPressed: (_transcribing || _thinking) ? null : _toggleMic,
                        style: FilledButton.styleFrom(
                          shape: const CircleBorder(),
                          padding: EdgeInsets.zero,
                          backgroundColor: _recording ? cs.error : cs.primary,
                        ),
                        child: Icon(_recording ? Icons.stop_rounded : Icons.mic_rounded, size: 32),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _recording ? st.tr('点击结束并发送', 'Tap to finish & send') : st.tr('点击麦克风说话，再点一次结束', 'Tap the mic to speak, tap again to finish'),
                      style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                    ),
                    const SizedBox(height: 18),
                    if (fix != null)
                      SizedBox(
                        width: double.infinity,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (fix.fix.isNotEmpty) ...[
                              Text(st.tr('✓ 更正的表达', '✓ Corrected'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF047857))),
                              Text(fix.fix, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600, height: 1.45)),
                            ],
                            if (fix.note.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.only(top: 5),
                                child: Text('💡 ${fix.note}', style: TextStyle(fontSize: 13, height: 1.5, color: cs.onSurfaceVariant)),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (busy == false)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: TextButton.icon(
                  onPressed: _openUserLog,
                  icon: const Icon(Icons.notes_rounded, size: 16),
                  label: Text(st.tr('我说过的话', 'What I said')),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
