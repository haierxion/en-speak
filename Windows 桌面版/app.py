#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
EN Speak · 多语种口语陪练（桌面版）

流程：麦克风 → faster-whisper 本地识别 → DeepSeek / Ollama 对话 → Microsoft edge-tts 朗读
界面：pywebview（Windows 11 自带 WebView2 内核）+ ui/index.html
"""

import asyncio
import base64
import json
import os
import queue
import re
import sys
import threading
import time

FROZEN = getattr(sys, "frozen", False)   # PyInstaller 打包后为 True
if FROZEN:
    # 打包后：资源（ui/、nvidia 库等）在 PyInstaller 的解包目录；config.json 放在 exe 同目录（便携）
    BASE_DIR = os.path.dirname(sys.executable)
    RES_DIR = getattr(sys, "_MEIPASS", BASE_DIR)
else:
    BASE_DIR = os.path.dirname(os.path.abspath(__file__))
    RES_DIR = BASE_DIR
CONFIG_PATH = os.path.join(BASE_DIR, "config.json")
HISTORY_PATH = os.path.join(BASE_DIR, "chat_history.json")   # 对话历史（按「语种:情景」分线程保存）
MAX_STORED = 200                                             # 每个对话线程最多保留的消息条数
UI_PATH = os.path.join(RES_DIR, "ui", "index.html")
ICON_PATH = os.path.join(RES_DIR, "assets", "icon.ico")

SAMPLE_RATE = 16000
MAX_HISTORY = 20   # 发给模型的历史条数（约 10 轮）

# ---------------- 情景库 ----------------
SCENARIOS = [
    {
        "id": "0", "name": "自由对话", "en": "Free Talk", "icon": "💬",
        "tint": "rgba(99,102,241,.14)",
        "desc": "想聊什么都可以，老师会顺着你的话题聊下去。",
        "opener": "Hi! I'd like to practice speaking English with you.",
        "role": "",
    },
    {
        "id": "v", "name": "语音自由对话", "en": "Voice Free Talk", "icon": "🎧",
        "tint": "rgba(20,184,166,.15)",
        "desc": "纯语音对讲：不显示文字，按麦克风直接和老师聊（自由话题）。",
        "opener": "Hi! I'd like to practice speaking English with you.",
        "role": "",
        "voice_only": True,
    },
    {
        "id": "1", "name": "咖啡店点单", "en": "Coffee Shop", "icon": "☕",
        "tint": "rgba(245,158,11,.16)",
        "desc": "你扮演顾客，老师扮演咖啡师。练习点单、选杯型、加奶。",
        "opener": "Hi, can I get a large iced latte, please?",
        "role": "You are a friendly barista at a coffee shop. The learner is a customer ordering a drink. Ask about size, hot or iced, milk, and take the order naturally.",
    },
    {
        "id": "2", "name": "餐厅点餐", "en": "Restaurant", "icon": "🍽️",
        "tint": "rgba(239,68,68,.13)",
        "desc": "你扮演顾客，老师扮演服务员。练习点餐、问推荐、买单。",
        "opener": "Hello, could I see the menu, please?",
        "role": "You are a waiter at a restaurant. The learner is a customer. Greet them, take their order, ask about drinks, sides, and any allergies.",
    },
    {
        "id": "3", "name": "酒店入住", "en": "Hotel Check-in", "icon": "🏨",
        "tint": "rgba(14,165,233,.14)",
        "desc": "你扮演住客，老师扮演前台。练习办理入住、问早餐和 WiFi。",
        "opener": "Hi, I have a reservation under the name Li.",
        "role": "You are a hotel receptionist. The learner is checking in. Ask for their name, booking, length of stay, and explain breakfast and WiFi.",
    },
    {
        "id": "4", "name": "机场值机", "en": "Airport Check-in", "icon": "✈️",
        "tint": "rgba(59,130,246,.14)",
        "desc": "你扮演旅客，老师扮演值机柜台。练习托运行李、选座位。",
        "opener": "Hello, I'm checking in for my flight to London.",
        "role": "You are an airline check-in agent. The learner is checking in for a flight. Ask for passport, destination, luggage, and seat preference.",
    },
    {
        "id": "5", "name": "求职面试", "en": "Job Interview", "icon": "💼",
        "tint": "rgba(139,92,246,.15)",
        "desc": "你扮演求职者，老师扮演面试官。练习自我介绍和问答。",
        "opener": "Thank you for having me. I'm here for the IT position.",
        "role": "You are a hiring manager interviewing the learner for an IT job. Ask about self-introduction, strengths, weaknesses, and why they want the job. Push back a little to be realistic.",
    },
    {
        "id": "6", "name": "问路指路", "en": "Asking Directions", "icon": "🗺️",
        "tint": "rgba(16,185,129,.14)",
        "desc": "你扮演游客，老师扮演路人。练习问路、听懂方向。",
        "opener": "Excuse me, could you tell me how to get to the train station?",
        "role": "You are a friendly local on the street. The learner is a tourist asking for directions. Give clear directions and ask if they need more help.",
    },
    {
        "id": "7", "name": "看病就诊", "en": "Doctor Visit", "icon": "🩺",
        "tint": "rgba(236,72,153,.13)",
        "desc": "你扮演病人，老师扮演医生。练习描述症状、听懂医嘱。",
        "opener": "Hello doctor, I've had a headache for two days.",
        "role": "You are a doctor. The learner is a patient describing symptoms. Ask about the symptoms, how long they last, and give simple advice.",
    },
    {
        "id": "8", "name": "购物买衣", "en": "Clothes Shopping", "icon": "🛍️",
        "tint": "rgba(217,70,239,.13)",
        "desc": "你扮演顾客，老师扮演店员。练习问尺码、颜色和价格。",
        "opener": "Hi, I'm looking for a jacket. Do you have this in medium?",
        "role": "You are a shop assistant. The learner is buying clothes. Recommend items, discuss sizes, colors, and prices.",
    },
]

_SCENARIO_DESC_EN = {
    "0": "Chat about anything — your tutor follows your lead.",
    "v": "Voice-only free talk: no text on screen — just tap the mic and chat about anything.",
    "1": "You are the customer, the tutor is the barista. Order a drink, pick size, milk and ice.",
    "2": "You are the customer, the tutor is the waiter. Order food, ask for tips and pay the bill.",
    "3": "You are the guest, the tutor is the receptionist. Check in and ask about breakfast and WiFi.",
    "4": "You are the traveler, the tutor is the check-in agent. Check bags and pick a seat.",
    "5": "You are the candidate, the tutor is the hiring manager. Introduce yourself and answer interview questions.",
    "6": "You are the tourist, the tutor is a local. Ask for directions and follow them.",
    "7": "You are the patient, the tutor is the doctor. Describe your symptoms and get simple advice.",
    "8": "You are the customer, the tutor is the shop assistant. Ask about sizes, colors and prices.",
}
for _sc in SCENARIOS:
    _sc["desc_en"] = _SCENARIO_DESC_EN.get(_sc["id"], _sc["desc"])


# ---------------- 练习语言（识别语言 / 朗读音色 / 提示词用词） ----------------
# whisper: faster-whisper 语言代码；cjk: 目标语言本身用汉字（用于判断「中文解释行」不适用）
# fix_tts: 朗读时把 "Fix:" 换成目标语言的说法
LANGUAGES = [
    {
        "id": "en", "name": "英语", "native": "English", "say": "英语", "whisper": "en", "cjk": False,
        "default_voice": "en-US-AriaNeural", "fix_tts": "Correction.",
        "voices": [
            {"id": "en-US-AriaNeural", "name": "Aria", "tag": "美音 · 女 · 自然（推荐）"},
            {"id": "en-US-JennyNeural", "name": "Jenny", "tag": "美音 · 女 · 亲切"},
            {"id": "en-US-EmmaNeural", "name": "Emma", "tag": "美音 · 女 · 清晰"},
            {"id": "en-US-AvaNeural", "name": "Ava", "tag": "美音 · 女 · 活力"},
            {"id": "en-US-GuyNeural", "name": "Guy", "tag": "美音 · 男 · 沉稳"},
            {"id": "en-US-BrianNeural", "name": "Brian", "tag": "美音 · 男 · 自然"},
            {"id": "en-US-AndrewNeural", "name": "Andrew", "tag": "美音 · 男 · 阳光"},
            {"id": "en-GB-HollieNeural", "name": "Hollie", "tag": "英音 · 女"},
            {"id": "en-GB-OliverNeural", "name": "Oliver", "tag": "英音 · 男"},
            {"id": "en-AU-NatashaNeural", "name": "Natasha", "tag": "澳音 · 女"},
        ],
    },
    {
        "id": "zh", "name": "中文（普通话）", "native": "中文", "say": "中文", "whisper": "zh", "cjk": True,
        "default_voice": "zh-CN-XiaoxiaoNeural", "fix_tts": "更正。",
        "voices": [
            {"id": "zh-CN-XiaoxiaoNeural", "name": "晓晓", "tag": "女 · 自然（推荐）"},
            {"id": "zh-CN-XiaoyiNeural", "name": "晓伊", "tag": "女 · 活泼"},
            {"id": "zh-CN-YunxiNeural", "name": "云希", "tag": "男 · 阳光"},
            {"id": "zh-CN-YunyangNeural", "name": "云扬", "tag": "男 · 播音腔"},
            {"id": "zh-CN-YunjianNeural", "name": "云健", "tag": "男 · 浑厚"},
        ],
    },
    {
        "id": "yue", "name": "粤语", "native": "粵語（廣東話）", "say": "粤语", "whisper": "yue", "cjk": True,
        "default_voice": "zh-HK-HiuGaaiNeural", "fix_tts": "更正。",
        "voices": [
            {"id": "zh-HK-HiuGaaiNeural", "name": "HiuGaai", "tag": "港式粤语 · 女 · 自然（推荐）"},
            {"id": "zh-HK-HiuMaanNeural", "name": "HiuMaan", "tag": "港式粤语 · 女 · 亲切"},
            {"id": "zh-HK-WanLungNeural", "name": "WanLung", "tag": "港式粤语 · 男"},
        ],
    },
    {
        "id": "es", "name": "西班牙语", "native": "Español", "say": "西班牙语", "whisper": "es", "cjk": False,
        "default_voice": "es-ES-ElviraNeural", "fix_tts": "Corrección.",
        "voices": [
            {"id": "es-ES-ElviraNeural", "name": "Elvira", "tag": "西班牙 · 女（推荐）"},
            {"id": "es-ES-AlvaroNeural", "name": "Álvaro", "tag": "西班牙 · 男"},
            {"id": "es-ES-XimenaNeural", "name": "Ximena", "tag": "西班牙 · 女"},
            {"id": "es-MX-DaliaNeural", "name": "Dalia", "tag": "墨西哥 · 女"},
            {"id": "es-MX-JorgeNeural", "name": "Jorge", "tag": "墨西哥 · 男"},
        ],
    },
    {
        "id": "ru", "name": "俄语", "native": "Русский", "say": "俄语", "whisper": "ru", "cjk": False,
        "default_voice": "ru-RU-SvetlanaNeural", "fix_tts": "Исправление.",
        "voices": [
            {"id": "ru-RU-SvetlanaNeural", "name": "Svetlana", "tag": "女（推荐）"},
            {"id": "ru-RU-DmitryNeural", "name": "Dmitry", "tag": "男"},
        ],
    },
    {
        "id": "ja", "name": "日语", "native": "日本語", "say": "日语", "whisper": "ja", "cjk": True,
        "default_voice": "ja-JP-NanamiNeural", "fix_tts": "正しくは。",
        "voices": [
            {"id": "ja-JP-NanamiNeural", "name": "Nanami", "tag": "女（推荐）"},
            {"id": "ja-JP-KeitaNeural", "name": "Keita", "tag": "男"},
        ],
    },
    {
        "id": "ko", "name": "韩语", "native": "한국어", "say": "韩语", "whisper": "ko", "cjk": False,
        "default_voice": "ko-KR-SunHiNeural", "fix_tts": "정정.",
        "voices": [
            {"id": "ko-KR-SunHiNeural", "name": "SunHi", "tag": "女（推荐）"},
            {"id": "ko-KR-InJoonNeural", "name": "InJoon", "tag": "男"},
            {"id": "ko-KR-HyunsuMultilingualNeural", "name": "Hyunsu", "tag": "男 · 多语"},
        ],
    },
    {
        "id": "fr", "name": "法语", "native": "Français", "say": "法语", "whisper": "fr", "cjk": False,
        "default_voice": "fr-FR-YvetteNeural", "fix_tts": "Correction.",
        "voices": [
            {"id": "fr-FR-YvetteNeural", "name": "Yvette", "tag": "女（推荐）"},
            {"id": "fr-FR-YvesNeural", "name": "Yves", "tag": "男"},
        ],
    },
    {
        "id": "de", "name": "德语", "native": "Deutsch", "say": "德语", "whisper": "de", "cjk": False,
        "default_voice": "de-DE-TanjaNeural", "fix_tts": "Korrektur.",
        "voices": [
            {"id": "de-DE-TanjaNeural", "name": "Tanja", "tag": "女（推荐）"},
            {"id": "de-DE-ChristophNeural", "name": "Christoph", "tag": "男"},
        ],
    },
    {
        "id": "ar", "name": "阿拉伯语", "native": "العربية", "say": "阿拉伯语", "whisper": "ar", "cjk": False,
        "default_voice": "ar-SA-ZariyahNeural", "fix_tts": "تصحيح.",
        "voices": [
            {"id": "ar-SA-ZariyahNeural", "name": "Zariyah", "tag": "沙特 · 女（推荐）"},
            {"id": "ar-SA-HamedNeural", "name": "Hamed", "tag": "沙特 · 男"},
            {"id": "ar-EG-SalmaNeural", "name": "Salma", "tag": "埃及 · 女"},
            {"id": "ar-EG-ShakirNeural", "name": "Shakir", "tag": "埃及 · 男"},
        ],
    },
    {
        "id": "pt", "name": "葡萄牙语", "native": "Português", "say": "葡萄牙语", "whisper": "pt", "cjk": False,
        "default_voice": "pt-BR-FranciscaNeural", "fix_tts": "Correção.",
        "voices": [
            {"id": "pt-BR-FranciscaNeural", "name": "Francisca", "tag": "巴西 · 女（推荐）"},
            {"id": "pt-BR-AntonioNeural", "name": "Antonio", "tag": "巴西 · 男"},
            {"id": "pt-PT-RaquelNeural", "name": "Raquel", "tag": "葡萄牙 · 女"},
            {"id": "pt-PT-DuarteNeural", "name": "Duarte", "tag": "葡萄牙 · 男"},
        ],
    },
    {
        "id": "it", "name": "意大利语", "native": "Italiano", "say": "意大利语", "whisper": "it", "cjk": False,
        "default_voice": "it-IT-IsabellaNeural", "fix_tts": "Correzione.",
        "voices": [
            {"id": "it-IT-IsabellaNeural", "name": "Isabella", "tag": "女（推荐）"},
            {"id": "it-IT-DiegoNeural", "name": "Diego", "tag": "男"},
        ],
    },
    {
        "id": "th", "name": "泰语", "native": "ไทย", "say": "泰语", "whisper": "th", "cjk": False,
        "default_voice": "th-TH-PremwadeeNeural", "fix_tts": "แก้ไข",
        "voices": [
            {"id": "th-TH-PremwadeeNeural", "name": "Premwadee", "tag": "女（推荐）"},
            {"id": "th-TH-NiwatNeural", "name": "Niwat", "tag": "男"},
        ],
    },
    {
        "id": "vi", "name": "越南语", "native": "Tiếng Việt", "say": "越南语", "whisper": "vi", "cjk": False,
        "default_voice": "vi-VN-HoaiMyNeural", "fix_tts": "Sửa lại.",
        "voices": [
            {"id": "vi-VN-HoaiMyNeural", "name": "HoaiMy", "tag": "女（推荐）"},
            {"id": "vi-VN-NamMinhNeural", "name": "NamMinh", "tag": "男"},
        ],
    },
]

LANGUAGE_MAP = {l["id"]: l for l in LANGUAGES}
# 兼容旧引用：英语的音色列表
VOICES = LANGUAGES[0]["voices"]


def get_language(lang_id):
    return LANGUAGE_MAP.get(str(lang_id or "en"), LANGUAGE_MAP["en"])


def lang_voices(lang_id):
    return get_language(lang_id)["voices"]


# ---------------- 回答风格（决定老师的语气/用词，并各自带推荐音色） ----------------
STYLES = [
    {
        "id": "casual", "name": "日常口语", "en": "Casual", "icon": "😎",
        "desc": "像母语朋友聊天一样自然，会用常见俚语、缩略和口头禅",
        "desc_en": "Natural everyday chat with common slang, contractions and idioms",
        "prompt": "Speak like a native speaker chatting with a friend: relaxed, natural and lively. Use common contractions (I'd, you're, gonna, wanna), everyday slang and idioms where they fit naturally, and react like a real person would. Avoid stiff, textbook or official phrasing.",
        "kw": ["自然", "亲切"],
    },
    {
        "id": "professional", "name": "专业正式", "en": "Professional", "icon": "💼",
        "desc": "用词精准、表达得体，适合职场、商务、正式场合",
        "desc_en": "Polished, precise, well-structured language for work and formal situations",
        "prompt": "Use polished, professional and precise language suitable for the workplace or formal situations: clear structure, accurate vocabulary, no slang. Still be warm and helpful.",
        "kw": ["播音", "沉稳"],
    },
    {
        "id": "roast", "name": "毒舌吐槽", "en": "Sassy Roast", "icon": "🌶️",
        "desc": "嘴贫、爱吐槽、带点讽刺的损友风格，好玩但不过分",
        "desc_en": "Witty, cheeky, sarcastic banter like a teasing friend — fun, never mean",
        "prompt": "Be witty, cheeky and a little sarcastic — like a sharp-tongued friend who playfully roasts the learner and throws in funny comebacks. Keep it light-hearted and never genuinely mean or offensive; you still answer them and give corrections as usual.",
        "kw": ["浑厚", "低沉", "沉稳", "男"],
    },
    {
        "id": "humor", "name": "幽默活泼", "en": "Playful", "icon": "😄",
        "desc": "风趣幽默、爱开玩笑，气氛轻松活泼",
        "desc_en": "Funny, upbeat and playful — keeps the conversation light",
        "prompt": "Be funny, upbeat and playful: sprinkle in light jokes, silly comparisons and cheerful energy while still answering naturally and correcting mistakes.",
        "kw": ["活泼", "阳光", "活力", "清晰"],
    },
    {
        "id": "gentle", "name": "温柔鼓励", "en": "Warm & Encouraging", "icon": "🌸",
        "desc": "耐心、温柔、多鼓励，适合零基础或容易紧张的人",
        "desc_en": "Patient, gentle and encouraging — great for beginners",
        "prompt": "Be patient, gentle and encouraging: warm tone, lots of positive reinforcement, kind and simple explanations, never harsh.",
        "kw": ["亲切", "自然"],
    },
]
STYLE_MAP = {st["id"]: st for st in STYLES}

# ---------------- 口语难度：CEFR 欧洲语言共同参考框架（国际通用的语言能力分级 A1–C2） ----------------
LEVELS = [
    {"id": "auto", "name": "自动（不限定）", "en": "Auto", "icon": "🪄", "code": "",
     "desc": "不限定难度，老师按你的水平自然发挥", "desc_en": "No limit — the tutor adapts to you naturally", "prompt": ""},
    {"id": "A1", "name": "A1 入门", "en": "A1 Beginner", "icon": "🌱", "code": "A1",
     "desc": "能听懂/说出简单单词和短句：打招呼、自我介绍、点单",
     "desc_en": "Simple words and short phrases: greetings, introductions, ordering",
     "prompt": "CEFR level A1 (Beginner). Use only very common words and very short, simple sentences (present simple, basic questions). Speak slowly and clearly, repeat key words, ask one simple question at a time, and praise every effort. Focus corrections only on the most basic mistakes."},
    {"id": "A2", "name": "A2 初级", "en": "A2 Elementary", "icon": "🌿", "code": "A2",
     "desc": "能应付日常简单交流：购物、出行、日常作息",
     "desc_en": "Simple everyday exchanges: shopping, travel, daily routines",
     "prompt": "CEFR level A2 (Elementary). Use simple everyday vocabulary and short sentences about familiar topics (daily routine, shopping, travel, family). Use basic tenses (present, past, future) and clear questions. Speak at a moderate, clear pace; correct the main grammar and word-choice mistakes."},
    {"id": "B1", "name": "B1 中级", "en": "B1 Intermediate", "icon": "🍀", "code": "B1",
     "desc": "能就熟悉话题表达观点、描述经历，日常对话较自如",
     "desc_en": "Express opinions and describe experiences on familiar topics",
     "prompt": "CEFR level B1 (Intermediate). Use clear standard language about familiar topics (work, study, leisure, travel). Normal speaking pace, medium-length sentences, common connectors. Encourage the learner to give reasons and opinions; correct noticeable grammar and vocabulary mistakes."},
    {"id": "B2", "name": "B2 中高级", "en": "B2 Upper-Intermediate", "icon": "🌳", "code": "B2",
     "desc": "能流畅交流、参与讨论，理解较复杂的表达",
     "desc_en": "Fluent discussion of most topics, including abstract ideas",
     "prompt": "CEFR level B2 (Upper-Intermediate). Use natural, fairly fluent language with a good range of vocabulary, some idioms and varied structures. Discuss both concrete and abstract topics, ask for opinions with arguments, and correct errors that affect accuracy or naturalness."},
    {"id": "C1", "name": "C1 高级", "en": "C1 Advanced", "icon": "🏔️", "code": "C1",
     "desc": "能自如、灵活地表达复杂想法，用词精准、语域得当",
     "desc_en": "Fluent, flexible and precise language for complex ideas",
     "prompt": "CEFR level C1 (Advanced). Use fluent, sophisticated language: precise vocabulary, idioms, collocations, nuance and complex structures. Challenge the learner with nuanced follow-up questions and subtle corrections of word choice, register and style."},
    {"id": "C2", "name": "C2 精通", "en": "C2 Proficient", "icon": "👑", "code": "C2",
     "desc": "接近母语者水平：理解几乎一切，表达细腻精准",
     "desc_en": "Near-native mastery: nuance, idiom and precision",
     "prompt": "CEFR level C2 (Proficient). Use masterful, near-native language with full range of idiom, irony, register and nuance. Push the learner for precision, style and naturalness; point out subtle improvements."},
]
LEVEL_MAP = {lv["id"]: lv for lv in LEVELS}


def _recommended_voice(style_id, lang_id):
    """某风格在某 AI 回答语言下的推荐音色（按音色中文标签关键词匹配，找不到就用该语言默认音色）。"""
    st = STYLE_MAP.get(style_id)
    lang = get_language(lang_id)
    if st:
        for kw in st.get("kw", []):
            for v in lang["voices"]:
                if kw in v.get("tag", ""):
                    return v["id"]
    return lang["default_voice"]

WHISPER_SIZES = [
    {"id": "tiny", "tag": "最快 · 约 75MB · 准确度一般"},
    {"id": "base", "tag": "较快 · 约 140MB"},
    {"id": "small", "tag": "推荐 · 约 460MB · 准确好用"},
    {"id": "medium", "tag": "最准 · 约 1.5GB · 较慢"},
]

# 英文界面用的元数据（en_name / tag_en / desc_en / name_en ...）
_LANG_EN_NAME = {
    "en": "English", "zh": "Chinese (Mandarin)", "yue": "Cantonese", "es": "Spanish", "ru": "Russian",
    "ja": "Japanese", "ko": "Korean", "fr": "French", "de": "German", "ar": "Arabic",
    "pt": "Portuguese", "it": "Italian", "th": "Thai", "vi": "Vietnamese",
}
_WHISPER_TAG_EN = {
    "tiny": "Fastest · ~75MB · basic accuracy", "base": "Fast · ~140MB",
    "small": "Recommended · ~460MB · accurate", "medium": "Most accurate · ~1.5GB · slower",
}


def _voice_tag_en(tag):
    rep = [("美音", "US"), ("英音", "UK"), ("澳音", "AU"), ("港式粤语", "Cantonese"),
           ("（推荐）", " (recommended)"), ("推荐", "recommended"), ("女", "Female"), ("男", "Male"),
           ("自然", "natural"), ("亲切", "friendly"), ("清晰", "clear"), ("活力", "lively"),
           ("沉稳", "calm"), ("阳光", "bright"), ("播音腔", "broadcast"), ("浑厚", "deep"),
           ("活泼", "lively"), ("多语", "multilingual"), ("沙特", "Saudi"), ("埃及", "Egypt"),
           ("巴西", "Brazil"), ("葡萄牙", "Portugal"), ("西班牙", "Spain"), ("墨西哥", "Mexico")]
    out = tag
    for a, b in rep:
        out = out.replace(a, b)
    return out


for _l in LANGUAGES:
    _l["en_name"] = _LANG_EN_NAME.get(_l["id"], _l["name"])
    for _v in _l["voices"]:
        _v["tag_en"] = _voice_tag_en(_v["tag"])
for _w in WHISPER_SIZES:
    _w["tag_en"] = _WHISPER_TAG_EN.get(_w["id"], _w["tag"])

# ---------------- AI 对话服务商 ----------------
# kind: "openai" = OpenAI 兼容 /chat/completions 接口；"anthropic" = Anthropic 原生 Messages API；"ollama" = 本地 Ollama
PROVIDERS = [
    {
        "id": "deepseek", "name": "DeepSeek", "short": "DeepSeek", "sub": "性价比高 · 国内直连",
        "kind": "openai", "icon": "D", "icon_bg": "#4d6bfe",
        "base_url": "https://api.deepseek.com",
        "models": ["deepseek-chat", "deepseek-reasoner"],
        "key_url": "https://platform.deepseek.com/api_keys",
        "note": "推荐：便宜、快、中文好",
    },
    {
        "id": "openai", "name": "ChatGPT (OpenAI)", "short": "OpenAI", "sub": "OpenAI 官方 API",
        "kind": "openai", "icon": "O", "icon_bg": "#10a37f",
        "base_url": "https://api.openai.com/v1",
        "models": ["gpt-4o-mini", "gpt-4o", "gpt-4.1-mini", "gpt-4.1"],
        "key_url": "https://platform.openai.com/api-keys",
        "note": "官方 API 国内需自备网络环境",
    },
    {
        "id": "anthropic", "name": "Claude (Anthropic)", "short": "Claude", "sub": "Anthropic 官方 API",
        "kind": "anthropic", "icon": "C", "icon_bg": "#d97757",
        "base_url": "https://api.anthropic.com",
        "models": ["claude-sonnet-5-6", "claude-haiku-5-5", "claude-opus-5-6"],
        "key_url": "https://console.anthropic.com/settings/keys",
        "note": "官方 API 国内需自备网络环境",
    },
    {
        "id": "gemini", "name": "Gemini (Google)", "short": "Gemini", "sub": "Google AI Studio",
        "kind": "openai", "icon": "G", "icon_bg": "#4285f4",
        "base_url": "https://generativelanguage.googleapis.com/v1beta/openai",
        "models": ["gemini-2.5-flash", "gemini-2.5-pro"],
        "key_url": "https://aistudio.google.com/apikey",
        "note": "官方 API 国内需自备网络环境",
    },
    {
        "id": "qwen", "name": "通义千问", "short": "通义千问", "sub": "阿里云百炼 · 国内直连",
        "kind": "openai", "icon": "通", "icon_bg": "#615ced",
        "base_url": "https://dashscope.aliyuncs.com/compatible-mode/v1",
        "models": ["qwen-turbo", "qwen-plus", "qwen-max"],
        "key_url": "https://bailian.console.aliyun.com/",
        "note": "",
    },
    {
        "id": "moonshot", "name": "Kimi (Moonshot)", "short": "Kimi", "sub": "月之暗面 · 国内直连",
        "kind": "openai", "icon": "K", "icon_bg": "#1f2937",
        "base_url": "https://api.moonshot.cn/v1",
        "models": ["moonshot-v1-8k", "moonshot-v1-32k", "kimi-k2-turbo-preview"],
        "key_url": "https://platform.moonshot.cn/console/api-keys",
        "note": "",
    },
    {
        "id": "zhipu", "name": "智谱 GLM", "short": "智谱 GLM", "sub": "智谱开放平台 · 国内直连",
        "kind": "openai", "icon": "智", "icon_bg": "#3859ff",
        "base_url": "https://open.bigmodel.cn/api/paas/v4",
        "models": ["glm-4-flash", "glm-4-air", "glm-4-plus"],
        "key_url": "https://open.bigmodel.cn/usercenter/apikeys",
        "note": "",
    },
    {
        "id": "siliconflow", "name": "硅基流动", "short": "硅基流动", "sub": "SiliconFlow · 开源模型托管",
        "kind": "openai", "icon": "SF", "icon_bg": "#7c3aed",
        "base_url": "https://api.siliconflow.cn/v1",
        "models": ["deepseek-ai/DeepSeek-V3", "Qwen/Qwen2.5-7B-Instruct", "THUDM/glm-4-9b-chat"],
        "key_url": "https://cloud.siliconflow.cn/account/ak",
        "note": "",
    },
    {
        "id": "ollama", "name": "Ollama 本地", "short": "Ollama", "sub": "免费 · 离线 · 不花钱",
        "kind": "ollama", "icon": "🦙", "icon_bg": "#e5e7eb",
        "base_url": "",
        "models": ["qwen2.5:3b", "qwen2.5:7b", "qwen3:4b", "llama3.2:3b", "gemma3:4b", "deepseek-r1:7b"],
        "key_url": "",
        "install_url": "https://ollama.com/download/windows",
        "note": "本地运行，免费离线；需要电脑装好 Ollama",
    },
    {
        "id": "custom", "name": "自定义接口", "short": "自定义", "sub": "任意 OpenAI 兼容 API",
        "kind": "openai", "icon": "⚙", "icon_bg": "#6b7280",
        "base_url": "",
        "models": [],
        "key_url": "",
        "note": "填写兼容 OpenAI 格式的接口地址（通常以 /v1 结尾）",
    },
]

_PROVIDER_EN = {
    "deepseek": ("DeepSeek", "Great value · works in China", "Recommended: cheap, fast, good at Chinese"),
    "openai": ("ChatGPT (OpenAI)", "OpenAI official API", "Official API · may need a proxy/VPN in China"),
    "anthropic": ("Claude (Anthropic)", "Anthropic official API", "Official API · may need a proxy/VPN in China"),
    "gemini": ("Gemini (Google)", "Google AI Studio", "Official API · may need a proxy/VPN in China"),
    "qwen": ("Qwen (Alibaba)", "DashScope · works in China", ""),
    "moonshot": ("Kimi (Moonshot)", "Moonshot AI · works in China", ""),
    "zhipu": ("Zhipu GLM", "Zhipu Open Platform · works in China", ""),
    "siliconflow": ("SiliconFlow", "Open-model hosting", ""),
    "ollama": ("Ollama (Local)", "Free · offline · private", "Runs on your PC; install Ollama first"),
    "custom": ("Custom API", "Any OpenAI-compatible API", "Enter an OpenAI-compatible base URL (usually ends with /v1)"),
}
for _p in PROVIDERS:
    _e = _PROVIDER_EN.get(_p["id"], (_p["name"], _p.get("sub", ""), _p.get("note", "")))
    _p["name_en"], _p["sub_en"], _p["note_en"] = _e

PROVIDER_MAP = {p["id"]: p for p in PROVIDERS}

DEFAULT_CONFIG = {
    "provider": "deepseek",           # 见 PROVIDERS 的 id
    "api_keys": {},                   # {provider_id: key} —— 各家的 Key 分开保存
    "provider_models": {},            # {provider_id: model}
    "custom_base_url": "",            # 自定义 OpenAI 兼容接口地址
    "ollama_url": "http://127.0.0.1:11434",
    "ollama_model": "qwen2.5:3b",
    "whisper_size": "small",
    "whisper_device": "auto",         # 语音识别设备：auto（有 N 卡用 GPU，否则 CPU）| cuda | cpu
    "voice": "en-US-AriaNeural",
    "rate": 15,                       # 语速百分比，-20 ~ 30
    "sentence_gap": 0.10,             # 句间停顿（秒），0.05 ~ 0.6
    "autoplay": True,
    "theme": "light",                 # light | dark
    "scenario": "0",
    "custom_scenarios": [],           # 用户自定义情景（结构同 SCENARIOS，另加 tint）
    "language": "en",                 # AI 回答语言（老师回复/朗读/情景名翻译）：见 LANGUAGES 的 id
    "user_lang": "en",                # 我的语言（语音识别/「试试这样说」/提示文案）
    "native_lang": "zh",              # 母语：纠错解释（Note 行）用的语言
    "style": "casual",                # 回答风格：见 STYLES 的 id；"custom" = 自定义语气
    "custom_style": {"name": "", "prompt": ""},  # 自定义语气：{名称, 语气描述}
    "level": "auto",                  # 口语难度（CEFR）：auto | A1 | A2 | B1 | B2 | C1 | C2
    "voice_by_lang": {},              # {语言id: 该语言上次选的音色}
    "opener_i18n": {},                # {语言id: {情景id: 翻译后的开场白}} 缓存
    "scenario_i18n": {},              # {语言id: {情景id: 翻译后的情景名}} 缓存
    "ui_lang": "zh",                  # 界面语言：zh | en
}

# 自定义情景的图标底色（按创建顺序轮换）
SCENARIO_TINTS = [
    "rgba(99,102,241,.14)", "rgba(245,158,11,.16)", "rgba(239,68,68,.13)",
    "rgba(14,165,233,.14)", "rgba(139,92,246,.15)", "rgba(16,185,129,.14)",
    "rgba(236,72,153,.13)", "rgba(217,70,239,.13)", "rgba(20,184,166,.14)",
    "rgba(59,130,246,.14)",
]

FREE_ROLE = "You are a patient, encouraging {lang} speaking tutor for a learner whose native language is {native}."

CORRECTION_RULES = """Reply in plain text (no markdown, no asterisks, no bullet points).
Correction rule:
- If the learner's sentence has any grammar, tense, or wording mistake, first show the corrected sentence on a line starting with "Fix:", then briefly reply to what they said, then add ONE short line starting with "Note:" explaining the mistake in {native}.
- If their sentence is already correct, just reply naturally and briefly (no "Fix:" line).
- Keep the whole reply brief (under 80 words, or under 80 Chinese characters for Chinese)."""

# ---------------- 事件队列（前端轮询 pull） ----------------
EVENTS = queue.Queue()


def emit(etype, **kw):
    EVENTS.put({"t": etype, **kw})


# ---------------- 配置读写 ----------------
def load_config():
    cfg = json.loads(json.dumps(DEFAULT_CONFIG))   # 深拷贝
    # 读取 config.json（首次运行没有该文件时用默认配置，在「设置」里填 Key 即可）
    if os.path.isfile(CONFIG_PATH):
        try:
            with open(CONFIG_PATH, "r", encoding="utf-8") as f:
                data = json.load(f)
            if isinstance(data, dict):
                for k in ("provider", "custom_base_url", "ollama_url", "ollama_model",
                          "whisper_size", "whisper_device", "voice", "rate", "sentence_gap", "autoplay", "theme", "scenario",
                          "language", "user_lang", "native_lang", "style", "custom_style", "level", "ui_lang"):
                    if k in data:
                        cfg[k] = data[k]
                if isinstance(data.get("custom_scenarios"), list):
                    cfg["custom_scenarios"] = data["custom_scenarios"]
                if isinstance(data.get("voice_by_lang"), dict):
                    cfg["voice_by_lang"].update(data["voice_by_lang"])
                if isinstance(data.get("opener_i18n"), dict):
                    cfg["opener_i18n"].update(data["opener_i18n"])
                if isinstance(data.get("scenario_i18n"), dict):
                    cfg["scenario_i18n"].update(data["scenario_i18n"])
                if isinstance(data.get("api_keys"), dict):
                    cfg["api_keys"].update({str(k): str(v) for k, v in data["api_keys"].items()})
                if isinstance(data.get("provider_models"), dict):
                    cfg["provider_models"].update({str(k): str(v) for k, v in data["provider_models"].items()})
                # 兼容旧格式（backend / deepseek_api_key / deepseek_model）
                if "provider" not in data and data.get("backend") in ("deepseek", "ollama"):
                    cfg["provider"] = data["backend"]
                if data.get("deepseek_api_key"):
                    cfg["api_keys"].setdefault("deepseek", data["deepseek_api_key"])
                if data.get("deepseek_model"):
                    cfg["provider_models"].setdefault("deepseek", data["deepseek_model"])
        except Exception:
            pass
    # 3) 环境变量覆盖（高级用法）
    if os.environ.get("DEEPSEEK_API_KEY"):
        cfg["api_keys"]["deepseek"] = os.environ["DEEPSEEK_API_KEY"]
    return _sanitize_config(cfg)


def _load_histories():
    """读取 chat_history.json：{"语种:情景id": [{"role","content"}, ...]}"""
    try:
        if os.path.isfile(HISTORY_PATH):
            with open(HISTORY_PATH, "r", encoding="utf-8") as f:
                data = json.load(f)
            out = {}
            if isinstance(data, dict):
                for k, v in data.items():
                    if isinstance(v, list):
                        msgs = [
                            {"role": m["role"], "content": m["content"]}
                            for m in v
                            if isinstance(m, dict)
                            and m.get("role") in ("user", "assistant")
                            and isinstance(m.get("content"), str)
                            and m.get("content").strip()
                        ]
                        if msgs:
                            out[str(k)] = msgs[-MAX_STORED:]
            return out
    except Exception:
        pass
    return {}


def _save_histories(histories):
    try:
        with open(HISTORY_PATH, "w", encoding="utf-8") as f:
            json.dump(histories, f, ensure_ascii=False, indent=1)
    except Exception:
        pass


def save_config_file(cfg):
    try:
        with open(CONFIG_PATH, "w", encoding="utf-8") as f:
            json.dump(cfg, f, ensure_ascii=False, indent=2)
    except Exception:
        pass


def _sanitize_config(cfg):
    if cfg.get("provider") not in PROVIDER_MAP:
        cfg["provider"] = "deepseek"
    keys = {}
    for k, v in (cfg.get("api_keys") or {}).items():
        if k in PROVIDER_MAP and isinstance(v, str):
            keys[k] = v.strip()
    cfg["api_keys"] = keys
    models = {}
    for k, v in (cfg.get("provider_models") or {}).items():
        if k in PROVIDER_MAP and isinstance(v, str):
            models[k] = v.strip()
    cfg["provider_models"] = models
    for k in ("custom_base_url", "ollama_url", "ollama_model"):
        if not isinstance(cfg.get(k), str):
            cfg[k] = DEFAULT_CONFIG[k]
        cfg[k] = cfg[k].strip()
    if not cfg["ollama_url"]:
        cfg["ollama_url"] = DEFAULT_CONFIG["ollama_url"]
    # Windows 上 localhost 解析可能很慢（实测 ~4s/次），统一换成 127.0.0.1
    if "://localhost" in cfg["ollama_url"]:
        cfg["ollama_url"] = cfg["ollama_url"].replace("://localhost", "://127.0.0.1")
    if not cfg["ollama_model"]:
        cfg["ollama_model"] = DEFAULT_CONFIG["ollama_model"]
    if cfg.get("whisper_size") not in {s["id"] for s in WHISPER_SIZES}:
        cfg["whisper_size"] = "small"
    if cfg.get("whisper_device") not in ("auto", "cuda", "cpu"):
        cfg["whisper_device"] = "auto"
    # 练习语言 + 该语言下的音色（校验 voices / voice_by_lang）
    lang = get_language(cfg.get("language"))
    cfg["language"] = lang["id"]
    cfg["user_lang"] = get_language(cfg.get("user_lang", cfg["language"]))["id"]
    cfg["native_lang"] = get_language(cfg.get("native_lang", "zh"))["id"]
    cs = cfg.get("custom_style")
    if not isinstance(cs, dict):
        cs = {"name": "", "prompt": ""}
    cs = {"name": str(cs.get("name") or "").strip()[:20], "prompt": str(cs.get("prompt") or "").strip()[:600]}
    cfg["custom_style"] = cs
    if cfg.get("style") not in STYLE_MAP and cfg.get("style") != "custom":
        cfg["style"] = "casual"
    if cfg.get("style") == "custom" and not cs["prompt"]:
        cfg["style"] = "casual"
    if cfg.get("level") not in LEVEL_MAP:
        cfg["level"] = "auto"
    vbl = {}
    for k, v in (cfg.get("voice_by_lang") or {}).items():
        if k in LANGUAGE_MAP and isinstance(v, str) and v in {x["id"] for x in LANGUAGE_MAP[k]["voices"]}:
            vbl[k] = v
    valid_voices = {v["id"] for v in lang["voices"]}
    if cfg.get("voice") not in valid_voices:
        saved = vbl.get(lang["id"])
        cfg["voice"] = saved if saved in valid_voices else lang["default_voice"]
    vbl[lang["id"]] = cfg["voice"]
    cfg["voice_by_lang"] = vbl
    # 开场白翻译缓存 {语言id: {情景id: 文本}}
    oi = {}
    for k, v in (cfg.get("opener_i18n") or {}).items():
        parts = str(k).split(">")
        if len(parts) == 1:
            parts = [parts[0], parts[0]]          # 兼容旧缓存（单语言 key → 视作 我的语言=AI语言）
        if len(parts) == 2 and all(pt in LANGUAGE_MAP for pt in parts) and isinstance(v, dict):
            d = {str(a): str(b).strip()[:200] for a, b in v.items() if isinstance(b, str) and b.strip()}
            if d:
                oi[f"{parts[0]}>{parts[1]}"] = d
    cfg["opener_i18n"] = oi
    si = {}
    for k, v in (cfg.get("scenario_i18n") or {}).items():
        if k in LANGUAGE_MAP and isinstance(v, dict):
            d = {str(a): str(b).strip()[:60] for a, b in v.items() if isinstance(b, str) and b.strip()}
            if d:
                si[k] = d
    cfg["scenario_i18n"] = si
    try:
        cfg["rate"] = max(-20, min(30, int(cfg.get("rate", 15))))
    except Exception:
        cfg["rate"] = 15
    try:
        cfg["sentence_gap"] = round(max(0.05, min(0.6, float(cfg.get("sentence_gap", 0.10)))), 2)
    except Exception:
        cfg["sentence_gap"] = 0.10
    cfg["autoplay"] = bool(cfg.get("autoplay", True))
    if cfg.get("theme") not in ("light", "dark"):
        cfg["theme"] = "light"
    if cfg.get("ui_lang") not in ("zh", "en"):
        cfg["ui_lang"] = "zh"
    # 清洗自定义情景
    cleaned = []
    seen_ids = set()
    for c in cfg.get("custom_scenarios") or []:
        if not isinstance(c, dict):
            continue
        try:
            name = str(c.get("name") or "").strip()[:20]
            if not name:
                continue
            cid = str(c.get("id") or "").strip()
            if not cid or cid in seen_ids or cid in {s["id"] for s in SCENARIOS}:
                cid = "c_" + format(int(time.time() * 1000), "x") + str(len(cleaned))
            seen_ids.add(cid)
            cleaned.append({
                "id": cid,
                "name": name,
                "en": (str(c.get("en") or "").strip()[:32] or "Custom"),
                "icon": (str(c.get("icon") or "").strip() or "💬")[:8],
                "desc": str(c.get("desc") or "").strip()[:160],
                "opener": str(c.get("opener") or "").strip()[:200],
                "role": str(c.get("role") or "").strip()[:800],
                "tint": str(c.get("tint") or SCENARIO_TINTS[len(cleaned) % len(SCENARIO_TINTS)]),
            })
        except Exception:
            continue
    cfg["custom_scenarios"] = cleaned
    valid_ids = {s["id"] for s in SCENARIOS} | seen_ids
    if str(cfg.get("scenario", "0")) not in valid_ids:
        cfg["scenario"] = "0"
    return cfg


def _json_loose(text):
    """更宽松地解析 LLM 返回的 JSON：容忍字符串内未转义的换行/制表符、尾逗号、外层废话。"""
    if not text:
        return None
    t = str(text).strip()
    t = re.sub(r"^```(?:json)?\s*|\s*```$", "", t, flags=re.S).strip()
    a, b = t.find("{"), t.rfind("}")
    if a < 0 or b <= a:
        return None
    t = t[a:b + 1]
    out = []; in_str = False; esc = False
    for ch in t:
        if in_str:
            if esc: out.append(ch); esc = False
            elif ch == "\\": out.append(ch); esc = True
            elif ch == '"': out.append(ch); in_str = False
            elif ch == "\n": out.append("\\n")
            elif ch == "\r": pass
            elif ch == "\t": out.append("\\t")
            else: out.append(ch)
        else:
            if ch == '"': in_str = True
            out.append(ch)
    t = "".join(out)
    t = re.sub(r",\s*([}\]])", r"\1", t)
    try:
        v = json.loads(t)
        return v if isinstance(v, dict) else None
    except Exception:
        return None


def _parse_json_object(text):
    """从 LLM 返回里尽量抠出 JSON 对象（容忍 ```json 代码块、前后废话）。"""
    if not text:
        return None
    t = str(text).strip()
    t = re.sub(r"^```(?:json)?\s*|\s*```$", "", t, flags=re.S).strip()
    try:
        v = json.loads(t)
        return v if isinstance(v, dict) else None
    except Exception:
        pass
    a, b = t.find("{"), t.rfind("}")
    if a >= 0 and b > a:
        try:
            v = json.loads(t[a:b + 1])
            return v if isinstance(v, dict) else None
        except Exception:
            pass
    return None


# ---------------- 文本清洗（送进 TTS 前） ----------------
CJK_RE = re.compile(r"[\u4e00-\u9fff]")


# 句子切分：CJK 标点（。！？）后面不需要空格；拉丁标点（.!?）后面要有空白或文末
_SENT_SPLIT_RE = re.compile(r"(?<=[。！？])|(?<=[.!?])(?=\s|$)")
# 流式回复里判断「一句话说完了」的边界
_SENT_END_RE = re.compile(r"(?:[。！？؟]\s*)|(?:[.!?](?:\s+|$))")
_NOTE_LINE_RE = re.compile(r"^(?:note|备注|注意|注|註)\s*[:：]", re.I)


def tts_clean(text, lang="en"):
    """送朗读前的清洗：去 markdown；跳过中文解释行（Note: 行；非中文语种再兜底过滤含汉字的句子）；
    把行首的 "Fix:" 换成目标语言里「更正」的说法。"""
    meta = get_language(lang)
    t = re.sub(r"[*_`#>]", "", text)
    t = re.sub(r"^\s*[-*]\s+", "", t, flags=re.M)
    t = re.sub(r"\bFix\s*[:：]\s*", meta["fix_tts"] + " ", t, flags=re.I)
    kept = []
    for part in _SENT_SPLIT_RE.split(t):
        part = (part or "").strip()
        if not part:
            continue
        if _NOTE_LINE_RE.match(part):
            continue                     # 中文解释行：不朗读
        if not meta["cjk"] and CJK_RE.search(part):
            continue                     # 非中文目标语：含中文的句子（解释）不朗读
        kept.append(part)
    t = " ".join(kept)
    t = re.sub(r"\s+", " ", t).strip()
    return t


def split_sentences(text):
    text = (text or "").strip()
    if not text:
        return []
    return [s.strip() for s in _SENT_SPLIT_RE.split(text) if s.strip()]


# ---------------- Whisper 模型 ----------------
_DLL_HANDLES = []


def _add_cuda_dll_dirs():
    """把 pip 装的 nvidia cublas/cudnn 的 DLL 目录加进搜索路径（Windows 专用）。
    关键点：add_dll_directory 的返回值必须保持引用，否则目录会被自动移除。"""
    if os.name != "nt":
        return
    import site

    roots = []
    try:
        roots += list(site.getsitepackages())
    except Exception:
        pass
    sp = os.path.join(sys.prefix, "Lib", "site-packages")
    if sp not in roots:
        roots.append(sp)
    # PyInstaller 打包后：nvidia 库被放在解包资源目录（RES_DIR/nvidia/...）
    if RES_DIR not in roots:
        roots.append(RES_DIR)

    for root in roots:
        for sub in ("nvidia/cublas/bin", "nvidia/cudnn/bin"):
            d = os.path.join(root, sub)
            if os.path.isdir(d):
                _dbg("dll dir found: " + d)
                try:
                    _DLL_HANDLES.append(os.add_dll_directory(d))
                except Exception:
                    pass
                os.environ["PATH"] = d + os.pathsep + os.environ.get("PATH", "")
    _dbg("cuda dll roots: " + repr(roots))


def _dbg(msg):
    """ENSPEAK_DEBUG=1 时把加载诊断写到 exe/脚本 同目录的 debug_load.txt。"""
    if not os.environ.get("ENSPEAK_DEBUG"):
        return
    try:
        with open(os.path.join(BASE_DIR, "debug_load.txt"), "a", encoding="utf-8") as f:
            f.write(str(msg) + "\n")
    except Exception:
        pass


def _gpu_probe_audio(np):
    """GPU 自检用的一小段真实语音（assets/gpu_selftest.npy，1.8 秒）。
    没有该资源文件时退回一段带起伏的合成音（纯静音会被 Whisper 跳过，测不出问题）。"""
    try:
        p = os.path.join(RES_DIR, "assets", "gpu_selftest.npy")
        if os.path.isfile(p):
            arr = np.load(p).astype("float32")
            if arr.size > 1000:
                return arr
    except Exception:
        pass
    t = np.arange(SAMPLE_RATE, dtype="float32") / SAMPLE_RATE
    return (0.15 * np.sin(2 * np.pi * 220 * t) * (0.5 + 0.5 * np.sin(2 * np.pi * 3 * t))).astype("float32")


def _load_whisper_model(size, device_pref="auto"):
    """device_pref: auto = 有 N 卡用 GPU 否则 CPU；cuda = 强制 GPU（失败仍退回 CPU）；cpu = 强制 CPU。"""
    _add_cuda_dll_dirs()
    import numpy as np
    from faster_whisper import WhisperModel
    import ctranslate2

    _dbg("frozen=%s prefix=%s meipass=%s" % (FROZEN, sys.prefix, getattr(sys, "_MEIPASS", None)))
    if device_pref in ("auto", "cuda"):
        try:
            has_gpu = ctranslate2.get_cuda_device_count() > 0
        except Exception as e:
            has_gpu = False
            _dbg("cuda count err: %r" % (e,))
        _dbg("has_gpu=%s" % has_gpu)
        if has_gpu:
            try:
                m = WhisperModel(size, device="cuda", compute_type="float16")
                # 真实语音自测：用一小段真实语音（assets/gpu_selftest.npy）跑一次编码+解码。
                # 缺 cublas 等 CUDA 库、驱动不兼容等问题都会在这里暴露 → 自动回退 CPU
                probe = _gpu_probe_audio(np)
                segs, _ = m.transcribe(probe, language="en", vad_filter=False)
                list(segs)
                _dbg("GPU self-test OK")
                return m, "GPU"
            except Exception as e:
                _dbg("GPU attempt failed: %r" % (e,))

    m = WhisperModel(size, device="cpu", compute_type="int8")
    _dbg("using CPU")
    return m, "CPU"


class WhisperEngine:
    def __init__(self, size, device_pref="auto"):
        self.size = size
        self.device_pref = device_pref if device_pref in ("auto", "cuda", "cpu") else "auto"
        self.model = None
        self.device = ""
        self.error = ""
        self.ready = threading.Event()
        self._lock = threading.Lock()
        threading.Thread(target=self._load, daemon=True).start()

    def _load(self):
        emit("model", state="loading", size=self.size)
        try:
            self.model, self.device = _load_whisper_model(self.size, self.device_pref)
            # 想要 GPU 但实际用了 CPU → 标记 fallback，前端给个提示（没 N 卡 / CUDA 不可用）
            fallback = (self.device == "CPU" and self.device_pref != "cpu")
            emit("model", state="ready", size=self.size, device=self.device, fallback=fallback)
        except Exception as e:
            self.error = str(e) or e.__class__.__name__
            emit("model", state="error", size=self.size, msg=self.error)
        finally:
            self.ready.set()

    def reload(self, size, device_pref=None):
        if device_pref is None:
            device_pref = self.device_pref
        if device_pref not in ("auto", "cuda", "cpu"):
            device_pref = "auto"
        if size == self.size and device_pref == self.device_pref and self.model is not None:
            return
        self.size = size
        self.device_pref = device_pref
        self.model = None
        self.error = ""
        self.ready.clear()
        threading.Thread(target=self._load, daemon=True).start()

    def transcribe(self, audio, language="en"):
        self.ready.wait()
        if self.model is None:
            raise RuntimeError(self.error or "语音识别模型加载失败")
        with self._lock:
            segments, _ = self.model.transcribe(audio, language=language or None, beam_size=5, without_timestamps=True)
            return " ".join(s.text.strip() for s in segments).strip()


# ---------------- 录音 ----------------
class Recorder:
    def __init__(self):
        self._stream = None
        self._frames = []
        self._recording = False
        self._last_level = 0.0

    @property
    def recording(self):
        return self._recording

    def start(self):
        import numpy as np
        import sounddevice as sd

        self._frames = []
        self._last_level = 0.0
        self._recording = True

        def cb(indata, frames, t, status):
            if not self._recording:
                return
            self._frames.append(indata.copy())
            now = time.time()
            if now - self._last_level > 0.05:
                self._last_level = now
                rms = float(np.sqrt(np.mean(np.square(indata))))
                emit("level", v=round(min(1.0, rms * 9.0), 3))

        self._stream = sd.InputStream(samplerate=SAMPLE_RATE, channels=1, dtype="float32", callback=cb)
        self._stream.start()

    def stop(self):
        self._recording = False
        s, self._stream = self._stream, None
        if s is not None:
            try:
                s.stop()
                s.close()
            except Exception:
                pass
        if not self._frames:
            return None
        import numpy as np

        audio = np.concatenate(self._frames, axis=0).flatten()
        self._frames = []
        return audio


# ---------------- edge-tts 持久连接 ----------------
_TTS_CONFIG_MSG = (
    "X-Timestamp:%s\r\n"
    "Content-Type:application/json; charset=utf-8\r\n"
    "Path:speech.config\r\n\r\n"
    '{"context":{"synthesis":{"audio":{"metadataoptions":{'
    '"sentenceBoundaryEnabled":"false","wordBoundaryEnabled":"false"'
    '},"outputFormat":"audio-24khz-48kbitrate-mono-mp3"}}}}\r\n'
)


class EdgeTTS:
    """edge-tts 持久 WebSocket 连接：启动时预连接，之后每句复用同一连接（每次合成 = 一个 turn）。
    相比 edge_tts.Communicate 每次新建连接，省掉了每句 0.6~1.5s 的握手开销。"""

    def __init__(self):
        self._loop = None
        self._lock = None
        self._session = None
        self._ws = None
        self._loop_ready = threading.Event()
        threading.Thread(target=self._run_loop, daemon=True).start()

    def _run_loop(self):
        self._loop = asyncio.new_event_loop()
        asyncio.set_event_loop(self._loop)
        self._lock = asyncio.Lock()
        self._loop_ready.set()
        self._loop.run_forever()

    async def _close(self):
        try:
            if self._ws is not None and not self._ws.closed:
                await self._ws.close()
        except Exception:
            pass
        self._ws = None
        try:
            if self._session is not None and not self._session.closed:
                await self._session.close()
        except Exception:
            pass
        self._session = None

    async def _connect(self):
        import aiohttp
        from edge_tts.constants import WSS_URL, WSS_HEADERS, SEC_MS_GEC_VERSION
        from edge_tts.drm import DRM
        from edge_tts.network import SSL_CTX, ws_receive_timeout
        from edge_tts.protocol import connect_id, date_to_string

        await self._close()
        self._session = aiohttp.ClientSession()
        url = (
            f"{WSS_URL}&ConnectionId={connect_id()}"
            f"&Sec-MS-GEC={DRM.generate_sec_ms_gec()}&Sec-MS-GEC-Version={SEC_MS_GEC_VERSION}"
        )
        self._ws = await self._session.ws_connect(
            url,
            headers=DRM.headers_with_muid(WSS_HEADERS),
            ssl=SSL_CTX,
            **ws_receive_timeout(60),
        )
        await self._ws.send_str(_TTS_CONFIG_MSG % date_to_string())

    async def _ensure_conn(self):
        if self._ws is None or self._ws.closed:
            await self._connect()
        return self._ws

    async def _synth_once(self, text, voice, rate):
        import aiohttp
        from xml.sax.saxutils import escape
        from edge_tts.config import TTSConfig
        from edge_tts.protocol import (
            connect_id, date_to_string, get_headers_and_data, mkssml, ssml_headers_plus_data,
        )

        ws = await self._ensure_conn()
        tc = TTSConfig(voice, rate, "+0%", "+0Hz", "SentenceBoundary")
        await ws.send_str(ssml_headers_plus_data(connect_id(), date_to_string(), mkssml(tc, escape(text))))
        audio = bytearray()
        while True:
            msg = await ws.receive()
            if msg.type == aiohttp.WSMsgType.TEXT:
                data = msg.data.encode("utf-8")
                params, _ = get_headers_and_data(data, data.find(b"\r\n\r\n"))
                if params.get(b"Path") == b"turn.end":
                    break
            elif msg.type == aiohttp.WSMsgType.BINARY:
                if len(msg.data) < 2:
                    continue
                header_len = int.from_bytes(msg.data[:2], "big")
                params, body = get_headers_and_data(msg.data, header_len)
                if params.get(b"Path") == b"audio":
                    audio.extend(body)
            else:
                # CLOSED / CLOSE / ERROR —— 连接已失效
                raise ConnectionError("语音服务连接已断开")
        return bytes(audio)

    async def _synth(self, text, voice, rate):
        async with self._lock:
            try:
                return await self._synth_once(text, voice, rate)
            except Exception:
                # 连接可能超时/被服务器关闭：重连一次再试
                await self._connect()
                return await self._synth_once(text, voice, rate)

    def synth(self, text, voice, rate_percent):
        """同步接口（在 TTS worker 线程里调用）。rate_percent: 整数百分比，如 15"""
        self._loop_ready.wait(5)
        rate = f"{int(rate_percent):+d}%"
        fut = asyncio.run_coroutine_threadsafe(self._synth(text, voice, rate), self._loop)
        return fut.result(timeout=90)

    def warm(self):
        """启动时在后台预连接 + 预热（让第一条语音更快出声）"""
        self._loop_ready.wait(5)

        async def _warm():
            async with self._lock:
                await self._connect()
                try:
                    await self._synth_once("Hi.", "en-US-AriaNeural", "+0%")
                except Exception:
                    pass
        try:
            asyncio.run_coroutine_threadsafe(_warm(), self._loop).result(timeout=15)
        except Exception:
            pass


# ---------------- 桌面应用 ----------------
class App:
    def __init__(self):
        self._cfg = load_config()
        self._window = None
        self._scenario_id = str(self._cfg.get("scenario", "0"))
        if not self._find_scenario(self._scenario_id):
            self._scenario_id = "0"
        self._histories = _load_histories()
        self._history = self._histories.setdefault(self._hist_key(), [])
        self._trans_cache = {}          # 回复翻译缓存 {(文本hash, 目标语言): 译文}
        self._http_sessions = {}        # 复用的 requests.Session（keep-alive，省去每轮 TLS 握手）
        self._tts_gen = 0
        self._pulling = False
        self._recorder = Recorder()
        self._whisper = WhisperEngine(self._cfg.get("whisper_size", "small"), self._cfg.get("whisper_device", "auto"))
        # 语音合成：持久连接，启动时先在后台预连接（首句语音更快出声）
        self._tts = EdgeTTS()
        threading.Thread(target=self._tts.warm, daemon=True).start()

    # ---------- 对话历史持久化 ----------
    def _hist_key(self):
        return f"{self._cfg.get('user_lang', 'en')}>{self._cfg.get('language', 'en')}:{self._scenario_id}"

    def _save_history(self):
        if len(self._history) > MAX_STORED:
            del self._history[: len(self._history) - MAX_STORED]
        self._histories[self._hist_key()] = self._history
        _save_histories(self._histories)

    # ---------- 供前端调用的 API ----------
    def _find_scenario(self, sid):
        """在内置情景 + 自定义情景里查找。"""
        sid = str(sid)
        for s in SCENARIOS:
            if s["id"] == sid:
                return s
        for c in self._cfg.get("custom_scenarios", []):
            if isinstance(c, dict) and c.get("id") == sid:
                return c
        return None

    # ---------- 练习语言 ----------
    def set_style(self, style_id):
        """切换回答风格；同时自动换成该风格在当前 AI 回答语言下的推荐音色（若与当前音色不同）。"""
        sid = str(style_id or "")
        if sid == "custom":
            cs = self._cfg.get("custom_style") or {}
            if not (cs.get("prompt") or "").strip():
                return json.dumps({"ok": False, "error": "请先填写自定义语气"}, ensure_ascii=False)
            self._cfg["style"] = "custom"
            self._cfg = _sanitize_config(self._cfg)
            save_config_file(self._cfg)
            return json.dumps({"ok": True, "config": self._cfg, "voice_changed": False,
                               "voice_name": ""}, ensure_ascii=False)
        st = STYLE_MAP.get(sid)
        if not st:
            return json.dumps({"ok": False, "error": "未知风格"}, ensure_ascii=False)
        lang_id = self._cfg.get("language", "en")
        self._cfg["style"] = st["id"]
        rec = _recommended_voice(st["id"], lang_id)
        voice_changed = self._cfg.get("voice") != rec
        if voice_changed:
            self._cfg["voice"] = rec
        self._cfg = _sanitize_config(self._cfg)
        save_config_file(self._cfg)
        voice_name = ""
        for v in get_language(lang_id)["voices"]:
            if v["id"] == self._cfg.get("voice"):
                voice_name = v["name"]
                break
        return json.dumps({"ok": True, "config": self._cfg, "voice_changed": voice_changed,
                           "voice_name": voice_name}, ensure_ascii=False)

    def set_custom_style(self, payload):
        """保存自定义语气并立即启用。payload: {"name": 名称, "prompt": 语气描述}"""
        try:
            data = json.loads(payload) if isinstance(payload, str) else dict(payload)
        except Exception:
            return json.dumps({"ok": False, "error": "参数错误"}, ensure_ascii=False)
        name = str(data.get("name") or "").strip()[:20]
        prompt = str(data.get("prompt") or "").strip()[:600]
        if not prompt:
            return json.dumps({"ok": False, "error": "请填写语气描述"}, ensure_ascii=False)
        self._cfg["custom_style"] = {"name": name, "prompt": prompt}
        self._cfg["style"] = "custom"
        self._cfg = _sanitize_config(self._cfg)
        save_config_file(self._cfg)
        return json.dumps({"ok": True, "config": self._cfg}, ensure_ascii=False)

    def set_level(self, level_id):
        """切换口语难度（CEFR：auto / A1–C2）。"""
        lv = LEVEL_MAP.get(str(level_id or ""))
        if not lv:
            return json.dumps({"ok": False, "error": "未知难度"}, ensure_ascii=False)
        self._cfg["level"] = lv["id"]
        self._cfg = _sanitize_config(self._cfg)
        save_config_file(self._cfg)
        return json.dumps({"ok": True, "config": self._cfg}, ensure_ascii=False)

    def evaluate_conversation(self):
        """结束本次对话并评估口语能力：按 CEFR 标准给出等级、综合分、各维度分数与母语评语。"""
        user_msgs = [m for m in self._history if m.get("role") == "user"]
        if not user_msgs:
            return json.dumps({"ok": False, "error": "先和老师聊几句，再来评分吧"}, ensure_ascii=False)
        ai = get_language(self._cfg.get("language", "en"))
        user = get_language(self._cfg.get("user_lang", ai["id"]))
        native = get_language(self._cfg.get("native_lang", "zh"))
        native_en = native.get("en_name") or native["native"]
        lv = LEVEL_MAP.get(self._cfg.get("level", "auto"), LEVELS[0])
        if lv.get("code"):
            target = ("The learner has set their target level to CEFR " + lv["code"] + " (" + lv["en"] + "); "
                      "judge whether their performance meets, exceeds or falls below that level.")
        else:
            target = "The learner has not set a target level; estimate their CEFR level from this conversation."
        lines = []
        for m in self._history[-60:]:
            role = "Learner" if m.get("role") == "user" else "Tutor"
            content = (m.get("content") or "").strip()
            if m.get("role") == "assistant":
                content = "\n".join(x for x in content.splitlines() if not _NOTE_LINE_RE.match(x.strip()))
            if content:
                lines.append(role + ": " + content)
        transcript = "\n".join(lines)[-8000:]
        practice_lang = ai["native"]
        sys_p = (
            "You are an experienced oral language examiner using the CEFR (Common European Framework of Reference for Languages, "
            "A1-A2 Basic, B1-B2 Independent, C1-C2 Proficient). "
            "Evaluate the learner's speaking performance in the conversation below. "
            "The language being practised is " + practice_lang + " (" + ai["name"] + "). "
            "The learner's own language is " + user["native"] + " (" + user["name"] + "). " + target + " "
            "If the learner's utterances are in " + practice_lang + ", judge that language directly "
            "(range, accuracy, fluency, naturalness, interaction). "
            "If the learner is practising bilingually and speaks " + user["native"] + ", evaluate how clearly they express ideas "
            "and how well they use any " + practice_lang + " they attempt; base the CEFR level mainly on their " + practice_lang + " ability. "
            "Write summary, strengths, improvements and advice in " + native["native"] + " (" + native_en + "), the learner's native language; "
            "keep English example sentences/excerpts in English. "
            "Return ONLY a valid JSON object (no markdown fences, no extra text) with exactly this schema:\n"
            '{"cefr":"B1","overall":72,"scores":{"grammar":70,"vocabulary":68,"fluency":74,"naturalness":66,"interaction":80},'
            '"summary":"2-3 sentences overall evaluation","strengths":["...","..."],"improvements":["...","..."],"advice":["...","..."]}\n'
            "cefr: one of A1, A2, B1, B2, C1, C2 - the learner's current estimated level (or whether they meet the target level). "
            "overall: integer 0-100. scores: integers 0-100 for grammar, vocabulary, fluency, naturalness, interaction. "
            "strengths: 2-4 short points; improvements: 2-4 concrete points quoting examples from the conversation; advice: 1-3 next steps."
        )
        try:
            raw = self._llm_complete(sys_p, "Conversation transcript:\n" + transcript)
        except Exception as e:
            return json.dumps({"ok": False, "error": str(e)}, ensure_ascii=False)
        data = _parse_json_object(raw) or _json_loose(raw)
        if not isinstance(data, dict):
            # 再试一次：明确要求只输出合法 JSON
            try:
                raw2 = self._llm_complete(sys_p + "\nIMPORTANT: your previous answer was not valid JSON. Reply with ONLY the JSON object.", "Conversation transcript:\n" + transcript)
                data = _parse_json_object(raw2) or _json_loose(raw2)
            except Exception:
                data = None
        if not isinstance(data, dict):
            return json.dumps({"ok": False, "error": "评估结果解析失败，请重试"}, ensure_ascii=False)

        def _int100(v):
            try:
                n = int(round(float(v)))
            except Exception:
                n = 0
            return max(0, min(100, n))

        def _strlist(v, limit=6, n=220):
            if not isinstance(v, list):
                v = [v] if isinstance(v, str) and v.strip() else []
            out = []
            for x in v:
                if isinstance(x, dict):
                    x = x.get("text") or x.get("point") or ""
                t = str(x or "").strip()[:n]
                if t:
                    out.append(t)
                if len(out) >= limit:
                    break
            return out

        raw_scores = data.get("scores") if isinstance(data.get("scores"), dict) else {}
        scores = {k: _int100(raw_scores.get(k)) for k in ("grammar", "vocabulary", "fluency", "naturalness", "interaction")}
        overall = _int100(data.get("overall"))
        if overall == 0 and any(scores.values()):
            overall = int(round(sum(scores.values()) / len(scores)))
        cefr = str(data.get("cefr") or "").strip().upper()[:2]
        if cefr not in ("A1", "A2", "B1", "B2", "C1", "C2"):
            cefr = "C2" if overall >= 90 else "C1" if overall >= 80 else "B2" if overall >= 70 else "B1" if overall >= 60 else "A2" if overall >= 45 else "A1"
        rep = {
            "cefr": cefr,
            "overall": overall,
            "scores": scores,
            "summary": str(data.get("summary") or "").strip()[:800],
            "strengths": _strlist(data.get("strengths")),
            "improvements": _strlist(data.get("improvements")),
            "advice": _strlist(data.get("advice")),
            "target_level": lv.get("code") or "",
            "messages": len(user_msgs),
        }
        return json.dumps({"ok": True, "report": rep}, ensure_ascii=False)

    def set_languages(self, user_lang_id, ai_lang_id=None):
        """分别设置「我的语言」（识别/例句/提示）和「AI 回答语言」（回复/朗读/情景名）。"""
        new_user = get_language(user_lang_id)
        new_ai = get_language(ai_lang_id if ai_lang_id else self._cfg.get("language", "en"))
        old_ai = get_language(self._cfg.get("language", "en"))
        old_voice = self._cfg.get("voice")
        self._cfg["user_lang"] = new_user["id"]
        if new_ai["id"] != old_ai["id"] or old_voice not in {v["id"] for v in new_ai["voices"]}:
            vbl = self._cfg.get("voice_by_lang") or {}
            saved = vbl.get(new_ai["id"])
            valid = {v["id"] for v in new_ai["voices"]}
            self._cfg["voice"] = saved if saved in valid else _recommended_voice(self._cfg.get("style", "casual"), new_ai["id"])
            self._cfg["voice_by_lang"] = vbl
        self._cfg["language"] = new_ai["id"]
        self._cfg = _sanitize_config(self._cfg)
        self.stop_speaking()
        save_config_file(self._cfg)
        # 「我的语言 + AI 语言 + 情景」各有自己的对话线程
        self._history = self._histories.setdefault(self._hist_key(), [])
        return json.dumps({
            "ok": True, "config": self._cfg,
            "voice_changed": self._cfg.get("voice") != old_voice,
            "messages": self._history,
        }, ensure_ascii=False)

    def get_openers(self):
        """「我的语言」下，内置情景「试试这样说」的本地化开场白（用 LLM 翻译并缓存到 config）。
        缓存按「我的语言>AI回答语言」组合保存：自由对话那句「想练习说 X」里的 X 跟随 AI 回答语言。"""
        user = get_language(self._cfg.get("user_lang", "en"))
        ai = get_language(self._cfg.get("language", "en"))
        key = f"{user['id']}>{ai['id']}"
        if user["id"] == "en":
            out = {sc["id"]: sc["opener"] for sc in SCENARIOS}
            if ai["id"] != "en":
                out["0"] = f"Hi! I'd like to practice speaking {ai.get('en_name') or ai['native']} with you."
            return json.dumps({"ok": True, "openers": out}, ensure_ascii=False)
        cache = self._cfg.get("opener_i18n") or {}
        cur = dict(cache.get(key) or {})
        missing = [sc for sc in SCENARIOS if sc["id"] not in cur]
        if missing:
            items = {sc["id"]: sc["opener"] for sc in missing}
            system = (
                "Translate short English role-play opening lines into the target language for a speaking-practice app. "
                "Keep them natural, casual, one short sentence each. "
                "If a line mentions English, replace English with the language the tutor will reply in (given below). "
                "Reply with ONLY a JSON object mapping the same keys to the translated strings (no markdown fences, no extra text)."
            )
            user_msg = (f"Target language: {user['native']} ({user['name']})\n"
                        f"Language the tutor replies in: {ai['native']} ({ai['name']})\n"
                        f"Input JSON:\n" + json.dumps(items, ensure_ascii=False))
            try:
                raw = self._llm_complete(system, user_msg)
                got = _parse_json_object(raw) or {}
                for k, v in got.items():
                    if k in items and isinstance(v, str) and v.strip():
                        cur[k] = v.strip()[:200]
            except Exception:
                pass
            if cur:
                cache[key] = cur
                self._cfg["opener_i18n"] = cache
                save_config_file(self._cfg)
        return json.dumps({"ok": True, "openers": cur}, ensure_ascii=False)

    def translate_text(self, text, lang_id):
        """把一段回复文本翻译成指定语言（用于消息气泡上的「翻译」下拉）。"""
        text = (text or "").strip()
        if not text:
            return json.dumps({"ok": False, "error": "没有可翻译的内容"}, ensure_ascii=False)
        lang = get_language(lang_id)
        key = (hash(text), lang["id"])
        cached = self._trans_cache.get(key)
        if cached is None:
            system = (
                "You are a translation engine. Translate the given text into the target language, naturally and faithfully. "
                "Preserve line breaks. If a line starts with 'Fix:' keep the 'Fix:' prefix in the translation; "
                "if a line starts with 'Note:' (the explanation in the learner's native language) keep that line unchanged. "
                "Reply with ONLY the translation — no quotes, no notes, no markdown."
            )
            user = f"Target language: {lang['native']} ({lang['name']})\nText:\n{text}"
            try:
                out = (self._llm_complete(system, user) or "").strip()
            except Exception as e:
                return json.dumps({"ok": False, "error": str(e)}, ensure_ascii=False)
            if not out:
                return json.dumps({"ok": False, "error": "翻译没有返回内容"}, ensure_ascii=False)
            cached = out
            if len(self._trans_cache) > 300:
                self._trans_cache.clear()
            self._trans_cache[key] = cached
        return json.dumps({"ok": True, "translation": cached, "lang": lang["id"], "lang_name": lang["name"]}, ensure_ascii=False)

    def get_scenario_i18n(self):
        """当前练习语言下，内置情景显示名的本地化（英文/中文/粤语用内置名称，其它语种用 LLM 翻译并缓存）。"""
        lang = get_language(self._cfg.get("language", "en"))
        if lang["id"] in ("en", "zh", "yue"):
            return json.dumps({"ok": True, "names": {}}, ensure_ascii=False)
        cache = self._cfg.get("scenario_i18n") or {}
        cur = dict(cache.get(lang["id"]) or {})
        missing = [sc for sc in SCENARIOS if sc["id"] not in cur]
        if missing:
            items = {sc["id"]: sc["en"] for sc in missing}
            system = (
                "Translate these scenario names of a speaking-practice app into the target language. "
                "Give short, natural names (1-3 words) a native speaker would see in an app menu. "
                "Reply with ONLY a JSON object mapping the same keys to the translated names (no markdown, no extra text)."
            )
            user = f"Target language: {lang['native']} ({lang['name']})\nInput JSON:\n" + json.dumps(items, ensure_ascii=False)
            try:
                raw = self._llm_complete(system, user)
                got = _parse_json_object(raw) or {}
                for k, v in got.items():
                    if k in items and isinstance(v, str) and v.strip():
                        cur[k] = v.strip()[:60]
            except Exception:
                pass
            if cur:
                cache[lang["id"]] = cur
                self._cfg["scenario_i18n"] = cache
                save_config_file(self._cfg)
        return json.dumps({"ok": True, "names": cur}, ensure_ascii=False)

    def init_state(self):
        return json.dumps(
            {
                "config": self._cfg,
                "scenarios": SCENARIOS,
                "custom_scenarios": self._cfg.get("custom_scenarios", []),
                "languages": LANGUAGES,
                "voices": VOICES,
                "whisper_sizes": WHISPER_SIZES,
                "providers": PROVIDERS,
                "styles": STYLES,
                "levels": LEVELS,
                "scenario": self._scenario_id,
                "messages": self._history,
                "model": {
                    "state": "ready" if self._whisper.model is not None else ("error" if self._whisper.error else "loading"),
                    "size": self._whisper.size,
                    "device": self._whisper.device or "",
                    "msg": self._whisper.error or "",
                },
            },
            ensure_ascii=False,
        )

    def poll_events(self):
        out = []
        while True:
            try:
                out.append(EVENTS.get_nowait())
            except queue.Empty:
                break
            if len(out) >= 300:
                break
        return json.dumps(out, ensure_ascii=False)

    def save_config(self, payload):
        try:
            data = json.loads(payload) if isinstance(payload, str) else dict(payload)
        except Exception:
            return json.dumps({"ok": False, "error": "bad config"})
        old_size = self._cfg.get("whisper_size")
        old_device = self._cfg.get("whisper_device")
        for k in ("provider", "api_keys", "provider_models", "custom_base_url", "ollama_url",
                  "ollama_model", "whisper_size", "whisper_device", "voice", "rate", "sentence_gap", "autoplay", "theme", "native_lang", "style", "level", "ui_lang"):
            if k in data:
                self._cfg[k] = data[k]
        # scenario 只能通过 select_scenario 改
        self._cfg["scenario"] = self._scenario_id
        self._cfg = _sanitize_config(self._cfg)
        save_config_file(self._cfg)
        if self._cfg.get("whisper_size") != old_size or self._cfg.get("whisper_device") != old_device:
            self._whisper.reload(self._cfg["whisper_size"], self._cfg.get("whisper_device", "auto"))
        return json.dumps({"ok": True, "config": self._cfg}, ensure_ascii=False)

    def select_scenario(self, sid):
        sid = str(sid)
        if not self._find_scenario(sid):
            sid = "0"
        self._scenario_id = sid
        self._cfg["scenario"] = sid
        save_config_file(self._cfg)
        # 每个「语种:情景」有自己的对话线程，切换时加载对应历史（不再清空）
        self._history = self._histories.setdefault(self._hist_key(), [])
        self.stop_speaking()
        return json.dumps({"ok": True, "scenario": sid, "messages": self._history}, ensure_ascii=False)

    # ---------- 自定义情景 ----------
    def save_custom_scenario(self, payload):
        try:
            data = json.loads(payload) if isinstance(payload, str) else dict(payload)
        except Exception:
            return json.dumps({"ok": False, "error": "bad data"}, ensure_ascii=False)
        name = str(data.get("name", "")).strip()[:20]
        if not name:
            return json.dumps({"ok": False, "error": "请填写情景名称"}, ensure_ascii=False)
        desc = str(data.get("desc", "")).strip()[:160]
        role = str(data.get("role", "")).strip()[:800]
        if not role:
            role = (desc or name) + " Start a natural English conversation for this scenario and stay in character."
        item = {
            "name": name,
            "en": str(data.get("en", "")).strip()[:32] or "Custom",
            "icon": (str(data.get("icon", "")).strip() or "💬")[:8],
            "desc": desc or ("自定义情景：" + name),
            "opener": str(data.get("opener", "")).strip()[:200],
            "role": role,
        }
        customs = self._cfg.setdefault("custom_scenarios", [])
        sid = str(data.get("id", "") or "")
        existing = next((c for c in customs if c.get("id") == sid), None)
        if existing:
            existing.update(item)
            sid = existing["id"]
        else:
            sid = "c_" + format(int(time.time() * 1000), "x")
            while any(c.get("id") == sid for c in customs):
                sid += "x"
            item["id"] = sid
            item["tint"] = SCENARIO_TINTS[len(customs) % len(SCENARIO_TINTS)]
            customs.append(item)
        save_config_file(self._cfg)
        return json.dumps({"ok": True, "id": sid, "custom_scenarios": customs}, ensure_ascii=False)

    def delete_custom_scenario(self, sid):
        sid = str(sid or "")
        customs = self._cfg.get("custom_scenarios", [])
        new_list = [c for c in customs if c.get("id") != sid]
        if len(new_list) == len(customs):
            return json.dumps({"ok": False, "error": "没有这个情景"}, ensure_ascii=False)
        self._cfg["custom_scenarios"] = new_list
        # 同时删除该自定义情景在所有语种下的对话历史
        for k in list(self._histories.keys()):
            if k.endswith(":" + sid):
                self._histories.pop(k, None)
        _save_histories(self._histories)
        switched = False
        if self._scenario_id == sid:
            self._scenario_id = "0"
            self._cfg["scenario"] = "0"
            self._history = self._histories.setdefault(self._hist_key(), [])
            self.stop_speaking()
            switched = True
        save_config_file(self._cfg)
        return json.dumps({"ok": True, "custom_scenarios": new_list, "switched": switched,
                           "scenario": self._scenario_id, "messages": self._history}, ensure_ascii=False)

    def generate_scenario(self, idea):
        """用当前配置的 AI（DeepSeek / Ollama / 等）按内置情景的格式生成一个自定义情景设定。"""
        idea = (idea or "").strip()
        if not idea:
            return json.dumps({"ok": False, "error": "先输入一句场景想法，比如「去银行开户」"}, ensure_ascii=False)
        lang = get_language(self._cfg.get("user_lang", "en"))
        system = (
            f"You design role-play scenarios for a {lang['native']} speaking-practice app for Chinese learners. "
            "The scenario is played between an AI tutor and the learner. "
            "Given the learner's idea, reply with ONLY a JSON object (no markdown fences, no extra text) with these keys:\n"
            '{"name": "中文短名，2-8个字", "en": "Short English name (2-4 words)", "icon": "一个最贴切的 emoji", '
            '"desc": "中文一句话介绍：你扮演谁、老师扮演谁、练习什么（20-45字）", '
            f'"opener": "The learner\'s natural opening line IN {lang["native"]} (one short sentence)", '
            '"role": "English role-play prompt for the AI tutor: who it plays, what to ask or talk about, 2-3 sentences. '
            'Example: You are a friendly barista at a coffee shop. The learner is a customer ordering a drink. Ask about size, hot or iced, milk, and take the order naturally."}'
        )
        try:
            raw = self._llm_complete(system, "场景想法：" + idea[:200])
        except Exception as e:
            return json.dumps({"ok": False, "error": str(e)}, ensure_ascii=False)
        data = _parse_json_object(raw)
        if not data:
            return json.dumps({"ok": False, "error": "AI 返回格式不对，请再试一次，或直接手动填写"}, ensure_ascii=False)
        out = {
            "name": str(data.get("name", "")).strip()[:20] or idea[:12],
            "en": str(data.get("en", "")).strip()[:32],
            "icon": (str(data.get("icon", "")).strip() or "💬")[:8],
            "desc": str(data.get("desc", "")).strip()[:160],
            "opener": str(data.get("opener", "")).strip()[:200],
            "role": str(data.get("role", "")).strip()[:800],
        }
        return json.dumps({"ok": True, "scenario": out}, ensure_ascii=False)

    def _http(self, which="aux"):
        """复用的 HTTP 会话（keep-alive）：同一条连接反复请求，省去每轮 TLS 握手时间。"""
        import requests
        s = self._http_sessions.get(which)
        if s is None:
            s = requests.Session()
            self._http_sessions[which] = s
        return s

    def _llm_complete(self, system, user):
        """一次性（非流式）LLM 调用：用于生成情景设定等小任务，跟随当前配置的服务商。"""
        import requests

        cfg = self._cfg
        prov = PROVIDER_MAP.get(cfg.get("provider"), PROVIDER_MAP["deepseek"])

        def _detail(resp):
            try:
                e = resp.json().get("error")
                if isinstance(e, dict):
                    return e.get("message", "")
                if isinstance(e, str):
                    return e
            except Exception:
                pass
            return ""

        if prov["kind"] == "ollama":
            base = (cfg.get("ollama_url") or "http://127.0.0.1:11434").rstrip("/")
            model = (cfg.get("ollama_model") or "qwen2.5:3b").strip()
            try:
                r = self._http("aux").post(
                    base + "/api/chat",
                    json={"model": model, "messages": [
                        {"role": "system", "content": system},
                        {"role": "user", "content": user},
                    ], "stream": False},
                    timeout=180,
                )
            except requests.exceptions.ConnectionError:
                raise RuntimeError("连不上 Ollama（" + base + "），请确认 Ollama 已启动")
            if r.status_code != 200:
                raise RuntimeError(f"Ollama 请求失败（HTTP {r.status_code}），请确认模型「{model}」已下载")
            return ((r.json().get("message") or {}).get("content") or "")

        name = prov["name"]
        key = (cfg.get("api_keys") or {}).get(prov["id"], "").strip()
        if not key and prov["id"] != "custom":
            raise RuntimeError(f"还没有填写 {name} 的 API Key，请先在「设置」里填写")
        model = (cfg.get("provider_models") or {}).get(prov["id"], "").strip()
        if not model:
            model = prov["models"][0] if prov["models"] else ""
        if not model:
            raise RuntimeError(f"请先在「设置」里填写 {name} 的模型名")

        if prov["kind"] == "anthropic":
            r = self._http("aux").post(
                prov["base_url"].rstrip("/") + "/v1/messages",
                headers={"x-api-key": key, "anthropic-version": "2023-06-01", "content-type": "application/json"},
                json={"model": model, "max_tokens": 1000, "system": system,
                      "messages": [{"role": "user", "content": user}]},
                timeout=120,
            )
            if r.status_code != 200:
                d = _detail(r)
                raise RuntimeError(f"{name} 请求失败（HTTP {r.status_code}）{('：' + d) if d else ''}")
            return "".join(p.get("text", "") for p in (r.json().get("content") or []) if isinstance(p, dict))

        base = (prov.get("base_url") or cfg.get("custom_base_url") or "").strip().rstrip("/")
        if not base:
            raise RuntimeError("请先在「设置」里填写接口地址（Base URL）")
        headers = {"Content-Type": "application/json"}
        if key:
            headers["Authorization"] = f"Bearer {key}"
        r = self._http("aux").post(
            base + "/chat/completions",
            headers=headers,
            json={"model": model, "stream": False, "messages": [
                {"role": "system", "content": system},
                {"role": "user", "content": user},
            ]},
            timeout=120,
        )
        if r.status_code != 200:
            if r.status_code == 401:
                raise RuntimeError(f"{name} API Key 无效，请在「设置」里检查")
            if r.status_code == 402:
                raise RuntimeError(f"{name} 账户余额不足，请到官网充值")
            d = _detail(r)
            raise RuntimeError(f"{name} 请求失败（HTTP {r.status_code}）{('：' + d) if d else ''}")
        try:
            return r.json()["choices"][0]["message"]["content"] or ""
        except Exception:
            return ""

    def clear_chat(self):
        self._history.clear()
        self._save_history()   # 只有手动「清空对话」才会清掉已保存的历史
        self.stop_speaking()
        return json.dumps({"ok": True})

    def send_text(self, text):
        text = (text or "").strip()
        if not text:
            return json.dumps({"ok": False})
        self.stop_speaking()
        threading.Thread(target=self._respond, args=(text,), daemon=True).start()
        return json.dumps({"ok": True})

    def start_record(self):
        if self._recorder.recording:
            return json.dumps({"ok": True})
        self.stop_speaking()
        try:
            self._recorder.start()
            emit("recording", on=True)
            return json.dumps({"ok": True})
        except Exception as e:
            return json.dumps({"ok": False, "error": str(e)}, ensure_ascii=False)

    def stop_record(self):
        if not self._recorder.recording:
            return json.dumps({"ok": False})
        audio = self._recorder.stop()
        emit("recording", on=False)
        if audio is not None:
            threading.Thread(target=self._pipeline_audio, args=(audio,), daemon=True).start()
        return json.dumps({"ok": True})

    def stop_speaking(self):
        self._tts_gen += 1
        emit("tts_stop")
        return json.dumps({"ok": True})

    def replay(self, text):
        text = (text or "").strip()
        if not text:
            return json.dumps({"ok": False})
        self._tts_gen += 1
        gen = self._tts_gen
        emit("tts_stop")
        clean = tts_clean(text, self._cfg.get("language", "en"))
        q = queue.Queue()
        for sent in split_sentences(clean):
            q.put(sent)
        q.put(None)
        threading.Thread(target=self._tts_worker, args=(q, gen, False), daemon=True).start()
        return json.dumps({"ok": True})

    # ---------- 外部链接 / Ollama 状态 / 下载模型 ----------
    def open_url(self, url):
        url = (url or "").strip()
        if url.startswith(("http://", "https://")):
            try:
                import webbrowser
                webbrowser.open(url)
            except Exception:
                pass
        return json.dumps({"ok": True})

    def ollama_status(self):
        import requests

        base = (self._cfg.get("ollama_url") or "http://127.0.0.1:11434").rstrip("/")
        try:
            r = requests.get(base + "/api/tags", timeout=3)
            r.raise_for_status()
            data = r.json() or {}
            models = [
                {"name": m.get("name", ""), "size": int(m.get("size") or 0)}
                for m in data.get("models", [])
                if m.get("name")
            ]
            version = ""
            try:
                version = requests.get(base + "/api/version", timeout=2).json().get("version", "")
            except Exception:
                pass
            return json.dumps({"ok": True, "models": models, "version": version}, ensure_ascii=False)
        except Exception as e:
            return json.dumps({"ok": False, "error": str(e)}, ensure_ascii=False)

    def ollama_pull(self, model):
        model = (model or "").strip()
        if not model:
            return json.dumps({"ok": False, "error": "先填写模型名称"}, ensure_ascii=False)
        if getattr(self, "_pulling", False):
            return json.dumps({"ok": False, "error": "已有模型正在下载中，请稍候"}, ensure_ascii=False)
        self._pulling = True
        threading.Thread(target=self._ollama_pull_worker, args=(model,), daemon=True).start()
        return json.dumps({"ok": True})

    def _ollama_pull_worker(self, model):
        import requests

        base = (self._cfg.get("ollama_url") or "http://127.0.0.1:11434").rstrip("/")
        last_emit = 0.0
        emit("ollama_pull", model=model, status="连接 Ollama…", pct=0, done=False)
        try:
            r = requests.post(
                base + "/api/pull",
                json={"model": model, "stream": True},
                stream=True,
                timeout=(5, 3600),
            )
            if r.status_code != 200:
                msg = f"HTTP {r.status_code}"
                try:
                    msg = r.json().get("error", msg)
                except Exception:
                    pass
                emit("ollama_pull", model=model, status="", pct=0, done=True, error="下载失败：" + str(msg))
                return
            for line in r.iter_lines():
                if not line:
                    continue
                try:
                    d = json.loads(line.decode("utf-8", errors="replace"))
                except Exception:
                    continue
                if d.get("error"):
                    emit("ollama_pull", model=model, status="", pct=0, done=True, error="下载失败：" + str(d["error"]))
                    return
                status = d.get("status", "")
                if status == "success":
                    emit("ollama_pull", model=model, status="success", pct=100, done=True)
                    return
                total = int(d.get("total") or 0)
                completed = int(d.get("completed") or 0)
                now = time.time()
                if now - last_emit > 0.25:
                    last_emit = now
                    if total >= 1000000:
                        pct = int(completed * 100 / total)
                        emit("ollama_pull", model=model, status=status, pct=pct, completed=completed, total=total, done=False)
                    else:
                        # 小层 / manifest / 校验等收尾步骤：不动进度条（pct=-1），只更新文字
                        emit("ollama_pull", model=model, status=status, pct=-1, total=0, done=False)
            emit("ollama_pull", model=model, status="success", pct=100, done=True)
        except requests.exceptions.ConnectionError:
            emit("ollama_pull", model=model, status="", pct=0, done=True,
                 error="连不上 Ollama（" + base + "），请确认 Ollama 已启动")
        except Exception as e:
            emit("ollama_pull", model=model, status="", pct=0, done=True, error="下载失败：" + str(e))
        finally:
            self._pulling = False

    # ---------- 窗口控制 ----------
    def minimize_window(self):
        if self._window:
            self._window.minimize()
        return json.dumps({"ok": True})

    def toggle_maximize(self):
        if self._window:
            try:
                if getattr(self, "_maximized", False):
                    self._window.restore()
                    self._maximized = False
                else:
                    self._window.maximize()
                    self._maximized = True
            except Exception:
                pass
        return json.dumps({"ok": True})

    def close_window(self):
        if self._window:
            self._window.destroy()
        return json.dumps({"ok": True})

    # ---------- 对话流程 ----------
    def _system_prompt(self):
        ai = get_language(self._cfg.get("language", "en"))
        user = get_language(self._cfg.get("user_lang", ai["id"]))
        native = get_language(self._cfg.get("native_lang", "zh"))
        native_en = native.get("en_name") or native["native"]
        sc = self._find_scenario(self._scenario_id) or SCENARIOS[0]
        if sc["id"] == "0" or sc.get("voice_only"):
            role = FREE_ROLE.format(lang=ai["native"], native=native_en)
        else:
            role = sc["role"] + " Stay in character as this role."
        rules = (
            f"Always answer in {ai['native']} ({ai['name']}) in every reply; "
            f"the whole conversation is in {ai['native']}."
        )
        if user["id"] != ai["id"]:
            rules += (
                f" This is a bilingual practice: the learner talks to you in {user['native']} ({user['name']}) "
                f"and wants to see how it is said in {ai['native']} ({ai['name']}). Always reply in {ai['native']}; "
                f"do NOT ask the learner to speak {ai['native']} and do NOT comment on which language they used — just respond naturally to what they said. "
                f"In the 'Fix:' line (only if the learner's own sentence has a mistake) correct their {user['native']} sentence; "
                f"do not translate it there — any {ai['native']} wording goes in your reply."
            )
        if self._cfg.get("style") == "custom":
            cs = self._cfg.get("custom_style") or {}
            style_prompt = (cs.get("prompt") or "").strip() or STYLES[0]["prompt"]
            style_name = (cs.get("name") or "").strip()
            style_line = "Speaking style — " + (("(" + style_name + ") " if style_name else "") + style_prompt)
        else:
            style = STYLE_MAP.get(self._cfg.get("style", "casual"), STYLES[0])
            style_line = "Speaking style — " + style["prompt"]
        lv = LEVEL_MAP.get(self._cfg.get("level", "auto"), LEVELS[0])
        level_line = ("\n\nDifficulty level — " + lv["prompt"]) if lv.get("prompt") else ""
        return (role + "\n\n" + rules + "\n\n" + CORRECTION_RULES.format(native=native_en)
                + "\n\n" + style_line + level_line)

    def _pipeline_audio(self, audio):
        import numpy as np

        emit("status", state="transcribing")
        n = len(audio)
        rms = float(np.sqrt(np.mean(np.square(audio)))) if n else 0.0
        if n < SAMPLE_RATE * 0.35 or rms < 0.0025:
            emit("status", state="idle")
            emit("toast", text="没有听到声音，再试一次吧", kind="warn")
            return
        try:
            lang_code = get_language(self._cfg.get("user_lang", self._cfg.get("language", "en")))["whisper"]
            text = self._whisper.transcribe(audio, lang_code)
        except Exception as e:
            emit("status", state="idle")
            emit("toast", text="语音识别失败：" + str(e), kind="error")
            return
        if not text:
            emit("status", state="idle")
            emit("toast", text="没听清，请再说一次", kind="warn")
            return
        self._respond(text)

    def _respond(self, text):
        text = (text or "").strip()
        if not text:
            return
        self._history.append({"role": "user", "content": text})
        self._save_history()
        emit("user_message", text=text)

        # 每轮回复启动一个 TTS worker：边生成边把完整句子送去合成
        self._tts_gen += 1
        gen = self._tts_gen
        tts_q = queue.Queue()
        threading.Thread(target=self._tts_worker, args=(tts_q, gen, True), daemon=True).start()

        emit("status", state="thinking")
        emit("assistant_start")
        full = ""
        pending = ""
        try:
            for delta in self._chat_stream():
                full += delta
                pending += delta
                emit("assistant_delta", d=delta)
                while True:
                    m = _SENT_END_RE.search(pending)
                    if not m:
                        break
                    sent = pending[: m.end()].strip()
                    pending = pending[m.end():]
                    if sent:
                        # 每句单独合成：前端会裁掉每句首尾静音，并按固定短间隔（SENTENCE_GAP_SEC）无缝衔接，
                        # 句间停顿因此可控（不再受微软引擎默认长停顿影响）
                        tts_q.put(sent)
        except Exception as e:
            if gen == self._tts_gen:
                self._tts_gen += 1  # 取消本轮 TTS
            tts_q.put(None)
            if full.strip():
                self._history.append({"role": "assistant", "content": full})
                self._save_history()
                emit("assistant_done", text=full)
            else:
                emit("assistant_done", text="", error=True)
            emit("status", state="idle")
            emit("toast", text=str(e), kind="error")
            return

        if pending.strip():
            tts_q.put(pending.strip())
        tts_q.put(None)

        self._history.append({"role": "assistant", "content": full})
        if len(self._history) > MAX_HISTORY * 2:
            del self._history[: len(self._history) - MAX_HISTORY * 2]   # 原地裁剪，保持与 _histories 同一列表
        self._save_history()
        emit("assistant_done", text=full)

    def _chat_stream(self):
        import requests

        cfg = self._cfg
        prov = PROVIDER_MAP.get(cfg.get("provider"), PROVIDER_MAP["deepseek"])
        messages = [{"role": "system", "content": self._system_prompt()}] + self._history[-MAX_HISTORY:]

        # ---------- Ollama 本地模型 ----------
        if prov["kind"] == "ollama":
            base = (cfg.get("ollama_url") or "http://127.0.0.1:11434").rstrip("/")
            model = (cfg.get("ollama_model") or "qwen2.5:3b").strip()
            try:
                r = self._http("chat").post(
                    base + "/api/chat",
                    json={"model": model, "messages": messages, "stream": False},
                    timeout=300,
                )
            except requests.exceptions.ConnectionError:
                raise RuntimeError("连不上 Ollama（" + base + "），请确认 Ollama 已启动")
            if r.status_code != 200:
                raise RuntimeError(f"Ollama 请求失败（HTTP {r.status_code}），请确认模型「{model}」已下载")
            text = r.json().get("message", {}).get("content", "")
            if text:
                yield text
            return

        # ---------- 云端 API（各家 Key 分开存） ----------
        name = prov["name"]
        key = (cfg.get("api_keys") or {}).get(prov["id"], "").strip()
        if not key and prov["id"] != "custom":
            raise RuntimeError(f"还没有填写 {name} 的 API Key，请点左下角「设置」填写")
        model = (cfg.get("provider_models") or {}).get(prov["id"], "").strip()
        if not model:
            model = prov["models"][0] if prov["models"] else ""
        if not model:
            raise RuntimeError(f"请先在「设置」里填写 {name} 的模型名")

        def _err_detail(resp):
            try:
                e = resp.json().get("error")
                if isinstance(e, dict):
                    return e.get("message", "")
                if isinstance(e, str):
                    return e
            except Exception:
                pass
            return ""

        if prov["kind"] == "anthropic":
            # Anthropic 原生 Messages API（与 OpenAI 格式不同）
            r = self._http("chat").post(
                prov["base_url"].rstrip("/") + "/v1/messages",
                headers={
                    "x-api-key": key,
                    "anthropic-version": "2023-06-01",
                    "content-type": "application/json",
                },
                json={
                    "model": model,
                    "max_tokens": 1024,
                    "system": self._system_prompt(),
                    "messages": list(self._history[-MAX_HISTORY:]),
                    "stream": True,
                },
                timeout=120,
                stream=True,
            )
            if r.status_code != 200:
                if r.status_code == 401:
                    raise RuntimeError(f"{name} API Key 无效，请在「设置」里检查")
                detail = _err_detail(r)
                raise RuntimeError(f"{name} 请求失败（HTTP {r.status_code}）{('：' + detail) if detail else ''}")
            for line in r.iter_lines():
                if not line:
                    continue
                line = line.decode("utf-8", errors="replace")
                if not line.startswith("data: "):
                    continue
                try:
                    d = json.loads(line[6:])
                except Exception:
                    continue
                if d.get("type") == "content_block_delta":
                    text = (d.get("delta") or {}).get("text", "")
                    if text:
                        yield text
            return

        # OpenAI 兼容格式：DeepSeek / OpenAI / Gemini / 通义千问 / Kimi / 智谱 / 硅基流动 / 自定义
        base = (prov.get("base_url") or cfg.get("custom_base_url") or "").strip().rstrip("/")
        if not base:
            raise RuntimeError("请先在「设置」里填写接口地址（Base URL）")
        headers = {"Content-Type": "application/json"}
        if key:
            headers["Authorization"] = f"Bearer {key}"
        r = self._http("chat").post(
            base + "/chat/completions",
            headers=headers,
            json={"model": model, "messages": messages, "stream": True},
            timeout=120,
            stream=True,
        )
        if r.status_code != 200:
            if r.status_code == 401:
                raise RuntimeError(f"{name} API Key 无效，请在「设置」里检查")
            if r.status_code == 402:
                raise RuntimeError(f"{name} 账户余额不足，请到官网充值")
            if r.status_code == 404:
                raise RuntimeError(f"{name} 找不到模型「{model}」或接口地址不对（HTTP 404）")
            if r.status_code == 429:
                raise RuntimeError(f"{name} 请求太频繁或额度用完了（HTTP 429）")
            detail = _err_detail(r)
            raise RuntimeError(f"{name} 请求失败（HTTP {r.status_code}）{('：' + detail) if detail else ''}")
        for line in r.iter_lines():
            if not line:
                continue
            line = line.decode("utf-8", errors="replace")
            if not line.startswith("data: "):
                continue
            data = line[6:]
            if data == "[DONE]":
                break
            try:
                delta = json.loads(data)["choices"][0]["delta"].get("content", "")
            except Exception:
                continue
            if delta:
                yield delta

    # ---------- TTS ----------
    def _tts_worker(self, q, gen, auto):
        seq = 0
        sent = 0
        try:
            while True:
                item = q.get()
                if item is None:
                    break
                if gen != self._tts_gen:
                    break
                clean = tts_clean(item, self._cfg.get("language", "en"))
                if not clean:
                    continue
                try:
                    audio = self._tts.synth(
                        clean,
                        self._cfg.get("voice", "en-US-AriaNeural"),
                        int(self._cfg.get("rate", 15)),
                    )
                except Exception as e:
                    emit("toast", text="语音合成失败：" + str(e), kind="warn")
                    continue
                if gen != self._tts_gen:
                    break
                if audio:
                    emit("tts_audio", b64=base64.b64encode(audio).decode("ascii"), seq=seq, auto=auto)
                    seq += 1
                    sent += 1
        finally:
            if gen == self._tts_gen:
                emit("tts_done", sent=sent)


def create_app():
    import webview
    from pathlib import Path

    api = App()
    window = webview.create_window(
        "EN Speak · 多语种口语陪练",
        url=Path(UI_PATH).as_uri(),
        js_api=api,
        width=1200,
        height=800,
        min_size=(940, 640),
        frameless=True,
        background_color="#f4f5fa",
        text_select=True,
    )
    api._window = window
    return window, api


def main():
    import ctypes
    import webview

    # 允许 WebView2 自动播放语音（直接运行 app.py 时也生效；run_desktop.bat 里也设置了）
    os.environ.setdefault("WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS", "--autoplay-policy=no-user-gesture-required")
    # 国内下载 Whisper 模型默认走 hf-mirror 镜像（可用环境变量覆盖）
    os.environ.setdefault("HF_ENDPOINT", "https://hf-mirror.com")
    # 指定 AppUserModelID：让 Windows 任务栏用窗口自己的图标（否则 python/pythonw 启动时会显示 Python 图标）
    try:
        ctypes.windll.shell32.SetCurrentProcessExplicitAppUserModelID("ENSpeak.Desktop.1")
    except Exception:
        pass
    window, api = create_app()
    icon = ICON_PATH if os.path.isfile(ICON_PATH) else None
    webview.start(gui="edgechromium", icon=icon)


if __name__ == "__main__":
    main()
