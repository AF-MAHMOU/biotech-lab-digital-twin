@echo off
title Biotech Lab Device Testing Menu
color 0E

echo.
echo ================================================
echo    🧪 BIOTECH LAB DEVICE TESTING MENU 🧪
echo ================================================
echo.
echo This menu allows you to test the Flutter app
echo with realistic device data from both:
echo.
echo   🧬 Incubator: BINDER CB 170 (E7)
echo   🧊 Freezer:   BINDER UF V 500 (E3)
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
if not exist "Firebase Data\biotech-lab-digital-twin-firebase-adminsdk-fbsvc-57ce8388fe.json" (
    echo ❌ Firebase credentials not found!
    echo Please ensure the Firebase Admin SDK key is in:
    echo Firebase Data\biotech-lab-digital-twin-firebase-adminsdk-fbsvc-57ce8388fe.json
    pause
    exit /b 1
)

echo ✅ Firebase credentials found
echo.

echo 🚀 Starting Device Testing GUI...
echo.

REM Run the GUI application
python device_testing_gui.py

echo.
echo 🛑 Device Testing GUI closed
pause
