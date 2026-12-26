@echo off
chcp 65001 >nul
cd /d "%~dp0"

:: 国内访问 HuggingFace 慢，走镜像
set HF_ENDPOINT=https://hf-mirror.com
:: 允许 WebView2 自动播放语音（老师回复自动朗读）
set WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS=--autoplay-policy=no-user-gesture-required

if not exist ".venv\Scripts\python.exe" (
  echo [首次运行] 正在创建虚拟环境并安装依赖（约 2-5 分钟）...
  py -3.13 -m venv .venv
  ".venv\Scripts\python.exe" -m pip install --upgrade pip -i https://pypi.tuna.tsinghua.edu.cn/simple
  ".venv\Scripts\python.exe" -m pip install -r requirements.txt -i https://pypi.tuna.tsinghua.edu.cn/simple
)

:: 兜底：确认 pywebview 已安装
".venv\Scripts\python.exe" -c "import webview" 2>nul
if errorlevel 1 (
  echo 正在安装桌面窗口依赖 pywebview...
  ".venv\Scripts\python.exe" -m pip install pywebview -i https://pypi.tuna.tsinghua.edu.cn/simple
)

:: 用 pythonw 启动（无黑色控制台窗口，任务栏显示应用自己的麦克风图标）
start "" ".venv\Scripts\pythonw.exe" app.py
