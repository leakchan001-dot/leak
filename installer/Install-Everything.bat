@echo off
setlocal EnableExtensions EnableDelayedExpansion
title Installing FFmpeg, Whisper and HyperFrames
color 0F
echo ============================================================
echo   One-click installer: FFmpeg + Whisper + HyperFrames
echo   Uses official sources only. Please keep this window open.
echo   It can take 20-40 minutes. Your PC may ask "Allow changes?"
echo   - click Yes when it does.
echo ============================================================
echo.

set "TOOLS=C:\Tools"
if not exist "%TOOLS%" mkdir "%TOOLS%"
set "LOG=%TOOLS%\install-results.txt"
echo Install results - %DATE% %TIME% > "%LOG%"

where winget >nul 2>nul
if errorlevel 1 (
  echo [PROBLEM] Windows' "App Installer" ^(winget^) is missing.
  echo Open the Microsoft Store, search "App Installer", install it, then run this file again.
  pause
  exit /b 1
)

echo.
echo STEP 1 of 7: Installing FFmpeg ^(video and audio converter^)...
winget install --id Gyan.FFmpeg -e --accept-package-agreements --accept-source-agreements

echo.
echo STEP 2 of 7: Installing Python 3.12 ^(needed by Whisper^)...
winget install --id Python.Python.3.12 -e --accept-package-agreements --accept-source-agreements

echo.
echo STEP 3 of 7: Installing Node.js ^(needed by HyperFrames^)...
winget install --id OpenJS.NodeJS.LTS -e --accept-package-agreements --accept-source-agreements

call :refreshpath

rem ---- find Python 3.12 ----
set "PYEXE="
if exist "%LOCALAPPDATA%\Programs\Python\Python312\python.exe" set "PYEXE=%LOCALAPPDATA%\Programs\Python\Python312\python.exe"
if not defined PYEXE if exist "%ProgramFiles%\Python312\python.exe" set "PYEXE=%ProgramFiles%\Python312\python.exe"
if not defined PYEXE (
  for /f "delims=" %%p in ('py -3.12 -c "import sys;print(sys.executable)" 2^>nul') do set "PYEXE=%%p"
)
if not defined PYEXE (
  echo [PROBLEM] Python was not found after installing. Restart your PC and run this file again.
  echo Python: NOT FOUND >> "%LOG%"
  pause
  exit /b 1
)
echo Using Python at: %PYEXE%
"%PYEXE%" -m pip install --upgrade pip --quiet

echo.
echo STEP 4 of 7: Installing PyTorch with graphics-card support...
"%PYEXE%" -m pip install --upgrade torch --index-url https://download.pytorch.org/whl/cu126
set "DEVICE=cpu"
call :gputest
if "!GPU_OK!"=="0" (
  echo Your GTX 1050 did not work with that version. Trying an older official version made for older cards...
  "%PYEXE%" -m pip install --force-reinstall "torch<2.8" --index-url https://download.pytorch.org/whl/cu118
  call :gputest
)
if "!GPU_OK!"=="1" (
  set "DEVICE=cuda"
  echo Graphics card works with Whisper. 
) else (
  echo Graphics card could not be used - Whisper will use the processor ^(slower, but works^).
)

echo.
echo STEP 5 of 7: Installing Whisper ^(speech to text^) and downloading the "small" model...
"%PYEXE%" -m pip install --upgrade openai-whisper
"%PYEXE%" -c "import whisper; whisper.load_model('small', device='cpu'); print('Model downloaded')"

echo.
echo STEP 6 of 7: Installing HyperFrames and making a test video...
pushd "%TOOLS%"
if not exist "%TOOLS%\my-video\index.html" call npx --yes hyperframes init my-video --non-interactive --skip-skills
if exist "%TOOLS%\my-video\index.html" (
  pushd "%TOOLS%\my-video"
  call npx --yes hyperframes render -o "%TOOLS%\hyperframes-test.mp4" --quality draft
  popd
)
popd

echo.
echo STEP 7 of 7: Testing everything...
echo.
echo ---------------- TEST RESULTS ----------------
echo ---------------- TEST RESULTS ---------------- >> "%LOG%"

ffmpeg -version >nul 2>nul
if errorlevel 1 (call :result FAIL "FFmpeg") else (call :result PASS "FFmpeg")

node -v >nul 2>nul
if errorlevel 1 (call :result FAIL "Node.js") else (for /f %%v in ('node -v') do call :result PASS "Node.js %%v")

if "%DEVICE%"=="cuda" (call :result PASS "Graphics card for Whisper - GTX 1050") else (call :result INFO "Whisper will use the processor, not the graphics card")

rem ---- make a spoken test file with Windows' built-in voice, then transcribe it ----
set "WAV=%TOOLS%\whisper-test.wav"
powershell -NoProfile -Command "Add-Type -AssemblyName System.Speech; $s=New-Object System.Speech.Synthesis.SpeechSynthesizer; $s.SetOutputToWaveFile('%WAV%'); $s.Speak('Hello. This is a test of Whisper on my computer.'); $s.Dispose()"
if exist "%TOOLS%\whisper-test.txt" del "%TOOLS%\whisper-test.txt"
"%PYEXE%" -m whisper "%WAV%" --model small --device %DEVICE% --fp16 False --language en --output_format txt --output_dir "%TOOLS%"
findstr /i "test" "%TOOLS%\whisper-test.txt" >nul 2>nul
if errorlevel 1 (call :result FAIL "Whisper") else (call :result PASS "Whisper - heard the test sentence correctly")

if exist "%TOOLS%\hyperframes-test.mp4" (call :result PASS "HyperFrames - test video saved as C:\Tools\hyperframes-test.mp4") else (call :result FAIL "HyperFrames")

rem ---- create a drag-and-drop transcriber ----
> "%TOOLS%\Transcribe - drop a video or audio file here.bat" (
  echo @echo off
  echo echo Transcribing %%~nx1 ... please wait.
  echo "%PYEXE%" -m whisper "%%~1" --model small --device %DEVICE% --fp16 False --output_dir "%%~dp1"
  echo echo.
  echo echo Done. The text and subtitle files are next to your original file.
  echo pause
)

echo ----------------------------------------------
echo.
echo All done. Results are saved in C:\Tools\install-results.txt
echo.
echo HOW TO USE WHISPER: drag any video or audio file onto
echo   "C:\Tools\Transcribe - drop a video or audio file here.bat"
echo The text and subtitles appear next to the original file.
echo.
pause
exit /b 0

:result
echo   [%~1] %~2
echo   [%~1] %~2 >> "%LOG%"
exit /b 0

:gputest
set "GPU_OK=0"
"%PYEXE%" -c "import torch,sys; x=torch.ones(64,64,device='cuda'); y=(x@x).sum().item(); sys.exit(0 if y>0 else 1)" >nul 2>nul
if not errorlevel 1 set "GPU_OK=1"
exit /b 0

:refreshpath
for /f "delims=" %%p in ('powershell -NoProfile -Command "[Environment]::GetEnvironmentVariable('Path','Machine') + ';' + [Environment]::GetEnvironmentVariable('Path','User')"') do set "PATH=%%p"
set "PATH=%PATH%;%LOCALAPPDATA%\Microsoft\WinGet\Links;%ProgramFiles%\nodejs"
exit /b 0
