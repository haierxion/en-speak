# EN Speak · 手机版（Android / iOS，预览）

> 本工程同时包含 `android/` 与 `ios/` 两个平台（Flutter 一套代码）。
> iOS 版已准备好工程配置（Info.plist 权限、图标、Swift 版静音裁剪 `AppDelegate.swift`、音频会话），
> 在 Mac 上按 `文档与计划书/iOS 路线A 免费签名安装指南（Mac 照着做）.md` 操作即可免费签名装到设备，详见 `文档与计划书/` 里的苹果版（iOS）开发计划书。

和桌面版同源的口语陪练 App（Flutter）。与桌面版共用全套「内容」：10 家 AI 服务商、
5 种回答风格 + 自定义语气、CEFR 难度（A1–C2）、9 个情景 + 语音自由对话 + 自定义情景、
Fix/Note 纠错、回复翻译、对话历史、结束并评分（CEFR 报告）、中/英文界面、深浅主题。

语言：**6 种学习语言**（德语 / 法语 / 日语 / 英语 / 西班牙语 / 俄语）+ **自定义语言**；
「我的语言」「母语」「翻译」可选 中文 + 6 种 + 自定义语言。

## 本预览版已实现

- 底部 4 个 Tab：**💬 对话 / 🎭 情景 / 🎧 语音 / ⚙️ 设置**
- 对话：流式回复、绿色「更正的表达」+ 💡 母语解释、朗读/复制/翻译（底部选择器选语言）
- 输入：打字发送 + **本地 Whisper 语音识别**（sherpa-onnx，模型 tiny/base/small 在
  「设置 → 语音识别」里从 hf-mirror 直接下载到手机；识别语言跟随「我的语言」）
- 朗读：edge-tts 微软神经语音（Dart 实现，已适配 2026 版 Sec-MS-GEC v2 校验）
  - **持久 WebSocket 连接**（lib/services/edge_tts_client.dart）：握手一次多句复用（实测第 2 句合成 0.46s，对比新建连接 1.7s），App 启动/点输入框/点麦克风时提前预热重连
  - **流式逐句朗读**：老师回复还在流式输出时，出现第一句就立刻合成并播放（首句等待从「等整条回复+句首握手」降到约 2–3 秒）；后续句子并发预取
  - **首尾静音裁剪**（Android 原生 MediaCodec，`MainActivity.kt`）：edge-tts 每句自带 ~0.2s 首静音 + ~0.8s 尾静音，
    不裁的话句间停顿永远是 1 秒多、怎么调滑块都听不出变化；现在先解码裁到留 30ms 余量再播，停顿 = 设置值 + ~0.1s
  - 语速（默认 +15%）、句间停顿（默认 0.10s）在「设置 → 老师的声音」调整，实时作用于新回复
    （真机日志实测：`gap=80ms` 时每句结束到下一句开始 ≈ 80ms + 换文件 ~90ms；语速 -20%/+30% 同一句时长 4.8s / 2.98s）
- 顶部 4 个选择器 chips（我说 / AI 回答 / 风格 / 难度）→ 底部选择器
- 切换学习语言（🤖 AI 回答）：情景副标题、试试这样说开场白、识别语言、朗读音色、老师提示词全部跟随；
  我的语言选中文时保持中文（双语练习），否则自动跟切（沉浸练习）
- 自定义语言：🤖 下拉底部「➕ 自定义学习语言…」或 设置 → 自定义语言（中文名/英文名/本地名/Whisper 代码/音色），
  情景名与开场白由 AI 自动翻译并缓存
- 风格：5 种内置 + ✍️ 自定义语气（名称 + 描述）
- 难度：CEFR 自动 / A1–C2，写入系统提示词
- 情景：9 内置 + 🎧 语音自由对话 + 自定义情景（手动 / ✨ AI 生成 / 编辑 / 删除）
- 🎧 语音自由对话页：大麦克风、不显示对话文字、纠错文字显示在下方、「我说过的话」底部半屏列表
- 结束并评分：按 CEFR 给出等级、综合分、五维分（语法/词汇/流利度/自然表达/交流互动）+ 母语点评
- 设置：10 家 AI 服务商（Key/模型分开存）、母语、音色、语速（默认 +15%）、句间停顿（默认 0.10s）、
  自动朗读、语音识别模型下载、主题（浅/深）、界面语言（中文/English）
- 历史自动保存（按 我的语言>AI 语言:情景 分线程，最多 200 条/线程）

## 本预览版暂未包含（后续版本）

- 🦙 手机内置本地大模型（llama.cpp + 模型直链下载中心）——计划在下一个手机版本加入
- 录音自动断句（VAD）、对话导出、发音评测
- 桌面 ↔ 手机 配置/历史互导
- iOS 正式上架：已可用 GitHub Actions 云端构建未签名 ipa（`ios/`），装到 iPhone/iPad 需用 Sideloadly 自签（免费 Apple ID 7 天）或付费开发者账号走 TestFlight

## 开发者：如何自己构建

环境：Flutter 3.50+、JDK 17、Android SDK（platform 36+，build-tools）

```bash
cd "mobile"
flutter pub get
flutter build apk --release --target-platform android-arm64
# 产物：build/app/outputs/flutter-apk/app-release.apk
```

- 在 `android/gradle/wrapper/gradle-wrapper.properties` 里，如国内网络拉不动官方 Gradle，
  可临时把 `distributionUrl` 换成 `https\://mirrors.huaweicloud.com/gradle/gradle-9.5.0-all.zip`
- 数据常量 `assets/data/constants.json` 由桌面版 `app.py` 导出（情景 / 语言 / 风格 / 难度 / 服务商），
  改桌面版内容后重新导出即可
- `packages/edge_tts` 是 pub 上 edge_tts 0.1.5 的内置副本，已把 DRM 换成本项目移植的
  Sec-MS-GEC v2 算法（`lib/src/gec_v2.dart`，`test/drm_test.dart` 用 Python 端生成的向量校验）
