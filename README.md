<div align="center">

# 🎙 EN Speak · 多语种口语陪练

**和 AI 老师「开口」练口语的 Windows 桌面应用** —— 本地语音识别 · 多家 AI 对话 · 微软神经语音朗读

[![Platform](https://img.shields.io/badge/platform-Windows%2010%2F11-0078D6?logo=windows&logoColor=white)](#-下载安装)
[![Python](https://img.shields.io/badge/Python-3.13-3776AB?logo=python&logoColor=white)](#-从源码运行)
[![License](https://img.shields.io/badge/license-MIT-green)](LICENSE)
[![Release](https://img.shields.io/badge/release-v1.1.0-blue)](https://github.com/haierxion/english-speaking-practice/releases)

[⬇️ 下载安装](#-下载安装) · [✨ 功能亮点](#-为什么用它) · [🗺 版本路线](#-roadmap) · [❓ 常见问题](#-faq) · [🧑‍💻 源码运行](#-从源码运行)

</div>

---

## 这是什么？

一个**装在电脑上的英语（及更多语言）口语陪练**——适合想**学英语、学口语、练英语口语和日常英语对话**的人：按下麦克风说一句，AI 老师当场听懂、纠错、并用自然的人声回答你——就像跟一位耐心的母语老师面对面聊天。

和普通「AI 聊天框」不同，它是**语音优先**的：

- 🎤 **说出去**：本地 Whisper 识别你的语音（N 卡 GPU 加速，没有 N 卡自动 CPU，不花一分钱）
- 🧑‍🏫 **聊回来**：DeepSeek / OpenAI / Claude / Gemini / 通义千问 / Kimi / 智谱 / 硅基流动 / Ollama 本地 / 自定义接口 —— 用你自己的 Key，选哪家都行
- 🔊 **念给你听**：微软 Edge 神经语音朗读（Aria、云希、Elvira…14 种语言各有多种音色）
- ✍️ **纠你的错**：说错了会给出 **✓ 更正的表达** + 一行**母语解释**，纠完接着聊，不打断对话
- 📶 **按 CEFR 等级练**：A1–C2 六档国际标准难度，老师自动匹配词汇和句子复杂度
- 🎭 **自定义语气**：5 种内置风格之外，还能自己描述想要的语气（如"热情大哥"）
- 📊 **结束并评分**：聊完点「结束并评分」，按 CEFR 标准给口语能力打分并点评

![主界面](docs/screenshots/main.png)

## 为什么用它？

> 不止是「聊两句」，而是把口语练习里真正需要的细节都做了。

| | 亮点 |
|---|---|
| 🗣 **14 种语言，且「我说的」和「AI 回的」分开设** | 👤 我说中文 · 🤖 AI 回英语（双语练习）；或者我说英语 · AI 回英语（沉浸练习）。识别语言、例句、提示都跟着「我说」走；回复、音色、情景名跟着「AI 回答」走 |
| 🎭 **5 种回答风格 + 推荐音色** | 日常口语（会用俚语、缩略）、专业正式、毒舌吐槽、幽默活泼、温柔鼓励 —— 切换风格自动换成匹配的音色，告别千篇一律的"客服腔" |
| 🎧 **语音自由对话**（纯语音模式） | 不显示任何对话文字，屏幕上只有一个大麦克风。说话即聊，纠错以文字轻轻显示在下方，右侧还有「我说过的话」可回看（可滚动、边缘渐隐） |
| 📶 **CEFR 分级难度** | 难度下拉选 **A1 入门 → A2 初级 → B1 中级 → B2 中高级 → C1 高级 → C2 精通**（CEFR 欧洲语言共同参考框架，国际通用的语言能力标准；也可选「自动」不限定）。老师会按所选等级控制用词、句长、语速和纠错深度 |
| ✍️ **自定义语气** | 5 种内置风格不够？点「风格」旁的 ✎ 写下任意语气描述（如"像一个热情豪爽的东北大哥……"），保存即生效，会像内置风格一样出现在下拉里 |
| 📊 **结束并评分** | 点标题栏「结束并评分」，AI 按 **CEFR 标准**评估本次对话：CEFR 等级 + 综合分 + 语法 / 词汇 / 流利度 / 自然表达 / 交流互动 五项分数，外加母语「做得好的地方 / 可以提升的地方 / 下一步建议」（若选了难度，会对照目标等级判断是否达标） |
| 🏙 **9 个情景模拟 + 自定义情景** | 咖啡店点单、餐厅、酒店、机场、面试、问路、看病、购物、语音自由对话；还可以 **一句话让 AI 生成新情景**（带图标/开场白/角色设定） |
| 🌐 **每条回复可翻译** | 回复旁「🌐 翻译」下拉任选语言，译文直接显示在回复下方（Fix/Note 行会保留） |
| 💾 **对话自动保存** | 关掉程序再打开接着聊；按「我的语言 + AI 语言 + 情景」分别保存历史。只有点「清空对话」才会清除 |
| 🖥 **本地识别，隐私友好** | 语音识别在你自己电脑上跑；API Key 只存在本机 `config.json`，不会上传到任何第三方服务器 |
| 🎨 **好看的界面** | 自定义标题栏、浅色/深色主题、简体中文 / English 界面、流式回复、逐句语音（首句就开声，句间停顿可调 0.05–0.5s） |
| ⚡ **快** | 语音服务持久连接、HTTP keep-alive 复用、启动预连接预热；停止说话到老师开口通常 2–3 秒 |
| 🆓 **可完全免费** | 对话用 Ollama 本地模型（一键下载）、识别本地 Whisper、朗读微软语音 —— 一分钱不花也能练 |

### 语音自由对话

![语音自由对话](docs/screenshots/voice.png)

### 自定义语气

![自定义语气](docs/screenshots/tone.png)

### 设置

![设置](docs/screenshots/settings.png)

### 结束并评分（CEFR 口语评估）

![口语能力评估](docs/screenshots/eval.png)

## 🚀 下载安装

前往 [**Releases**](https://github.com/haierxion/english-speaking-practice/releases) 下载最新版，解压后双击 `ENSpeak.exe` 即可，**不需要安装 Python**。

| 安装包 | 大小 | 适合谁 |
|---|---|---|
| `ENSpeak-win64.zip` | ~743 MB | **有 NVIDIA 显卡**的电脑（内置 CUDA 库，Whisper 走 GPU 加速） |
| `ENSpeak-lite-win64.zip` | ~113 MB | **没有 N 卡 / 想下载快**的电脑（CPU 识别，所有电脑都能用） |

**首次使用：**

1. 解压 → 双击 `ENSpeak.exe`（首次会下载语音识别模型 `small`，约 460MB，已内置国内 hf-mirror 镜像）
2. 点左下角 **设置 → 对话引擎** → 选一个服务商 → 粘贴你的 API Key（[DeepSeek 获取地址](https://platform.deepseek.com/api_keys)，推荐、便宜）
3. 回到主界面，点麦克风（或按空格）说话 —— 或者直接打字发送

> 没有 API Key 也可以：设置里选 **Ollama 本地**，在面板里一键下载 `qwen2.5:3b` 等本地模型即可离线免费使用。

**系统要求**：Windows 10 / 11（Win11 自带 WebView2；Win10 一般也已装）、麦克风、网络（首次下载模型 + 使用云端 AI）

## 📱 手机版（Android，预览开发中）

手机版（Flutter 一套代码，Android + iOS）源码在 [`mobile/`](<mobile/README.md>)，与桌面版共用同一套内容
（10 家 AI / 5+自定义语气 / CEFR 难度 / 情景 / 纠错 / 评分 / 结束评分）。

- **6 种学习语言**：🇩🇪 德语 / 🇫🇷 法语 / 🇯🇵 日语 / 🇬🇧 英语 / 🇪🇸 西班牙语 / 🇷🇺 俄语 + **自定义语言**（下拉里「➕ 自定义学习语言…」任意添加，自选微软音色）
- 「我的语言」「母语」「翻译」可选：中文 + 6 种语言 + 自定义语言
- 切换学习语言后：**情景副标题、试试这样说开场白、识别语言、朗读音色、老师提示词** 全部跟着切换（我的语言选中文时保持中文 = 双语练习）
- 4 Tab（对话 / 情景 / 语音 / 设置）、**本地 Whisper 语音识别**（模型在设置里直链下载）、edge-tts 朗读（持久连接 + 首尾静音裁剪 + 流式逐句）、自定义情景、语音自由对话、结束并评分等
- 安装包见 [Releases](https://github.com/haierxion/english-speaking-practice/releases)（`ENSpeak-android-v0.1.0-multilang-arm64.apk`）；手机内置本地大模型（llama.cpp）等列入后续版本

```bash
cd mobile
flutter pub get
flutter build apk --release --target-platform android-arm64
```

## 🧑‍💻 从源码运行

需要 [Python 3.13](https://www.python.org/downloads/)：

```bash
git clone https://github.com/haierxion/english-speaking-practice.git
cd english-speaking-practice/desktop
run_desktop.bat        # 首次自动创建 .venv 并安装依赖
```

**自己打包成 exe**（需装好依赖后）：

```bash
build_exe.bat                       # 完整版 → dist\ENSpeak\ENSpeak.exe
set ENSPEAK_NO_CUDA=1 && build_exe.bat   # CPU 精简版
```

## 🎯 支持的 AI 服务商

在 **设置 → 对话引擎** 中切换，各家的 Key 分开保存、互不影响：

| 服务商 | 类型 | 默认模型 |
|---|---|---|
| 🐋 **DeepSeek**（推荐，国内直连） | 云端 | `deepseek-chat` / `deepseek-reasoner` |
| 🤖 **ChatGPT (OpenAI)** | 云端 | `gpt-4o-mini` 等 |
| 🧠 **Claude (Anthropic)** | 云端（原生 Messages API） | `claude-sonnet-5-6` 等 |
| ✨ **Gemini (Google)** | 云端 | `gemini-2.5-flash` 等 |
| 🟣 **通义千问**（国内直连） | 云端 | `qwen-turbo` / `qwen-plus` / `qwen-max` |
| 🌙 **Kimi (Moonshot)**（国内直连） | 云端 | `moonshot-v1-8k` 等 |
| 🟦 **智谱 GLM**（国内直连） | 云端 | `glm-4-flash` 等 |
| ⚡ **硅基流动**（国内直连） | 云端 | `deepseek-ai/DeepSeek-V3` 等 |
| 🦙 **Ollama 本地** | 本地免费 | `qwen2.5:3b` 等（界面内一键下载） |
| 🔧 **自定义接口** | 任意 OpenAI 兼容 API | 自己填 Base URL + 模型 |

> OpenAI / Claude / Gemini 官方接口在国内可能需要自备网络环境；国内直连推荐 DeepSeek、通义千问、Kimi、智谱、硅基流动。

## 🗣 语言 · 🎭 风格 · 🧩 情景

- **14 种语言**：英语、中文（普通话）、粤语、西班牙语、俄语、日语、韩语、法语、德语、阿拉伯语、葡萄牙语、意大利语、泰语、越南语
  - 每种语言内置多种微软神经音色（如英语 10 种、中文 5 种、粤语 3 种…），每个语种会记住你上次选的音色
- **5 种回答风格**：😎 日常口语 / 💼 专业正式 / 🌶️ 毒舌吐槽 / 😄 幽默活泼 / 🌸 温柔鼓励
  - 每种风格自动搭配推荐音色（如英语：日常=Aria、专业/毒舌=Guy、幽默=Andrew、温柔=Jenny；中文：日常/温柔=晓晓、专业=云扬、毒舌=云健、幽默=晓伊）
- **9 个系统情景** + 🎧 语音自由对话 + **自定义情景**（AI 一键生成，或手动填名称/图标/开场白/角色设定；支持编辑、删除）
- **母语设置**：设置 → 纠错解释 → 母语（默认中文）—— 老师纠正错误时，`Note:` 那行解释用你的母语写，避免"用正在学的语言解释错误看不懂"

## 💬 纠错长什么样

老师回复里出现错误时，会自动拆成三部分显示（朗读时也不会读中文解释）：

```
✓ 更正的表达
I went to the coffee shop yesterday and I bought a latte.
Nice, sounds like you're a regular! ...
💡 过去的事情要用过去式，"goed" 应改为 "went"，"buy" 应改为 "bought"。
```

- `Fix:` → 绿色的 **更正的表达**
- `Note:` → 💡 母语解释
- 在「语音自由对话」里，正常回复不显示文字，**但纠错会以文字显示在麦克风下方**

## ⚙️ 配置

所有设置保存在 `Windows 桌面版/config.json`（首次运行自动生成，**含 API Key，已在 `.gitignore` 中排除**），也可以在**设置**界面里改。
字段说明见 [`Windows 桌面版/README.md`](<Windows 桌面版/README.md>)，结构见 [`Windows 桌面版/config.example.json`](<Windows 桌面版/config.example.json>)。

## 🗺 Roadmap

**v1.0.0**
- ✅ 桌面端（pywebview + WebView2）、本地 Whisper 识别（GPU 自动/CPU 回退）、edge-tts 朗读
- ✅ 14 种语言、我的语言/AI 回答语言分开、5 种回答风格 + 推荐音色、母语解释
- ✅ 9 系统情景 + 语音自由对话 + 自定义情景（AI 生成）
- ✅ 10 家 AI 服务商、回复翻译、对话历史保存、中文/English 界面、浅色/深色主题
- ✅ 完整版 / CPU 精简版打包，桌面快捷方式

**v1.1.0（当前）**
- ✅ 自定义语气（内置 5 种风格之外）
- ✅ 口语难度选择（CEFR A1–C2）
- ✅ 结束对话 · 口语能力评分（CEFR 等级 + 五维评分 + 母语点评）
- ✅ 默认语速 15% / 句间停顿 0.10s；标题栏精简（语速、停顿统一在设置里调）

**v1.2（下一步）**
- 🎙 录音自动断句（说完停顿自动结束，不用再点一次）
- 📤 对话导出 / 导入（Markdown / JSON）
- ⭐ 生词本 / 错句收藏，支持复习
- 🖥 托盘最小化、开机自启、全局快捷键（如按住说话）
- 🔔 自定义提示音 / 录音音量可视化改进

**v1.3+**
- 🗣 发音评测（音素级打分、跟读对比）
- 📚 情景课程化：每日目标、分级难度、学习统计
- 🔊 更多语音引擎：OpenAI TTS / Azure 语音 / 本地离线 TTS
- 🦙 本地模型管理增强（更多推荐模型、下载队列、显存提示）
- 🧩 情景包导入/导出，社区分享

**远期**
- 🍎 macOS / Linux 打包
- 📱 移动端（Android / iOS）
- 👥 多用户 / 班级模式

> 有想要的功能？欢迎开 Issue 提需求 🙌

## ❓ FAQ

<details>
<summary><b>没有 NVIDIA 显卡能用吗？</b></summary>

可以。程序会自动用 CPU 识别（`设置 → 语音识别 → 识别设备` 可选 自动 / GPU / CPU）。没有 N 卡建议下载 `ENSpeak-lite-win64.zip` 精简版，体积小很多；首次加载 CPU 模型会比 GPU 慢几秒，之后正常。
</details>

<details>
<summary><b>要花钱吗？</b></summary>

软件免费开源。使用 DeepSeek 等云端 AI 需要你自己的 API Key（按量计费，日常练口语很少）。也可以选 **Ollama 本地** + 本地 Whisper 识别，完全免费离线。
</details>

<details>
<summary><b>我的 API Key 安全吗？</b></summary>

安全。Key 只保存在你电脑上的 `Windows 桌面版/config.json`，只由程序直接发给你选择的 AI 服务商；语音识别在本机完成；没有第三方服务器中转。
</details>

<details>
<summary><b>为什么有时候老师回复很慢？</b></summary>

瓶颈通常在 AI 服务商接口的响应速度（DeepSeek 正常 0.5–2 秒，偶发波动）。本地部分已经优化：Whisper 识别约 0.2 秒、语音合成每句 0.3–0.8 秒、持久连接预热，一般停止说话到听到声音约 2–3 秒。
</details>

<details>
<summary><b>没有声音 / 麦克风打不开？</b></summary>

检查 Windows 设置 → 隐私 → 麦克风是否允许应用访问；确认系统默认输入/输出设备正常。点右上角扬声器图标试听或用「朗读」按钮测试语音。
</details>

<details>
<summary><b>第一次启动卡在"正在加载 Whisper 模型"？</b></summary>

首次需要下载识别模型（`small` 约 460MB，走 hf-mirror 镜像）。网络慢时等待片刻即可；也可以在设置里先换更小的 `base` / `tiny` 模型。
</details>

## 🗂 项目结构

```
EN Speak/
├── README.md               本文件
├── LICENSE                 MIT 协议
├── .gitignore
├── docs/screenshots/       README 截图
├── 文档与计划书/           手机版 + 苹果版（iOS）开发计划书（.md 源文件 + .html 排版版）
├── Windows 桌面版/         桌面端全部内容
│   ├── app.py              后端：窗口 / 录音 / Whisper / 多服务商对话 / edge-tts / 存储
│   ├── ui/index.html       界面：单文件 CSS + HTML + JS
│   ├── assets/             图标（.ico/.png）、GPU 自检语音
│   ├── ENSpeak.spec        PyInstaller 打包配置
│   ├── run_desktop.bat     源码运行
│   ├── build_exe.bat       一键打包
│   ├── requirements.txt    Python 依赖
│   ├── README.md           桌面版详细文档
│   ├── config.example.json 配置模板
│   └── dist/               打包好的 ENSpeak.exe + 两个 zip
└── mobile/  Flutter 工程（一套代码两端）
    ├── lib/                Dart 源码（四个页面 + 服务层）
    ├── android/            Android 工程（含原生 MediaCodec 静音裁剪）
    ├── ios/                iOS 工程（Info.plist 权限、Swift 版静音裁剪 + 音频会话）
    ├── packages/edge_tts/  内置的 edge-tts 包（已打 Sec-MS-GEC v2 补丁）
    ├── assets/data/        与桌面版共用的常量 JSON
    ├── dist/               打包好的 APK
    └── README.md           手机版说明
```

## 🤝 贡献 / License

- 发现 bug 或有新想法 → [开 Issue](https://github.com/haierxion/english-speaking-practice/issues)；欢迎 PR 👏
- 本项目采用 [MIT License](LICENSE) 开源，可自由使用、修改、分发。

<div align="center">

**如果这个项目对你有帮助，点一个 ⭐ Star 支持一下吧！**

</div>
