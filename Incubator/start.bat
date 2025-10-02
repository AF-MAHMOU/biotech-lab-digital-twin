@echo off
title BINDER CB 170 Incubator Simulator
color 0A

echo.
echo ================================================
echo    BINDER CB 170 Incubator Device Simulator
echo ================================================
echo.
echo Device Information:
echo   Model: BINDER CB 170 (E7)
echo   Serial: 20220000001994
echo   UUID: SXL90OgtnvVaySjf0uZAmxDN7503
echo   Location: Lab B
echo.
echo This simulator will send realistic sensor data
echo to Firebase as if it were the actual ESP32 device.
echo.
echo ================================================
echo.

REM Check if Python is installed
python --version >nul 2>&1
if errorlevel 1 (
    echo ❌ Python is not installed or not in PATH
    echo Please install Python 3.7+ from https://python.org
    pause
    exit /b 1
)

REM Check if required packages are installed
echo 🔍 Checking Python dependencies...
python -c "import firebase_admin" >nul 2>&1
if errorlevel 1 (
    echo 📦 Installing Firebase Admin SDK...
    pip install firebase-admin
    if errorlevel 1 (
        echo ❌ Failed to install firebase-admin
        echo Please run: pip install firebase-admin
        pause
        exit /b 1
    )
)

echo ✅ Dependencies OK
echo.

REM Check if Firebase credentials exist
if not exist "..\Firebase Data\biotech-lab-digital-twin-firebase-adminsdk-fbsvc-57ce8388fe.json" (
    echo ❌ Firebase credentials not found!
    echo Please ensure the Firebase Admin SDK key is in:
    echo ..\Firebase Data\biotech-lab-digital-twin-firebase-adminsdk-fbsvc-57ce8388fe.json
    pause
    exit /b 1
)

echo ✅ Firebase credentials found
echo.

echo 🚀 Starting Incubator Simulation...
echo.
echo Press Ctrl+C to stop the simulation
echo.

REM Run the simulator
python device_simulator.py

echo.
echo 🛑 Simulation stopped
pause
