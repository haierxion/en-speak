@echo off
chcp 65001 >nul
cd /d "%~dp0"

:: 用本目录的虚拟环境打包（没有就先运行一次 run_desktop.bat 安装依赖）
set "PY=.venv\Scripts\python.exe"
if not exist "%PY%" (
    echo 找不到虚拟环境，请先运行一次 run_desktop.bat 安装依赖。
    pause
    exit /b 1
)

"%PY%" -m pip show pyinstaller >nul 2>nul
if errorlevel 1 (
    echo 正在安装 PyInstaller...
    "%PY%" -m pip install pyinstaller -i https://pypi.tuna.tsinghua.edu.cn/simple
)

"%PY%" -m PyInstaller --noconfirm --clean ENSpeak.spec
if errorlevel 1 (
    echo 打包失败，请查看上面的错误信息。
    pause
    exit /b 1
)
echo.
echo 打包完成：dist\ENSpeak\ENSpeak.exe（整个 dist\ENSpeak 文件夹即可分发）
echo 提示：config.json 内含 API Key，分发时不要带上它。
pause
