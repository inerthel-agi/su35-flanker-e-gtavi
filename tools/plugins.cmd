@echo off
setlocal
cd /d "%~dp0.."
if not exist "%VISE_INCLUDE%\vise.h" (
    echo Set VISE_INCLUDE to the directory containing vise.h.
    exit /b 1
)
if not exist out\package\plugins mkdir out\package\plugins
if not exist out\package\menyooStuff\plugins mkdir out\package\menyooStuff\plugins
cd out
set "CXX=/nologo /std:c++20 /O2 /MT /W4 /WX /permissive- /utf-8 /EHsc /I..\plugins"
cl %CXX% /LD ..\plugins\menyoo.cpp /Fepackage\menyooStuff\plugins\Su35Loadouts.dll /link /NOIMPLIB /NOEXP || exit /b 1
cl %CXX% /I"%VISE_INCLUDE%" /LD ..\plugins\bridge.cpp /Fepackage\plugins\su35-stores.asi /link /NOIMPLIB /NOEXP || exit /b 1
cl %CXX% /I"%VISE_INCLUDE%" ..\tests\test_bridge.cpp /Fetest-bridge.exe || exit /b 1
test-bridge.exe || exit /b 1
