@echo off
setlocal
if "%WX_BUILDER%"=="" set "WX_BUILDER=%USERPROFILE%\Sync\Projects\Wx Builder"
set "build=%TEMP%\cfs-cli-build"
cmake -S "%~dp0.." -B "%build%" -A x64 "-DWX_BUILDER=%WX_BUILDER%" %* || exit /b 1
cmake --build "%build%" --config Release || exit /b 1
cmake --install "%build%" --config Release || exit /b 1
