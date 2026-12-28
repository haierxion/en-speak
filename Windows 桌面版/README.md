# EN Speak · 多语种口语陪练（桌面版）

Windows 桌面图形界面（支持 14 种语言练习）：**麦克风 → 本地 faster-whisper 语音识别 → 多种 AI 对话 → Microsoft edge-tts 朗读**。
界面使用 pywebview（Windows 11 自带 WebView2 内核）+ HTML/CSS 实现，支持浅色 / 深色主题。

## 快速开始

双击 `run_desktop.bat` 即可。

- 首次运行（本目录没有 `.venv` 时）会自动创建虚拟环境并安装依赖（约 2–5 分钟）。
- 首次使用某个 Whisper 模型会自动下载（`small` 约 460MB，走 hf-mirror 国内镜像）。
- 有 NVIDIA 显卡时自动启用 GPU 加速，没有则自动退回 CPU。
- 首次运行没有 `config.json` 时使用默认配置：在「设置 → 对话引擎」里填 DeepSeek Key（或选 Ollama 本地）即可。

## 支持的 AI 服务商

设置 → 对话引擎 里可以选择，**各家的 API Key 分开保存**，切换服务商不会丢：

| 服务商 | 类型 | 默认模型 | 备注 |
|---|---|---|---|
| DeepSeek | 云端 | `deepseek-chat` | 推荐：便宜、快、中文好 |
| ChatGPT (OpenAI) | 云端 | `gpt-4o-mini` | 官方 API，国内直连需自备网络环境 |
| Claude (Anthropic) | 云端（原生 Messages API） | `claude-sonnet-5-6` | 官方 API，国内直连需自备网络环境 |
| Gemini (Google) | 云端 | `gemini-2.5-flash` | 走 OpenAI 兼容端点，国内需自备网络环境 |
| 通义千问 | 云端 | `qwen-turbo` | 阿里云百炼，国内直连 |
| Kimi (Moonshot) | 云端 | `moonshot-v1-8k` | 月之暗面，国内直连 |
| 智谱 GLM | 云端 | `glm-4-flash` | 智谱开放平台，国内直连 |
| 硅基流动 | 云端 | `deepseek-ai/DeepSeek-V3` | SiliconFlow，国内直连 |
| Ollama 本地 | 本地 | `qwen2.5:3b` | 免费离线；**界面里可直接检测 Ollama、一键下载模型** |
| 自定义接口 | 云端 | 自己填 | 任意 OpenAI 兼容 API（填 Base URL + 模型 + Key） |

- 模型输入框支持下拉选择，也可以直接输入任意模型名。
- 每个云端服务商旁边都有「去获取 API Key ↗」链接，点了会打开浏览器跳到官网。

### Ollama 本地模型（免 Key）

1. 设置 → 对话引擎 → 点「Ollama 本地」。
2. 没装 Ollama：面板会提示，点「下载安装 Ollama」打开官网下载页（Windows 一键安装包装好会自动在后台运行）。
3. 装好后点「重新检测」，面板会显示 **Ollama 已连接** 和已安装的模型列表。
4. 在「模型名称」里选/填一个模型（推荐 `qwen2.5:3b`），点 **⬇ 下载该模型**，带进度条，下载完即可直接对话。

## 功能

- **14 种语言，且「我的语言」和「AI 回答语言」分开设**（侧栏顶部两个下拉框）：
  - 👤 **我说**（我的语言）= 语音识别 / 「试试这样说」例句 / 提示文案；
  - 🤖 **AI 回答**（AI 回答语言）= 老师回复 / 朗读音色（各语种多种微软发音人）/ 情景名称翻译；
  - 支持同语练习（我说英语 AI 答英语）也支持双语练习（我说中文 AI 答英语 / 我说中文 AI 答俄语 等）
  - 支持语言：英语 / 中文（普通话）/ 粤语 / 西班牙语 / 俄语 / 日语 / 韩语 / 法语 / 德语 / 阿拉伯语 / 葡萄牙语 / 意大利语 / 泰语 / 越南语
- **母语（纠错解释语言）**：设置 → 纠错解释 → 母语。老师纠正你的错误时，「更正的表达」下面那行 Note 解释用母语写（默认中文，可选 14 种语言），不会出现"用正在学的语言解释错误看不懂"的问题
- **回答风格**（侧栏「🎭 风格」下拉）：日常口语（自然、带常见俚语/缩略）、专业正式、毒舌吐槽、幽默活泼、温柔鼓励 —— 决定老师的语气和用词；**每种风格自带推荐音色**（按当前 AI 回答语言选，如英语：日常=Aria、专业/毒舌=Guy、幽默=Andrew、温柔=Jenny；中文：日常/温柔=晓晓、专业=云扬、毒舌=云健、幽默=晓伊），切换风格时自动换成推荐音色并提示
- **自定义语气**：「风格」行右侧的 ✎ 按钮（或在下拉里选「✍️ 自定义语气…」）——填写语气名称 + 语气描述（任意文字），保存后立即生效并出现在风格下拉中；音色不会自动切换（可在「设置 → 老师的声音」里挑一个匹配的音色）。配置存于 `custom_style`
- **口语难度（CEFR）**（侧栏「📶 难度」下拉）：`auto` 自动（不限定）或 **A1 入门 / A2 初级 / B1 中级 / B2 中高级 / C1 高级 / C2 精通**（欧洲语言共同参考框架）。所选等级会写进系统提示词，老师据此控制词汇、句子长度、提问方式与纠错深度。配置存于 `level`
- **结束并评分**：标题栏「📊 结束并评分」按钮 → 按 CEFR 标准评估本局对话，返回 CEFR 等级、综合分（0–100）、五项维度分（语法 grammar / 词汇 vocabulary / 流利度 fluency / 自然表达 naturalness / 交流互动 interaction）以及母语写的总评、优点、待提升点、下一步建议（选了目标等级时会对照判断是否达标）；后端接口 `evaluate_conversation`，复用当前 AI 服务商
- **9 个系统情景**：自由对话 + 咖啡店点单 / 餐厅点餐 / 酒店入住 / 机场值机 / 求职面试 / 问路指路 / 看病就诊 / 购物买衣
- **自定义情景**：侧栏「＋ 新建自定义情景」——输入一句想法（如“去银行开户”）点「✨ 生成」，AI 自动按内置情景格式生成名称、英文名、emoji 图标、介绍、开场白和角色设定；也可手动填写。支持编辑、删除（悬停情景右侧图标）；自定义情景保存在 config.json 的 `custom_scenarios`
- **语音对话**：点击麦克风（或按空格）开始录音，再点一次结束；说话时显示声波动画与计时
- **也可以打字**：底部输入框输入英文，按 Enter 发送
- **智能纠错**：语法/用词有误时，回复里会单独高亮「更正的表达」+ 一行中文解释
- **流式回复 + 逐句朗读**：AI 返回的同时按句合成语音；每句首尾静音自动裁掉，句间停顿由播放端统一控制（默认 0.16 秒，可在右上角 / 设置里调），不再受微软引擎默认长停顿影响
- **右上角快捷控制**：语速滑块（-20% ~ +30%）、句间停顿滑块（0.05s ~ 0.5s），拖动即时生效并自动保存
- **界面语言**：设置 → 外观 → 界面语言，可切换 简体中文 / English 两套界面（保存后立即生效）；英文界面下侧栏情景的小字显示英文简介，不出现中文
- **首句秒出声**：语音合成走持久 WebSocket 连接（启动时预连接 + 预热），省掉每句 0.6~1.5s 的握手时间；首句语音约 1 秒内开始播报
- **9 种微软神经语音**（Aria / Jenny / Emma / Guy / Brian / Davis / Sonia / Ryan / Natasha），语速可调（-20% ~ +30%）
- **每条回复可单独重播 / 复制**
- **回复翻译**：每条老师回复旁的「🌐 翻译」下拉框可任选一种语言，译文显示在回复下方（点 ✕ 收起；相同文本+语言会缓存译文）
- **语音自由对话**（侧栏系统情景里的 🎧「语音自由对话」）：纯语音对讲情景——不显示文字和输入框，屏幕上只留大麦克风 + 声波 + 状态；点麦克风（或空格）说话，老师语音回应。历史独立保存，不影响「自由对话」和其他情景；回复里的纠错（更正的表达 + 中文解释）直接以文字显示在语音舞台下方（无卡片/边框）；右侧有「我说过的话」文字历史（无边框底块、可滚动、被裁切边缘渐隐、最新一条加粗）
- **对话记忆 + 历史保存**：多轮上下文；对话自动保存到 `chat_history.json`，**关掉程序重新打开还能接着聊**（按「我的语言 + AI 语言 + 情景」分别保存，切换会切到对应历史对话）；只有点右上角「清空对话」才会清除当前对话的历史
- **设置项**：AI 服务商 / API Key / 模型、Ollama 检测与下载、音色、语速、自动朗读、Whisper 模型大小、主题

## 快捷键

| 按键 | 作用 |
|---|---|
| `空格` | 开始 / 结束录音（不在输入框内时） |
| `Enter` | 发送输入框里的英文 |
| `Esc` | 停止朗读 / 关闭设置弹窗 |

## 配置文件

所有设置保存在 `desktop/config.json`（**不会提交到 git**，结构见 `config.example.json`）。

| 字段 | 说明 |
|---|---|
| `provider` | 当前服务商 id：`deepseek` / `openai` / `anthropic` / `gemini` / `qwen` / `moonshot` / `zhipu` / `siliconflow` / `ollama` / `custom` |
| `api_keys` | `{服务商id: API Key}`，各家 Key 分开存 |
| `provider_models` | `{服务商id: 模型名}` |
| `custom_base_url` | 「自定义接口」的 Base URL |
| `ollama_url` / `ollama_model` | 本地 Ollama 地址（默认 `http://127.0.0.1:11434`）和模型名 |
| `whisper_size` | `tiny` / `base` / `small`（默认）/ `medium` |
| `whisper_device` | 识别设备：`auto`（有 N 卡用 GPU，否则 CPU）/ `cuda` / `cpu` |
| `language` | **AI 回答语言**（回复/朗读/情景名）：`en` / `zh` / `yue` / `es` / `ru` / `ja` / `ko` / `fr` / `de` / `ar` / `pt` / `it` / `th` / `vi` |
| `user_lang` | **我的语言**（语音识别/例句/提示），取值同上 |
| `voice` | 朗读音色，如 `en-US-AriaNeural`（需属于当前语言） |
| `voice_by_lang` | 各语言上次选的音色（自动记录/恢复） |
| `opener_i18n` | 非英语下「试试这样说」例句的翻译缓存 |
| `rate` | 语速百分比，-20 ~ 30，默认 `15` |
| `sentence_gap` | 句间停顿（秒），0.05 ~ 0.6，默认 `0.16` |
| `autoplay` | 是否自动朗读老师回复 |
| `theme` | `light` / `dark` |
| `ui_lang` | 界面语言：`zh`（简体中文）/ `en`（English） |
| `scenario` | 上次选中的情景 id（`0` = 自由对话） |

## 目录结构

```
desktop/
├── app.py              主程序：窗口、录音、Whisper、多服务商对话、Ollama 管理、TTS
├── ui/
│   └── index.html      界面（单文件，内联 CSS/JS，无外部依赖）
├── run_desktop.bat     Windows 启动脚本
├── requirements.txt    依赖清单
├── config.example.json 配置示例（不含 Key）
├── config.json         本机配置（自动生成，含 Key，勿提交）
├── chat_history.json   对话历史（自动生成，含聊天内容，勿提交）
├── assets/icon.ico     应用图标（exe / 快捷方式 / 窗口）
├── ENSpeak.spec        PyInstaller 打包配置（INCLUDE_CUDA 开关控制是否打包 GPU 库）
├── build_exe.bat       一键打包脚本（生成 dist/ENSpeak/）
└── dist/ENSpeak/       打包产物（运行 build_exe.bat 后生成，ENSpeak.exe 为入口）
```

## 打包成独立程序（免 Python 环境）

想把程序发给别人，或者不装 Python 也能用：

1. 双击 `build_exe.bat`（首次会自动装 PyInstaller），约 1–2 分钟。
2. 产物：`dist\ENSpeak\ENSpeak.exe`。整个 `dist\ENSpeak` 文件夹就是绿色版，拷走即可运行。
   - 界面依赖系统自带的 WebView2（Win11 自带；Win10 通常也已安装）。
   - 首次使用某个 Whisper 模型会自动下载到用户目录（`small` 约 460MB，走 hf-mirror 镜像）。
   - `config.json` 放在 exe 同目录（便携配置），首次运行自动生成。
3. 体积说明：默认把 NVIDIA CUDA 运行库（~900MB）打进包，有 N 卡时 Whisper 自动走 GPU；
   没有 N 卡可把 `ENSpeak.spec` 里的 `INCLUDE_CUDA = True` 改成 `False` 重新打包，
   整个文件夹约 300MB（CPU 识别）。
4. 桌面快捷方式：右键 `ENSpeak.exe` → 发送到 → 桌面快捷方式。
5. ⚠ 分发时**不要带上** `config.json`（里面存着你的 API Key）；`config.example.json` 可以带。

## 常见问题

- **没有声音 / 点麦克风报错**：检查系统是否允许应用访问麦克风（Windows 设置 → 隐私 → 麦克风）。
- **想换识别模型**：设置 → 语音识别 → Whisper 模型；改完会自动重新加载（换模型首次会下载）。
- **没有 N 卡 / GPU**：自动退回 CPU 识别（int8），无需任何设置；首次加载 CPU 模型时界面显示「Whisper · 加载中」，稍等即可。
  - 设置 → 语音识别 →「识别设备」可选：`自动`（有 N 卡用 GPU，否则 CPU）/ `GPU` / `CPU`（强制 CPU）。
  - 没检测到可用 NVIDIA 显卡时会弹提示并建议在设置里换更小的 Whisper 模型（`tiny` / `base` / `small`）。
  - 给没有 N 卡的电脑分发时，可用 CPU 精简包（`ENSpeak-lite-win64.zip`，不含 CUDA 库，小很多）；重新打包方法：设环境变量 `ENSPEAK_NO_CUDA=1` 后再运行 `build_exe.bat`（或改 `ENSpeak.spec` 里 `INCLUDE_CUDA`）。
- **DeepSeek 报 401 / 402**：Key 无效或余额不足，到 platform.deepseek.com 检查。
- **Ollama 显示「未检测到服务」**：确认已安装并运行 Ollama（命令行执行 `ollama -v` 能看到版本）；Windows 上 ollama 默认随系统启动。
- **Ollama 本地模型回复慢**：本地模型速度和显卡有关；`qwen2.5:3b` 这类小模型在普通电脑上可用，想要更高质量建议用云端 API。
- **国内用不了 OpenAI / Claude / Gemini**：官方 API 需要自备网络环境；国内直连推荐 DeepSeek / 通义千问 / Kimi / 智谱 / 硅基流动。
