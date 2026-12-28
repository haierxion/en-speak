# EN Speak 苹果版（iOS）开发计划书

> 目标：在 **iPhone / iPad** 上做出与 Android 版、桌面版功能对齐的 EN Speak（不阉割）。
> 前提：Android 版（`D:\EN Speak\手机版（Android + iOS）`，Flutter）已跑通并有真机验证；iOS 版**直接复用同一份 Flutter 工程**，新增 `ios/` 平台与少量苹果专属实现。
>
> 编写日期：2026-12-28　｜　基准：桌面版 v1.1.0 · Android 预览版 v0.1.0（commit `8955959`）

---

## 一、结论先行

| 问题 | 结论 |
|---|---|
| 可行性？ | **能**。UI、业务逻辑、提示词、10 家服务商、14 语言、情景、纠错、评分、edge-tts 朗读、本地 Whisper 识别等 **95% 代码与 Android 版完全共用**（同一 Flutter 工程 `flutter create --platforms ios .` 加一个 `ios/` 目录即可）。 |
| 真正要新写的部分？ | 只有 **3 小块平台专属代码**：① 用 AVFoundation 实现「裁剪 TTS 首尾静音」（对应 Android 的 MediaCodec 版）② `Info.plist` 权限/ATS/本地网络声明 ③ `AVAudioSession` 音频会话（录音外放、打断电话）。其余为构建、签名、测试、上架流程工作。 |
| 最大门槛（不是技术）？ | **必须有 Mac + Xcode**；**Apple Developer Program $99/年（约 ¥688）**；上架要过 App Store 审核（生成式 AI 内容、年龄分级、**审核员无法用你的 API Key 体验核心功能**的"演示可用性"问题）；**中国大陆区上架需要 App 备案**（工信部）。 |
| 工期（一个人 + AI 辅助） | 有 Mac/账号的前提下：**现有工程跑通 iOS 2–3 天 → 平台适配 3–5 天 → 真机测试修 bug 约 1 周 → TestFlight 外测 1–2 周 → 上架审核 1–3 周（不可控）**。合计约 **3–5 周出 TestFlight 可测版**，上架再顺延。 |
| 最省钱的路线 | 先不买 Mac：用 **云 Mac**（Codemagic / GitHub Actions macOS runner，免费额度或按分钟）完成「能编译出 ipa」；**真机调试与长期打包建议买一台 Mac**（Mac mini M4 约 ¥4,499，或二手 M1 Mac mini 约 ¥2,000）。 |
| 必须上架吗？ | **不必**。私人自用可以不上架、不审核、不备案：0 费用路线 = 免费 Apple ID + Xcode 直接装（**7 天到期需重签**）；稳定自用推荐 = $99/年账号 + **TestFlight 装给自己**（无审核、90 天续传一次）。见 §4.5 |
| 先发哪里？ | 1️⃣ 自用真机（免费 Apple ID 7 天签名，或付费账号；**开发期可先用 iPad 当测试机，见 §5.1**）→ 2️⃣ **TestFlight 内测**（免费、最多 100 内部测试员）→ 3️⃣ 非中国大陆区 App Store（无需备案，最快）→ 4️⃣ 补齐备案后上架中国大陆区。 |

---

## 二、现有资产盘点（iOS 直接复用）

| 资产 | 位置 | iOS 是否复用 |
|---|---|---|
| Flutter 工程与全部页面（对话/情景/语音/设置/评估/自定义语气/自定义情景） | `手机版（Android + iOS）/lib/` | ✅ 100% 复用 |
| 常量（14 语言、10 服务商、5 风格、CEFR 难度、情景、提示词、纠错规则） | `手机版（Android + iOS）/assets/data/constants.json` | ✅ 原样复用 |
| LLM 客户端（OpenAI 兼容 / Anthropic / Ollama，流式 SSE、非流式） | `lib/services/llm.dart` | ✅ 纯 Dart HTTP，复用 |
| edge-tts 持久连接客户端（含 Sec-MS-GEC v2 算法） | `lib/services/edge_tts_client.dart` + `lib/edge_tts_drm_v2.dart` | ✅ dart:io WebSocket，iOS 可用 |
| 流式逐句朗读会话（TtsSession） | `lib/services/tts_audio.dart` | ✅ 复用；只改「静音裁剪」的调用实现 |
| 本地 Whisper 识别（sherpa-onnx，tiny/base/small 直链下载） | `lib/services/asr.dart` | ✅ 复用（sherpa_onnx 包自带 iOS 平台库 `sherpa_onnx_ios`） |
| 录音（record 插件）/ 播放（just_audio 插件） | `asr.dart` / `tts_audio.dart` | ✅ 插件均支持 iOS，需配置权限文案与音频会话 |
| 配置与历史存储（JSON，app 文档目录） | `lib/core.dart` | ✅ 复用（iOS 沙盒路径由 path_provider 自动适配） |
| APK 的外壳工程（android/） | `手机版（Android + iOS）/android/` | ❌ iOS 不用，但可参照其 Manifest 权限/配置 |
| MediaCodec 静音裁剪（Kotlin） | `android/.../MainActivity.kt` | ❌ 需 iOS 版（Swift，见 §4.3） |

---

## 三、Android → iOS 差异对照

| 能力 | Android 现状 | iOS 对应方案 | 难度 |
|---|---|---|---|
| 工程与构建 | Flutter + Gradle | 同一工程加 `ios/`，Xcode 构建；CocoaPods 管理插件 | 🟢 |
| 语音识别 Whisper | sherpa-onnx（onnxruntime） | sherpa-onnx 官方支持 iOS（`sherpa_onnx_ios`，CPU；可选 CoreML/Metal 提速后续再说） | 🟢 |
| 模型下载 | hf-mirror → huggingface 回退 | 同一套 Dart 下载代码，iOS 可用 | 🟢 |
| 朗读 edge-tts | Dart 持久 WebSocket（v2 校验） | 同代码；iOS 网络栈走 dart:io WebSocket，无额外配置 | 🟢 |
| 逐句播放 | just_audio（ExoPlayer） | just_audio iOS（AVPlayer） | 🟢 |
| 首尾静音裁剪 | MediaCodec 解码 → 阈值裁剪 → WAV（Kotlin） | **AVFoundation（AVAssetReader + AVAssetWriter）解码 MP3 → PCM → 同样阈值(260)/留 30ms → WAV**（Swift，MethodChannel 同名 `enspeak/audio`） | 🟡 |
| 录音 | record 插件（AudioRecord） | record 插件 iOS（AVAudioRecorder） | 🟢 |
| 麦克风权限 | Android 运行时弹窗 | `Info.plist` 加 `NSMicrophoneUsageDescription` + 首次自动弹窗；被拒后引导去「设置」 | 🟢 |
| 音频会话（外放/耳机/来电） | AudioManager（默认即可） | **`AVAudioSession`**：录音时 `.playAndRecord` + `.defaultToSpeaker`/`overrideOutputAudioPort(.speaker)`；播放 `.playback`；`AVAudioSession.interruptionNotification` 处理来电/闹钟中断后恢复空闲；拔插耳机 `routeChangeNotification` | 🟡 |
| 明文 http（Ollama 局域网/自定义接口） | `usesCleartextTraffic=true` | `Info.plist` ATS：`NSAllowsArbitraryLoads=true` 或 `NSAllowsLocalNetworking=true`；iOS 14+ 首次连局域网还会弹「本地网络」权限 → 写 `NSLocalNetworkUsageDescription` | 🟡 |
| 屏幕适配 | 挖孔/手势条 SafeArea | 刘海/Dynamic Island、底部 Home 指示条（现有 SafeArea 代码已覆盖）、小组件尺寸、iPad 分屏 | 🟢 |
| 返回导航 | 系统返回键/手势 | AppBar 自带返回按钮（评估/自定义语气/自定义情景页已有）；加 iOS 侧滑返回手势（Flutter 默认支持） | 🟢 |
| 键盘 | `input text` 等 | 键盘「发送/完成」回车触发 onSubmitted（已有）；`resizeToAvoidBottomInset` 已处理 | 🟢 |
| 图标/启动页 | mipmap 图标 | `Assets.xcassets`：AppIcon 1024（一套自适应尺寸）、LaunchScreen | 🟢 |
| 本地模型（llama.cpp） | 计划中（未来版本） | 同样放后续版本（iOS 可用 llama.cpp Metal / MLX 方案） | 🟡 后续 |
| 分发 | GitHub Releases APK | TestFlight → App Store；真机自用需签名证书/描述文件 | 🔴 流程 |

---

## 四、iOS 专属工作清单

### 4.1 环境准备（一次性）
- [ ] **Mac**：macOS（较新版本）+ **Xcode 最新版**（2026 年 App Store 提交要求新 SDK；在 App Store 免费下载，约 10–15GB）
- [ ] CocoaPods（`sudo gem install cocoapods` 或 brew）
- [x] ~~在工程执行 `flutter create --platforms ios .`~~ **已在 Windows 上生成 `ios/`**（不改任何现有代码）
- [ ] （在 Mac 上首次 `pod install` 时）确认 `ios/Podfile` 的 `platform :ios, '15.0'`（工程模板默认的最低版本是 15.0，与计划一致）
- [ ] 首次 `flutter build ios --no-codesign` 验证无签名能编译通过（可先用云 Mac 跑）
- [x] 文件夹已统一命名为「手机版（Android + iOS）」（同时包含 android/ 与 ios/）

### 4.2 账号、签名与分发
- [ ] 注册 **Apple Developer Program**（个人，$99/年；需 Apple ID、双重认证、身份证信息用于个人开发者身份校验）
- [ ] App Store Connect 新建 App：Bundle ID `com.enspeak.enspeak`（建议），名称 `EN Speak`，主语言中文（简体）
- [ ] Xcode 登录开发者账号，自动签名（个人开发者，有效期 1 年；描述文件到期需重签）
- [ ] 免费 Apple ID 只能装自己设备、**7 天过期**，仅适合最早 1 周内验证；正式开发用付费账号

### 4.3 代码改动（预估 2–4 个文件）
1. ✅ **`ios/Runner/AppDelegate.swift`（已写好，待 Mac 上编译验证）**：注册 MethodChannel `enspeak/audio`，实现 `trimMp3`（对应 Android 的 `MainActivity.kt`）与 `audioMode`：
   - 用 AVFoundation 解码 MP3 → 16bit PCM；
   - 与 Android 完全一致的裁剪逻辑：阈值 260、有声音首尾各留 30ms、写 WAV（PCM16，采样率/声道沿用原音频）；
   - 返回 WAV 路径给 Dart；失败返回 null（Dart 端已有回退：直接播原 MP3）。
2. ✅ **`ios/Runner/Info.plist`（已配置好）**：
   - `NSMicrophoneUsageDescription`：「EN Speak 需要使用麦克风，把你说的外语转成文字来进行口语练习。」
   - `NSLocalNetworkUsageDescription`：「用于连接你电脑上的 Ollama 本地模型（可选）。」
   - ATS：`NSAllowsLocalNetworking = true`（连局域网 Ollama/http 自定义接口需要）
   - `CFBundleDisplayName = EN Speak`，仅竖屏（或允许竖屏+横屏，与 Android 一致）
3. ✅ **音频会话（已接入）**：Android 端 Dart 在「开始录音 / 开始朗读」时调用 `AudioTrim.setMode('record' / 'playback')`（iOS 走 `AppDelegate` 的 `audioMode`：录音 = `.playAndRecord + .defaultToSpeaker` 强制外放；朗读 = `.playback`，不受静音拨片影响）。⚠️ 来电/闹钟中断恢复：首版未专门处理，需在真机验收时观察（见 §4.6）。
4. ✅ **`.dart` 侧（已完成，Windows 上 `flutter analyze` 无 error）**：`lib/services/audio_trim.dart` 增加 `AudioTrim.setMode()`（仅 iOS 生效，Android 忽略），在 TtsSpeaker 播放前与对话/语音页点麦克风时调用。
5. ✅ **Bundle ID / 图标 / 显示名（已配置）**：`com.enspeak.enspeak`（RunnerTests 同名后缀）、`CFBundleDisplayName = EN Speak`、AppIcon 全部尺寸由桌面版图标生成（无透明通道、1024 满铺）。

### 4.4 上架审核专属准备（提前做，避免被打回）
- [ ] **审核员演示可用性（最关键）**：Apple 审核员拿到的是干净安装，没有你的 DeepSeek Key → 体验不到核心对话。两种方案二选一：
  - **A（推荐）**：在 App 内置「试用」——在 App Store Connect 的 App Review Information 里附一个**专门给审核用的 DeepSeek 测试 Key（限额/用完即废）**，并写清"设置 → 对话引擎 → 粘贴此 Key 即可体验"；同时可以放一个「一键填入试用 Key（仅审核）」不行——会被普通用户看到，所以只写在审核备注里；
  - **B**：自己搭一个极小转发（或让审核员跳过 AI 只测界面）——不推荐，审核员必须能体验核心功能，否则易以 2.1/4.2 打回。
- [ ] **隐私政策页面**（GitHub Pages / 仓库 docs 免费托管，App Store 必须填 URL）：如实写——不注册账号、不收集个人数据、API Key 仅存本机、语音识别在本地、无统计/广告 SDK；用户填的 Key 仅直连用户选择的服务商；使用微软 Edge 朗读服务。
- [ ] **App 隐私标签**：选「不收集数据」（与事实一致；不要加统计 SDK）。
- [ ] **年龄分级**：生成式 AI 对话 → 建议 **12+ 或 17+**（按问卷如实填写，含"不受限网页/用户生成内容/AI"选项）。
- [ ] **AI 内容合规**：在「关于」页加两行免责声明：「AI 生成内容可能有误，仅供语言学习参考」+ 一个「内容反馈」入口（邮件/Issue）；
- [ ] **审核备注 App Review Information**：写清核心功能、试用 Key 位置、无需登录、模型下载流程（审核员网络可访问 hf-mirror/huggingface 与微软朗读）等；
- [ ] **中国大陆区上架 = 需要 ICP 备案（工信部 App 备案）**：个人可备案，需 App 名称/包名/功能说明/签名/服务器说明（无服务器要写明"无服务器、用户自备第三方 AI 服务"）；通过阿里云/腾讯云备案系统免费办理，约 1–20 个工作日。**不备案就只能先上其他地区**。
- [ ] 截图：App Store 要求 iPhone 6.9"（或 6.7"）与 6.5" 等尺寸截图 3–10 张（可用模拟器截图：主界面/情景/语音/评估/设置）；应用图标 1024×1024（现成 `assets/icon.png` 可改）。
- [ ] 关键词/简介：`英语口语、学英语、AI 外教、英语对话、口语陪练、多语种、CEFR` 等。

### 4.5 不上架、私人自用怎么装？（三种路线对比）

**上架 App Store 不是必须的**——自己用完全可以不上架、不审核、不备案。但"要不要花 $99/年"取决于你的设备和有没有 Mac：

| 路线 | 费用 | 有效期 | 怎么装 | 需要什么 | 适合谁 |
|---|---|---|---|---|---|
| **A. 免费 Apple ID 签名**（Xcode 个人团队） | **¥0** | **7 天**（到期 App 打不开，要重新连 Xcode 签名安装；数据一般保留） | 数据线连电脑，Xcode 直接 Run 到 iPhone/iPad（首次要在手机「设置→通用→VPN与设备管理」信任证书；免费账号同时安装的 App/设备数有限） | **本地 Mac + Xcode**（必须能连手机） | 先试验/不介意每周重签一次的人 |
| **B. $99/年 个人开发者账号，不上架，用 TestFlight 装给自己**（推荐长期自用） | $99/年（≈¥688） | 上传的构建 **90 天**有效，到期重新上传一版即可 | 云 Mac 或本地 Mac 打包上传 App Store Connect → iPhone 装 **TestFlight** → 安装自己的 App（自己作为内部测试员，**无需审核**） | 开发者账号 + Mac（可用云 Mac，不必本地连手机） | 想长期稳定用、又没有 Mac / 不想每周重签的人 |
| **B2. $99/年 + Ad Hoc 签名** | $99/年 | 描述文件约 1 年 | 打一个 Ad Hoc ipa 发给已登记 UDID 的 iPhone，电脑/爱思助手安装 | 开发者账号 + Mac；每台设备要登记 UDID（每年最多 100 台） | 自己 + 少数几个朋友 |
| **C. 第三方共享证书 / 企业证书侧载** | 免费或几块钱 | 随时掉签 | 爱思助手等 | — | ❌ 不推荐：掉签、封号、安全风险，也违反 Apple 条款 |

**关键结论：**
- **只想自己用 → 不需要上架，不需要备案，不需要审核。**
- **想完全 0 费用 → 路线 A（免费 Apple ID + 自己的/借的 Mac）**，代价是 **7 天重签一次**（只重装，不用改代码，几分钟）。
- **不想每周折腾 → 路线 B（$99/年 + TestFlight）**：不上架、不审核，**每 90 天上传一次**即可；且上传后可用 iPhone 上的 TestFlight 直接装，**不要求本地 Mac 连手机**（云 Mac 也能完成）。
- 无论哪条路，**编译都需要 Mac（本地或云 Mac）**——iOS 没有"Windows 直接装"的官方途径。

### 4.6 路线 A：免费 Apple ID 签名（0 费用、不上架）——Mac 上操作步骤

> 详细版另见 `iOS 路线A 免费签名安装指南（Mac 照着做）.md`。这里写要点。

1. **Mac 准备**：装 Xcode（App Store 免费）→ 打开一次同意协议 → `sudo xcodebuild -runFirstLaunch`；安装 CocoaPods：`brew install cocoapods`（或 `sudo gem install cocoapods`）。
2. **拿到工程**：把 `D:\EN Speak\手机版（Android + iOS）` 整个文件夹拷到 Mac（或 `git clone` 仓库）。
3. **首次编译**：
   ```bash
   cd "手机版（Android + iOS）"
   flutter pub get
   cd ios && pod install && cd ..
   ```
   （首次会下载 iOS 插件与 sherpa_onnx iOS 库；若 bundle id 冲突/被占用，改 `ios/Runner.xcodeproj` 的 `PRODUCT_BUNDLE_IDENTIFIER` 为 `com.<你的名字>.enspeak`）
4. **Xcode 打开** `ios/Runner.xcworkspace` → 选中 **Runner** target → **Signing & Capabilities** → 勾 **Automatically manage signing** → Team 选 **Personal Team（你的免费 Apple ID，需在 Xcode → Settings → Accounts 先添加）** → 插上 iPad/iPhone（数据线，选中设备）；如提示 "Developer Mode"，在设备「设置 → 隐私与安全性 → 开发者模式」打开并重启，再在设备「设置 → 通用 → VPN与设备管理」信任你的开发者证书。
5. **运行**：Xcode 点 ▶（或终端 `flutter run --release -d <设备>`；要好看日志用 `flutter run --profile -d <设备>`），装到 iPad 先验证，再装 iPhone。
6. **7 天续期**：到期 App 打不开 → 连回 Mac，Xcode 再点一次 ▶（或 `flutter run --release`）覆盖安装即可，数据保留，不用改代码。**别删 App**（删了要重填 Key 和重新下模型）。
7. **注意**：免费账号同时安装的 App 数和可注册设备数有限（自己 1–3 台设备够用）；`bundle id` 需全局唯一（可用 `com.haierxion.enspeak` 之类）。

### 4.7 ⭐ iOS 重点验收：段落停顿 & 初始语音加载（用户特别要求）

这两个问题在 Android 上已经修过两轮（① 每句新建 WebSocket 握手 → 改持久连接；② edge-tts 自带 ~0.2s 首静音 + ~0.8s 尾静音 → 原生解码裁剪；③ 等整条回复流完才朗读 → 流式逐句合成）。**iOS 上必须重新验收**，因为音频裁剪换成了 Swift 版、音频会话也不同：

**测试准备（Xcode 控制台或 `flutter run --profile` 日志里看 `[TTS]` 行）**
- 设置 → 语速 +15%、句间停顿 **0.08s** → 发一条会得到多句回复的消息（如自由对话里发 `I goed to the park yesterday and I see a big dog. What about your day?`）
- 听感对照：再把句间停顿改成 **0.50s**，重发一条，听两句之间的停顿是否明显变长
- 再改语速 **-20%** 与 **+30%** 各听一次

**期望的日志与数值（与 Android 版一致）**
| 检查点 | 期望 |
|---|---|
| 读取设置 | `[TTS] session start rate=15% gap=80ms voice=...`（gap 跟随你设的秒数×1000） |
| 静音裁剪 | `[TTS] synth ok ...ms (xxch, trim xxms) "..."` —— 没有 `FAILED`；trim 耗时约 50–200ms（AVFoundation 解码） |
| 首句加载 | `[TTS] first audio start at ≈ 800–1500ms`（从回复开始流式到达算起；iPhone 上 ≤ 2000ms 为正常，Wi-Fi 下更快；比 Android 旧版 6–10s 大幅降低） |
| 句间停顿 | `sentence #N done at Xms, gap 80ms` → 下一条 `play #N+1 begin at ≈ X+80+~100ms`；gap 改 500ms 时 `play` 时间相应推迟约 420ms |
| 语速 | 同一句在 -20% 与 +30% 下听感明显变快/变慢（音频时长差约 1.5 倍） |
| 静音裁剪是否真生效 | 若 Swift 裁剪失败（日志出现 `trim ... FAILED` 或 `trim_failed`）→ 会退回播原 MP3，此时句间又会多 ~0.9s 静音 → 必须排查 `AppDelegate.swift` 的 AVFoundation 实现 |

**iOS 额外听感检查**
- iPhone 侧面**静音拨片打开**时：朗读仍有声音（`.playback` 生效）；如果没声 → 检查 `audioMode('playback')` 是否被调用。
- 点麦克风说话：提示音/朗读必须从**扬声器**出声而不是听筒小音量（`.defaultToSpeaker` 生效）。
- 录音中点说话、播报中打断：不应叠音。

---

## 五、功能清单（iOS 首版目标 = 与 Android 版对齐）

> 与 Android 预览版一致，全部保留、不阉割：
- 底部 4 Tab：💬 对话 / 🎭 情景 / 🎧 语音 / ⚙️ 设置
- 对话：流式回复、`✓ 更正的表达` + `💡 母语解释`、朗读 / 复制 / 翻译（14 语言）
- 输入：打字 + **本地 Whisper 语音识别**（tiny/base/small 直链下载，识别语言跟随「我的语言」）
- 朗读：edge-tts 持久连接 + 流式逐句合成 + **首尾静音裁剪** + 语速（默认 +15%）/ 句间停顿（默认 0.10s）
- 顶部 4 选择器：我说 / AI 回答 / 风格（5 内置 + 自定义语气）/ 难度（CEFR 自动 + A1–C2）
- 情景：9 内置 + 🎧 语音自由对话 + 自定义情景（手动 / AI 一键生成 / 编辑 / 删除）
- 🎧 语音页：大麦克风、纠错文字、「我说过的话」半屏列表
- 📊 结束并评分：CEFR 等级 + 综合分 + 五维分 + 母语点评
- 设置：10 家 AI 服务商、母语、音色、语速、停顿、自动朗读、识别模型下载、浅/深主题、界面语言（中/English）
- 历史自动保存（按语言:情景分线程）
- 后续版本（与 Android 同步）：🦙 手机内置本地大模型（llama.cpp）、录音自动断句、导出、发音评测

**iOS 首版可先不做的（可选，不强求）**：iPad 大屏双栏适配（iPad 仅作开发测试机，见 §5.1）、灵动岛/锁屏实时活动、Apple Watch、快捷指令（Shortcuts）扩展。

### 5.1 关于 iPad：只当"开发期测试机"，正式目标是 iPhone

**定位**：最终要给别人/自己用的是 **iPhone**；iPad 只是手头现成的苹果设备，**开发期间借它来装包调试、验证 iOS 版能不能跑通**（真实设备上验证签名、麦克风、音频会话、Whisper、edge-tts、网络等），**不把 iPad 当发布目标，不做 iPad 大屏优化**（省 3–5 天）。

| 方面 | 说明 |
|---|---|
| 能不能用 iPad 调试？ | 能。Flutter iOS 工程默认同时支持 iPhone/iPad（`TARGETED_DEVICE_FAMILY = 1,2`），iPad 连上 Mac（或无线调试）就能装包；**免费 Apple ID 也能装到自己的 iPad 上测试**（签名 7 天有效），早期试验不花钱 |
| iPad 能验证什么 | 代码能否编译启动、签名/描述文件流程、**页面与交互逻辑**、DeepSeek 等 10 家对话、**edge-tts 持久连接与朗读**、**静音裁剪（Swift 版）**、**本地 Whisper 模型下载与识别**、配置/历史持久化、评估评分、**Swift/原生通道**、大部分音频播放 |
| iPad 测不出来的（iPhone 才有的） | ① **听筒/扬声器路由**：iPad 没有听筒，iPhone 默认走听筒声音很小 → 必须靠代码里 `.playAndRecord + defaultToSpeaker` 强制外放，并在真 iPhone 上确认；② **刘海/灵动岛、窄屏排版、键盘遮挡、手指可达性**（iPad 屏幕宽，手机紧凑布局的问题暴露不出来）；③ **性能/内存**：iPad 芯片更强，Whisper 速度不能代表 iPhone（中端/老 iPhone 会慢一些）；④ 蜂窝网络下 edge-tts/模型下载表现；⑤ Face ID/屏幕锁定、来电打断的实际行为 |
| 结论 | iPad 阶段可把"功能逻辑 + 音频管线 + 原生裁剪 + 模型识别"全验证完；**发布前必须找一台真 iPhone 做最终验收**（自己的/借朋友的，或用 TestFlight 让有 iPhone 的测试员装） |
| 上线时怎么勾选 | App Store Connect 里「支持设备」只勾 **iPhone**（iPad 用户仍能在 iPad 上以 iPhone 兼容模式运行，不需要额外交 iPad 截图、也不需要过 iPad 分屏窗口要求）；以后想做 iPad 大屏版再单独加回 |
| 开发时注意 | iPadOS 16+ 连接 Xcode 真机调试需在 iPad「设置 → 隐私与安全性 → **开发者模式**」打开并重启；首次装包后到「设置 → 通用 → VPN与设备管理」**信任开发者证书**；免费 Apple ID 的 7 天到期后需重新编译安装（或提早升级 $99 账号） |
| 还是绕不开 Mac | iPad 本身不能编译/签名 App → 仍然需要 **Mac + Xcode**（或先用云 Mac 做"能编译出 ipa"的验证，但装到 iPad 真机最好有本地 Mac） |

---

## 六、难处与风险（按严重程度排序）

### 6.1 🔴 硬门槛：Mac + Xcode
- Windows 无法编译/签名 iOS 应用；必须 macOS + Xcode。
- 对策：买/借 Mac（Mac mini M4 约 ¥4,499 / 二手 M1 mini 约 ¥2,000）；或先用云 Mac（Codemagic 免费额度、GitHub Actions macOS runner 有免费分钟数）把工程编译跑通；**调试/装到 iPhone 还是最好有本地 Mac**。
- 虚拟机装 macOS（黑苹果）不稳定且违反 Apple 协议，不推荐。

### 6.2 🔴 Apple Developer 账号与签名
- $99/年；个人账号注册需要身份证件与双重认证（审核 1–3 天）。**不上架自用可先不买**：免费 Apple ID 也能签名装到自己设备（7 天过期，需连接 Mac 重签），见 §4.5。
- 证书/描述文件一年有效，到期需重新签名重装（TestFlight 构建 90 天有效）。
- 对策：预算列进计划；早期用免费 Apple ID 仅验证 7 天，确定要做再付费。

### 6.3 🔴 App Store 审核（功能可用性）——审核员没有 API Key
- 审核员安装后：无 Key → 对话报错；不下载模型 → 语音不可用；容易以「核心功能无法体验 / 最低功能」打回。
- 对策：
  - 提供**审核用测试 Key**（在审核信息里注明；建议用单独 Key + 低额度，用完可吊销）；
  - 首次启动引导更醒目：「设置 → 填 Key」路径在空对话欢迎页加一行提示；
  - 模型下载：审核时可不测语音（打字对话即可体验核心）；备注说明。
- 其他可能被问的：AI 生成内容（年龄分级 + 免责声明 + 反馈入口）；隐私政策 URL；iPad 适配（最低要求能跑即可）；登录墙（无登录 ✓ 加分）。

### 6.4 🟡 中国大陆区备案（App 备案）
- 中国区 App Store 上架必须填 ICP 备案号（个人可备案；无线下服务器需在备注写清「不提供自有服务器、用户自备第三方 AI 服务」）。
- 周期 1–20 个工作日、需要实名与 App 签名信息；政策可能变化。
- 对策：**先上非中国大陆区 + TestFlight**，备案同步办理；急用就自用签名/TestFlight。

### 6.5 🟡 音频会话与原生裁剪（iOS 侧要新写并真机验证）
- 静音裁剪：Android 用 MediaCodec；iOS 需 Swift 版（AVAssetReader/AVAudioFile + 同样的阈值/30ms 规则），必须真机验证与 Android 行为一致（否则又会回到"停顿很久"）。
- 外放/听筒：iPhone 默认 `.playAndRecord` 走听筒（声音小），必须设置 `.defaultToSpeaker`/`overrideOutputAudioPort(.speaker)`；插拔耳机、蓝牙耳机（AirPods HFP/A2DP 切换）要测；来电/闹钟打断后要正确回到空闲。
- 录音与播放切换：沿用 Android 逻辑——说话前停止朗读。
- iOS 静音开关：**iPhone 侧面静音拨片会让「播放类」音频静音**！需要在 `AVAudioSession` 用 `.playback` + `AVAudioSessionCategoryOptionMixWithOthers`? 实际上：App 播放语音需要不受静音键影响 → `AVAudioSession.sharedInstance().setCategory(.playback)` 的 `.playback` 类别默认忽略静音开关 ✓（AVPlayer 在 playback 类别下不受静音开关影响）；但录音时切到 playAndRecord 就可能受静音键影响——对策：录音只用 `.playAndRecord` 且只录音不播放；播放前切回 `.playback`。这是 iOS 特有的坑，必须真机测。

### 6.6 🟡 sherpa-onnx iOS 集成
- `sherpa_onnx` 包已声明 `sherpa_onnx_ios` 2.0.4；需确认 Podfile 最低版本与架构（arm64 device + simulator）。iOS 模拟器可能性能差，**必须真机测**。
- 模型下载（290MB base）在 iPhone 蜂窝/Wi-Fi 下载需测试断点/超时；hf-mirror 国外也可访问、huggingface 回退已内置。
- 性能参考：A 系列芯片 CPU 跑 tiny/base 应快于多数安卓机；后续可选 CoreML 加速。

### 6.7 🟡 屏幕/交互细节
- 刘海/灵动岛：状态栏高度 SafeArea 已有；顶部 AppBar 需检查不被遮挡。
- 底部 Home 指示条：底部 Tab 与输入框已用 SafeArea(bottom)；键盘弹出时输入框与 Home 条间距。
- 侧滑返回：Flutter 默认 Material 页在 iOS 有边缘返回手势（若手感不好可统一加 CupertinoPageRoute）。
- 字体：iOS 中文/英文混排正常；截图时注意中文界面为主。

### 6.8 🟢 语音朗读网络
- 微软 edge-tts 国际可直连；国内手机网络到微软延迟可能偏高（Android 已实测 0.4–1.5s/句），iOS 无特殊限制。
- 审核员在美国访问微软朗读正常。

### 6.9 🟢 版本维护
- 与 Android 共用同一份 Dart 代码：以后桌面/Android 加功能（本地大模型、VAD 等）iOS 基本自动获得，只需维护 `AppDelegate.swift` 里的裁剪实现与签名/构建脚本。

---

## 七、分阶段计划与里程碑

> 前提：有 Mac（或云 Mac）+ Apple Developer 账号已完成注册。

### 阶段 0：准备（1–2 天）🧰
- [ ] Mac 安装 Xcode / CocoaPods（或云 Mac 建好项目）
- [ ] Apple Developer Program 注册通过；App Store Connect 创建 App（Bundle ID、名称）
- [ ] `flutter create --platforms ios .` → `flutter build ios --no-codesign` 编译通过
- ✅ 验收：无签名能出 .app 包

### 阶段 1：工程跑通（2–3 天）📱
- [ ] 真机调试证书/自动签名跑通，App 装到 iPhone
- [ ] 首屏/4 Tab 浏览正常；DeepSeek Key + 文字对话 + 纠错卡 + 评估报告正常
- [ ] `Info.plist` 权限文案、ATS、显示名、图标、启动页
- ✅ 验收：iPhone 上能打字完成一次咖啡店对话 + 看到纠错 + 评分

### 阶段 2：平台适配（3–5 天）🔧
- [ ] Swift 版 `trimMp3`（AVFoundation）实现并验证与 Android 一致（日志：gap 生效、首句 ~1s 内出声）
- [ ] AVAudioSession：外放、耳机/蓝牙、静音拨片、来电/闹钟中断恢复
- [ ] 语音输入：麦克风权限弹窗与拒绝引导；本地 Whisper 模型下载 + 识别真机验证
- [ ] edge-tts 持久连接 + 流式朗读真机验证
- [ ] 🎧 语音自由对话页验证
- [ ] SafeArea / 键盘 / 横屏 / iPad 基本可用
- ✅ 验收：真机完成「说话 → 识别 → 纠错 → 朗读」全流程，停顿/语速设置生效

### 阶段 3：打磨与测试（1–2 周）🧪
- [ ] 真机矩阵：**开发期用 iPad 验证功能逻辑/音频/原生裁剪/识别**；**发布前用真 iPhone 验收**（至少 1 台，最好一台刘海屏 + 一台灵动岛机型；借朋友手机或 TestFlight 找 iPhone 测试员）
- [ ] 弱网/无网/来电/切后台/锁屏/静音拨片/蓝牙耳机/耳机拔出 全测
- [ ] 修 bug、内存/发热、启动速度
- [ ] 加「关于」免责声明、内容反馈入口、隐私政策文案
- ✅ 验收：连续自用 3 天无崩溃/明显 bug

### 阶段 4：TestFlight（1–2 周）✈️
- [ ] Archive 上传审核（TestFlight 内部 100 人免审；外部测试员需 Beta App Review 1–2 天）
- [ ] 收集 5–20 人反馈修问题（用户/同学）
- ✅ 验收：外部测试员可在 iPhone 安装 EN Speak 使用

### 阶段 5：上架 App Store（1–3 周+，审核不可控）🏪
- [ ] 准备截图（6.9"/6.7" 等）、简介、关键词、隐私政策 URL、App 隐私标签、年龄分级、审核备注 + 测试 Key
- [ ] 提交审核 → 处理回复/打回修改（预留 1–2 轮）
- [ ] 中国区：同步办理 App 备案，通过后勾选中国区
- ✅ 验收：App Store 上架，搜索「EN Speak」可见

### 总工期

| 阶段 | 预计 | 依赖 |
|---|---|---|
| 0 准备 | 1–2 天 | Mac（或云 Mac）+ 开发者账号 |
| 1 工程跑通 | 2–3 天 | 阶段 0 |
| 2 平台适配 | 3–5 天 | 阶段 1 |
| 3 真机测试 | 1–2 周 | 阶段 2 |
| 4 TestFlight | 1–2 周 | 阶段 3 |
| 5 上架审核 | 1–3 周（不可控） | 阶段 4 + 备案（中国区） |
| **合计** | **约 5–9 周**（其中纯开发约 1.5–2.5 周） | — |

---

## 八、成本预算

| 项目 | 费用 | 说明 |
|---|---|---|
| Apple Developer Program | **$99/年（≈ ¥688/年）** | 必须（个人） |
| Mac（三选一） | 已有则 ¥0；二手 M1 Mac mini ≈ ¥2,000；新 Mac mini M4 ≈ ¥4,499；云 Mac（Codemagic/其他）≈ $0–30/月 | 编译必须；真机调试强烈建议本地 Mac |
| iPhone 测试机 | 已有 iPhone 则 ¥0（你自己的手机即可） | 建议一台刘海屏 + 一台灵动岛 |
| 隐私政策托管 | ¥0 | GitHub Pages / 仓库 docs |
| App 备案（中国区） | ¥0（自行在云厂商备案系统办理） | 需实名；周期 1–20 工作日 |
| 自定义域名（可选） | ¥30–80/年 | 非必须 |
| API 费用 | 复用自己 DeepSeek Key（按量计费，日常练口语很低） | 审核测试 Key 另建、低额度 |
| **合计（最低）** | **¥0**（路线 A：免费 Apple ID + 已有/借的 Mac，7 天重签一次）或 **约 ¥688/年**（路线 B：$99 + TestFlight，90 天续传一次；已有 Mac） | 不含新购 Mac；见 §4.5 |

---

## 九、上架材料清单（提交前逐项打勾）

- [ ] App 名称：EN Speak ／ 副标题：多语种口语陪练（30 字符内）
- [ ] 图标 1024×1024（无透明通道、无圆角）
- [ ] 截图：6.9" / 6.7"（主界面/情景/语音自由对话/评估报告/设置）3–10 张，可用模拟器 + 真机截图（仅 iPhone，不需要 iPad 截图）
- [ ] 简介 + 关键词（英语口语、学英语、学口语、AI 外教、英语对话、多语种、CEFR、口语陪练…）
- [ ] 隐私政策 URL（GitHub Pages）；App 隐私标签：不收集数据
- [ ] 年龄分级问卷（AI 聊天 → 12+/17+）
- [ ] App Review Information：**测试 Key** + 使用路径（设置 → 对话引擎 → DeepSeek → 粘贴 Key）+ 说明"无需登录、模型在设置里下载、其余功能可直接体验"
- [ ] 出口合规：仅使用标准 HTTPS（豁免加密问卷，选「仅标准加密」）
- [ ] 中国大陆区：ICP 备案号（App 备案通过后）
- [ ] 测试流程：TestFlight 内测一键安装说明（给测试员）

---

## 十、验收清单（iOS 真机）

**核心流程**
- [ ] 冷启动 → 欢迎页 → 填 DeepSeek Key → 发消息 → 流式回复 + 纠错卡 + 朗读
- [ ] 首句出声：从发送到听到声音（Wi-Fi 下目标 ≤ 3–4 秒），后续句子间隔与「句间停顿」设置一致（0.08s vs 0.50s 明显不同）
- [ ] 语速：-20% 与 +30% 听感明显不同
- [ ] 语音输入：点麦克风 → 授权弹窗 → 说一句 → 识别出文字并发送（Whisper 模型在设置里下载）
- [ ] 🎧 语音自由对话：点说话、下方纠错文字、「我说过的话」半屏列表
- [ ] 风格切换（含自定义语气）、难度切换、情景切换、自定义情景（AI 生成 + 手动）、清空对话
- [ ] 翻译、复制、朗读、结束并评分（CEFR 报告）
- [ ] 14 语言切换（我说/AI 回答分开）、母语设置、音色、主题、中/英界面
- [ ] 历史持久化（杀进程重开仍在）、自动保存
- [ ] 10 家服务商切换（至少 DeepSeek + 自定义/通义 验证）

**iOS 专属**
- [ ] 静音拨片打开时，朗读仍有声音（`.playback` 类别）
- [ ] 录音时声音从扬声器外放（不是听筒小音量）
- [ ] 来电/闹钟打断后录音停止、回到可再次说话状态
- [ ] 插拔有线耳机/蓝牙耳机后播放与录音路由正常
- [ ] 拒绝麦克风权限后的提示与「去设置」引导
- [ ] 刘海/灵动岛机型顶部不被遮挡、底部 Home 条不压住 Tab/输入框
- [ ] 键盘弹出时输入框上移、可滚动查看历史消息
- [ ] 横/竖屏（或锁定竖屏）表现正常；iPad 至少不崩、可放大使用
- [ ] 弱网/断网提示正确、模型下载中断可续传

---

## 十一、需要确认的决定（按默认执行）

1. **Mac**：有没有 Mac？没有的话先买 Mac mini 还是先用云 Mac 编译？—— 默认：先云 Mac 验证编译，要长期维护/真机调试就买 Mac mini。
2. **开发者账号 / 上架**：先不上架、私人自用——是否接受「0 费用 + 7 天重签」的路线 A，还是上「$99/年 + TestFlight 自用」的路线 B（推荐长期）？—— 默认：先按路线 A 做出来试用，觉得顺手再升级路线 B。
3. **上架区域**：先非中国大陆区上架 + TestFlight（最快），中国大陆区等备案 —— 默认这样。
4. **审核测试 Key**：用单独建一个 DeepSeek Key（低额度、仅审核用）放在审核备注里 —— 默认这样。
5. **应用名/包名**：显示名 `EN Speak`，Bundle ID `com.enspeak.enspeak` —— 默认这样。
6. **工程组织**：在现有「手机版（Android + iOS）」Flutter 工程里加 `ios/`（一套代码两平台），需要时把文件夹改名「手机版」—— 默认这样。
7. **最低系统版本**：iOS 15+（Flutter 3.50 模板默认 `IPHONEOS_DEPLOYMENT_TARGET = 15.0`，保留 15.0）。
8. **iPad 的用途**：仅作为开发期测试机（验证功能/音频/原生裁剪/识别）；正式目标 iPhone，不做 iPad 大屏适配；上架只勾 iPhone —— 已按此写入计划书 §5.1。

---

## 十二、一页速览

- **代码复用 95%**：同一 Flutter 工程加 `ios/` 即可；只需新写 Swift 版「TTS 首尾静音裁剪」+ `Info.plist` 权限/ATS + `AVAudioSession` 音频会话
- **硬门槛在代码之外**：Mac + Xcode、$99/年 开发者账号、App Store 审核（尤其「审核员没有 Key 无法体验」要用测试 Key 解决）、中国区需 App 备案
- **iOS 特有坑**：静音拨片会让默认音频静音（用 `.playback` 类别）、录音要强制外放、来电打断要恢复、ATS/本地网络权限、sherpa-onnx 必须真机验证
- **路线**：工程跑通（2–3 天）→ 平台适配（3–5 天）→ 真机测试（1–2 周）→ TestFlight（1–2 周）→ App Store（1–3 周+）
- **最低成本**：已有 Mac/iPhone 的情况下约 ¥688/年；没 Mac 再加 Mac mini 约 ¥2,000–4,500
