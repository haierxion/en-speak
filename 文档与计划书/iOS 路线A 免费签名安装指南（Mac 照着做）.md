# EN Speak · iOS 路线 A（免费 Apple ID 签名，不上架）— Mac 照着做指南

> 目标：**0 费用**把 iOS 版装到自己的 iPad（先验证）/ iPhone（最终使用）上。
> 免费 Apple ID 签名有效期 **7 天**，到期连回 Mac 重新点一次 ▶ 覆盖安装即可（数据保留）。
> 所有能从 Windows 侧准备的东西都已经做好（ios/ 工程、权限、图标、Swift 裁剪、音频会话、Dart 调用），你只需要在 Mac 上完成编译与安装。

---

## 一、需要准备什么

| 东西 | 说明 |
|---|---|
| 一台 **Mac**（macOS 较新版本） | 装 Xcode 用；Windows 做不了这一步。可借朋友/学校的 Mac，或租云 Mac（注意：免费签名路线需要 USB 连设备，云 Mac 一般无法连你的 iPad/iPhone，**最稳是本地 Mac**） |
| **Xcode**（App Store 免费下载，约 10–15GB） | 首次打开同意协议、等它安装组件完成 |
| **CocoaPods** | 终端执行 `brew install cocoapods`（没装 brew 就 `sudo gem install cocoapods`） |
| **Flutter SDK**（macOS 版，3.50+） | 解压到 `~/flutter`，把 `~/flutter/bin` 加进 PATH；`flutter doctor` 看到 Xcode ✓ 即可 |
| **Apple ID**（免费即可） | Xcode → Settings → Accounts 里登录（不用买 $99 开发者账号） |
| 数据线 + **iPad**（先验证）/ **iPhone**（最终验收） | 数据线要能传数据；iPadOS/iOS 需在「设置 → 隐私与安全性 → 开发者模式」打开并重启（iOS 16+） |

---

## 二、把工程拷到 Mac

把 Windows 上的整个文件夹拷过去（U 盘/网盘/局域网，或 git clone）：

```
D:\EN Speak\手机版（Android + iOS）\      →  拷贝到 Mac（比如 ~/en_speak_mobile）
```

> 只需要 `手机版（Android + iOS）` 这个文件夹（内有 `lib/`、`android/`、`ios/`、`packages/`、`assets/`、`pubspec.yaml`）；不需要 `build/`、`.dart_tool/`、`.venv`。

在 Mac 终端：

```bash
cd ~/en_speak_mobile
flutter pub get
cd ios && pod install && cd ..
```

- 第一次 `pod install` 会拉取 iOS 插件与 `sherpa_onnx_ios` 原生库，需要几分钟；成功后会生成/更新 `Runner.xcworkspace`。
- 如果 `pod install` 报最低版本问题，打开 `ios/Podfile`，把 `# platform :ios, '15.0'` 的 `#` 去掉保存再 `pod install`。

---

## 三、Xcode 签名 & 装到设备（免费 Apple ID）

1. 双击打开 **`ios/Runner.xcworkspace`**（注意是 `.xcworkspace` 不是 `.xcodeproj`）。
2. 左侧选中 **Runner** 项目 → TARGETS 里选 **Runner** → 打开 **Signing & Capabilities**：
   - 勾选 **Automatically manage signing**
   - **Team** 选 **Personal Team (你的 Apple ID)**（没有就先 Xcode → Settings → Accounts → 加 Apple ID）
   - 若提示 *"A bundle identifier is not available"*（`com.enspeak.enspeak` 被别人占用了）：把 **Bundle Identifier** 改成唯一的，例如 `com.你的英文名.enspeak`。改这里只会影响 iOS 包名，不影响功能。
3. 数据线把 **iPad**（先验证用）连到 Mac：
   - iPad 弹「信任此电脑」→ 信任；Xcode 顶部设备选择器里选中它；
   - 若 Xcode 提示设备需要 **Developer Mode**：iPad 设置 → 隐私与安全性 → 开发者模式 → 打开 → 重启；
   - 首次装完提示不受信任：iPad 设置 → 通用 → VPN与设备管理 → 点你的 Apple ID → **信任**。
4. 点 Xcode 左上角 **▶ Run**（首次编译 3–10 分钟）。成功后 App（图标紫色麦克风，名 EN Speak）出现在设备桌面。

> 想用终端看日志：`flutter run --profile -d <设备id>`（日志里能看 `[TTS]` 行）；直接用 Xcode Run 时看 Xcode 底部 Console 也能看到 `[TTS]` 日志（Debug/Profile 构建都会打印）。
> 之后改了 Dart 代码：终端 `flutter run --release -d <设备>` 或 Xcode 再点 ▶ 即可；改了 `AppDelegate.swift` 必须用 Xcode/`flutter run` 重新编译。

---

## 四、首次使用（和在安卓上一样）

1. 打开 EN Speak → 设置 → 对话引擎 → 选 DeepSeek → 粘贴你的 API Key
2. 设置 → 语音识别 → 下载 `tiny`（约 150MB）或 `base`（约 290MB）
3. 回「💬 对话」：发消息或点麦克风说话（首次会弹麦克风权限；连电脑 Ollama 时会弹本地网络权限）
4. 信任证书后若 App 第一次闪退，重新点一次图标即可

---

## 五、7 天到期怎么办

- 到第 7 天 App 会打不开（提示不受信任/无法验证）。
- **不要删除 App！** 连回 Mac，在 Xcode 里对同一设备再点一次 ▶（或终端 `flutter run --release -d <设备>`）覆盖安装即可，聊天记录/Key/模型都保留（一般情况）。
- 觉得每周重签麻烦 → 升级路线 B（$99/年 + TestFlight，90 天续一次，不上架也能用）；届时只需在 App Store Connect 建一个 App 记录，`flutter build ipa` → 上传 → 自己装 TestFlight。

## 五·B、没有 Mac？云端编译 + Windows 数据线直接装（Sideloadly / 爱思助手）

> 前提结论：**iOS 不能像安卓那样用 USB 直连 Windows 用 adb 安装**；但可以「云端 Mac 编译出未签名 ipa → Windows 上用工具 + 你的 Apple ID 通过 USB 签名安装」，同样 **0 费用、7 天有效**。

### 步骤

1. **等云端编译出 ipa**：GitHub 仓库自带工作流 `.github/workflows/ios-unsigned.yml`（GitHub Actions 的 macOS 机器免费编译，公开仓库不占额度）。
   - 触发方式：仓库 Actions 页面 → **iOS unsigned IPA** → Run workflow；或改 `手机版（Android + iOS）/` 下任意代码自动触发。
   - 跑完后在该次运行页面底部下载产物 **`EN-Speak-ios-unsigned-ipa`**（解压得到 `EN-Speak-unsigned.ipa`）。
2. **Windows 准备**：
   - 安装微软商店的 **Apple Devices**（或 iTunes）——提供 Apple 移动设备 USB 驱动；
   - 安装 **Sideloadly**（sideloadly.io）或 **爱思助手**（任选其一，都能用 Apple ID 签名安装）；
   - 数据线连上 iPad（先试）或 iPhone → 设备「信任此电脑」；iOS 16+ 在设备「设置 → 隐私与安全性 → 开发者模式」打开并重启。
3. **签名并安装**（Sideloadly 为例）：
   - 把 `EN-Speak-unsigned.ipa` 拖进 Sideloadly → 选到你的设备 → Apple ID 填你的（建议用「App 专用密码」：Apple ID 管理页 → 登录与安全 → App 专用密码，不必填主密码）→ Start；
   - 多因素认证按提示输入验证码；等待上传+签名；
   - 装完到设备「设置 → 通用 → VPN与设备管理」→ 信任你的 Apple ID 证书 → 打开 EN Speak。
   - 爱思助手：工具箱 → IPA 签名 → 导入 ipa、填 Apple ID 签名 → 用「IPA 安装」通过 USB 装到设备。
4. **7 天到期**：不用重新构建，**同一个 ipa** 再签一次覆盖安装即可（数据保留；别删 App）。
5. **注意**：
   - Sideloadly / 爱思助手是第三方工具（非 Apple 官方），能否长期使用取决于 Apple 政策；注意 Apple ID 安全（用 App 专用密码）。
   - 首次运行若被系统提示「未受信任的企业级开发者」→ 去「VPN与设备管理」信任对应证书。
   - 免费账号同时最多装 3 个自签 App 之类限制与 Xcode 签名相同。
   - 以后要出正式版还是按路线 B（$99 + TestFlight）或买 Mac 用 Xcode。

---

## 六、⭐ 重点验收清单（段落停顿 & 初始语音加载）

> 这两个问题在 Android 上修过两轮（持久 WebSocket、首尾静音裁剪、流式逐句朗读）；iOS 上因为裁剪换成 Swift 版，必须重新验证。测试时请打开日志（Xcode Console 或 `flutter run --profile`），筛选 `[TTS]`。

### 6.1 段落停顿（句间停顿）

1. 设置 → 老师的声音 → 句间停顿先设 **0.08s**，语速 **+15%**。
2. 在「自由对话」发一条会长回复的消息，例如：
   `I goed to the park yesterday and I see a big dog. What about your day?`
3. 听感：每句之间几乎紧接着（轻微停顿）。
4. 再把句间停顿改成 **0.50s**，重发一条同样的话 → 每句之间应**明显停顿约半秒**。
5. 对照日志：
   - `[TTS] session start rate=15% gap=80ms ...` → 改成 0.50s 后应变成 `gap=500ms`
   - `[TTS] sentence #N done at Xms, gap 80ms` → 下一句 `[TTS] play #N+1 begin at (X + 约 170~200)ms`
   - 0.50s 时：`play` 应在 `done` 之后约 590–620ms 出现（= 500ms 停顿 + ~100ms 换文件）
6. 如果日志 `gap=80ms` 但听感仍很长（>0.5s）：看有没有 `trim ... FAILED` / `trim_failed`（说明 Swift 裁剪没生效，退回播原 MP3，自带 ~0.8s 尾静音）→ 把 Xcode Console 的报错发给我。

### 6.2 初始语音加载（首句出声时间）

1. 保持日志打开；从点「发送」到第一句开始播放的时间：
   - 日志里有 `[TTS] first audio start at <毫秒>ms`（从**收到回复第一段流式文字**开始计时）
   - 期望 Wi-Fi 下 **≈ 800–1500ms**；一般 ≤ 2000ms 视为正常（取决于到微软朗读服务器的网络）
   - 从「点发送」到出声的总时间 ≈ LLM 首个字返回时间 + 上述毫秒数（通常共 2–4 秒）
2. 如果 `first audio start` > 4000ms：检查是否首次合成触发了新连接（App 刚启动/空闲很久后第一条会重连一次，属正常）；连续发第二条应明显更快。
3. 如果完全没出声：先确认 iPhone 侧面**静音拨片**没有静音——我们代码里朗读用 `.playback` 类别应不受影响；若静音拨片打开时没声，就是 `audioMode('playback')` 没生效（把日志发我）。

### 6.3 语速

- 设置里把语速改成 **-20%** 发一条，再改 **+30%** 发同样一句：同长度句子听感应有约 1.5 倍的快慢差；日志 `session start rate=-20%` / `rate=30%` 对应变化。

### 6.4 其他 iOS 专项

- [ ] 点麦克风录音时，声音从**扬声器**出（不是听筒小音量）
- [ ] 静音拨片打开时朗读仍有声
- [ ] 播放中点麦克风 / 录音中播报：不叠音
- [ ] 来电或闹钟打断后，录音停止、回到可再次说话的状态（如果卡在“正在听”请把现象告诉我）
- [ ] 首次下载 Whisper 模型成功，说完一句能识别出文字并自动发送
- [ ] 切到 🎧 语音自由对话页：大麦克风、下方纠错文字、「我说过的话」半屏列表正常
- [ ] 「结束并评分」报告页正常显示（CEFR + 分数 + 点评）
- [ ] 杀进程重开：历史/Key/设置都在
- [ ] 刘海/灵动岛机型顶部不遮挡，输入框不被底部条压住

---

## 七、常见问题

| 现象 | 处理 |
|---|---|
| Xcode 报签名错误 / bundle id 不可用 | 改 Bundle Identifier 为 `com.你的名字.enspeak`（Signing & Capabilities 里改，会自动同步） |
| `pod install` 失败 | 确认已装 CocoaPods；`pod repo update` 后重试；检查 `ios/Podfile` 取消注释 `platform :ios, '15.0'` |
| 设备上 App 图标灰色/打不开 | 设备 设置 → 通用 → VPN与设备管理 → 信任你的开发者证书；或重新 Run 一次 |
| 提示设备未开启开发者模式 | 设置 → 隐私与安全性 → 开发者模式 → 打开并重启（iOS 16+） |
| 编译报 `AppDelegate.swift` 相关 Swift 错误 | 把这行报错（文件路径:行号 + 信息）发我，我改好再给你 |
| sherpa-onnx iOS 编译/链接失败 | 记下 `pod install` 或 Xcode 的报错信息发我 |
| 声音从听筒出来（iPhone 上录音时） | 把日志发我——`audioMode('record')` 是否被调用（只在 iOS 上调用）；iPhone 上需要 `overrideOutputAudioPort(.speaker)` 生效 |
| 7 天到期 | 连 Mac 重新 Run 一次覆盖安装，数据保留；别删 App |

---

## 八、一页速览

- 拷贝 `手机版（Android + iOS）\` 到 Mac → `flutter pub get` → `pod install` → 打开 `ios/Runner.xcworkspace` → Signing 选 Personal Team → 选设备点 ▶
- 免费 Apple ID 7 天有效；到期连 Mac 重装不删数据
- 重点验收：**句间停顿**（0.08s vs 0.50s 听感 & 日志 `gap=` / `play begin`）、**首句加载**（`first audio start` ≈ 0.8–1.5s）、**静音裁剪**（日志无 `FAILED`）、**语速**（-20% vs +30%）、**静音拨片/外放**
