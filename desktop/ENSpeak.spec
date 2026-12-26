# -*- mode: python ; coding: utf-8 -*-
"""
EN Speak 桌面版 —— PyInstaller 打包配置（onedir 目录形式）

用法（在 desktop 目录下，用装好依赖的 Python 环境）：
    python -m PyInstaller --noconfirm --clean ENSpeak.spec

产物：dist/ENSpeak/ENSpeak.exe（整个 dist/ENSpeak 文件夹即可分发）
说明：默认会把 NVIDIA CUDA 运行库（~900MB）打进包里，让 Whisper 有 N 卡时走 GPU。
      没有 N 卡 / 想发小包：把下面 INCLUDE_CUDA 改成 False，体积可降到 ~300MB（CPU 识别）。
"""
import os
import site
from PyInstaller.utils.hooks import collect_all

INCLUDE_CUDA = os.environ.get("ENSPEAK_NO_CUDA") != "1"   # 设 ENSPEAK_NO_CUDA=1 可打 CPU 精简版

SPEC_DIR = os.path.dirname(os.path.abspath(SPEC))


def _find_site_packages():
    import sysconfig
    cands = []
    try:
        cands += list(site.getsitepackages())
    except Exception:
        pass
    try:
        cands.append(sysconfig.get_paths()["purelib"])
    except Exception:
        pass
    for c in cands:
        if os.path.isdir(os.path.join(c, "nvidia")) or os.path.isdir(os.path.join(c, "webview")):
            return c
    return cands[0]


SP = _find_site_packages()
print("site-packages:", SP)

datas = [
    (os.path.join(SPEC_DIR, "ui"), "ui"),
    (os.path.join(SPEC_DIR, "assets"), "assets"),
]
binaries = []
hiddenimports = [
    "clr",
    "webview.platforms.edgechromium",
    "webview.platforms.winforms",
]

# 带数据文件 / 原生 DLL 的依赖
for pkg in ("webview", "sounddevice", "faster_whisper", "ctranslate2",
            "onnxruntime", "av", "tokenizers", "huggingface_hub", "pythonnet", "clr_loader"):
    try:
        d, b, h = collect_all(pkg)
        datas += d
        binaries += b
        hiddenimports += h
    except Exception as e:
        print("collect_all skip", pkg, e)

if INCLUDE_CUDA:
    for sub in ("nvidia/cublas/bin", "nvidia/cuda_nvrtc/bin", "nvidia/cudnn/bin"):
        p = os.path.join(SP, *sub.split("/"))
        if os.path.isdir(p):
            binaries.append((p, os.path.join(*sub.split("/"))))
        else:
            print("CUDA dir not found (skip):", p)

a = Analysis(
    ["app.py"],
    pathex=[SPEC_DIR],
    binaries=binaries,
    datas=datas,
    hiddenimports=hiddenimports,
    hookspath=[],
    hooksconfig={},
    runtime_hooks=[],
    excludes=["tkinter", "PIL", "PyQt5", "PySide6", "matplotlib", "pandas", "scipy"],
    noarchive=False,
)
pyz = PYZ(a.pure)

exe = EXE(
    pyz,
    a.scripts,
    [],
    exclude_binaries=True,
    name="ENSpeak",
    debug=False,
    bootloader_ignore_signals=False,
    strip=False,
    upx=False,
    console=False,
    disable_windowed_traceback=False,
    icon=os.path.join(SPEC_DIR, "assets", "icon.ico"),
)

coll = COLLECT(
    exe,
    a.binaries,
    a.datas,
    strip=False,
    upx=False,
    upx_exclude=[],
    name="ENSpeak",
)
