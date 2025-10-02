#!/usr/bin/env python3
"""
Biotech Lab Device Testing Menu
Interactive menu to control and test both Incubator and Freezer simulators
"""

import os
import sys
import subprocess
import threading
import time
from datetime import datetime

class DeviceTestingMenu:
    def __init__(self):
        self.incubator_process = None
        self.freezer_process = None
        self.running_devices = []
        
    def clear_screen(self):
        """Clear the console screen"""
        os.system('cls' if os.name == 'nt' else 'clear')
    
    def print_header(self):
        """Print the main header"""
        print("=" * 60)
        print("    🧪 BIOTECH LAB DEVICE TESTING MENU 🧪")
        print("=" * 60)
        print()
        print("📱 Available Devices:")
        print("   🧬 Incubator: BINDER CB 170 (E7)")
        print("   🧊 Freezer:   BINDER UF V 500 (E3)")
        print()
        print("🎯 Purpose: Test Flutter app with realistic device data")
        print("=" * 60)
        print()
    
    def print_status(self):
        """Print current device status"""
        print("📊 Current Status:")
        print(f"   🧬 Incubator: {'🟢 Running' if 'incubator' in self.running_devices else '🔴 Stopped'}")
        print(f"   🧊 Freezer:   {'🟢 Running' if 'freezer' in self.running_devices else '🔴 Stopped'}")
        print()
    
    def start_incubator(self):
        """Start the incubator simulator"""
        if 'incubator' in self.running_devices:
            print("❌ Incubator is already running!")
            return
        
        try:
            print("🚀 Starting Incubator Simulator...")
            # Start the incubator simulator in a new process
            self.incubator_process = subprocess.Popen([
                sys.executable, 
                os.path.join("Incubator", "device_simulator.py")
            ], stdout=subprocess.PIPE, stderr=subprocess.PIPE)
            
            self.running_devices.append('incubator')
            print("✅ Incubator started successfully!")
            print("   📊 Sending data every 5 seconds")
            print("   🚨 Generating occasional alerts")
            
        except Exception as e:
            print(f"❌ Failed to start Incubator: {e}")
    
    def start_freezer(self):
        """Start the freezer simulator"""
        if 'freezer' in self.running_devices:
            print("❌ Freezer is already running!")
            return
        
        try:
            print("🚀 Starting Freezer Simulator...")
            # Start the freezer simulator in a new process
            self.freezer_process = subprocess.Popen([
                sys.executable, 
                os.path.join("Freezer", "device_simulator.py")
            ], stdout=subprocess.PIPE, stderr=subprocess.PIPE)
            
            self.running_devices.append('freezer')
            print("✅ Freezer started successfully!")
            print("   📊 Sending data every 5 seconds")
            print("   🚨 Generating occasional alerts")
            
        except Exception as e:
            print(f"❌ Failed to start Freezer: {e}")
    
    def stop_incubator(self):
        """Stop the incubator simulator"""
        if 'incubator' not in self.running_devices:
            print("❌ Incubator is not running!")
            return
        
        try:
            if self.incubator_process:
                self.incubator_process.terminate()
                self.incubator_process.wait(timeout=5)
            
            self.running_devices.remove('incubator')
            print("✅ Incubator stopped successfully!")
            
        except Exception as e:
            print(f"❌ Failed to stop Incubator: {e}")
    
    def stop_freezer(self):
        """Stop the freezer simulator"""
        if 'freezer' not in self.running_devices:
            print("❌ Freezer is not running!")
            return
        
        try:
            if self.freezer_process:
                self.freezer_process.terminate()
                self.freezer_process.wait(timeout=5)
            
            self.running_devices.remove('freezer')
            print("✅ Freezer stopped successfully!")
            
        except Exception as e:
            print(f"❌ Failed to stop Freezer: {e}")
    
    def start_all_devices(self):
        """Start both devices"""
        print("🚀 Starting All Devices...")
        self.start_incubator()
        time.sleep(1)
        self.start_freezer()
        print("✅ All devices started!")
    
    def stop_all_devices(self):
        """Stop all devices"""
        print("🛑 Stopping All Devices...")
        self.stop_incubator()
        self.stop_freezer()
        print("✅ All devices stopped!")
    
    def show_device_info(self):
        """Show detailed device information"""
        print("📋 Device Information:")
        print()
        print("🧬 INCUBATOR (BINDER CB 170 E7):")
        print("   📱 Device ID: SXL90OgtnvVaySjf0uZAmxDN7503")
        print("   🔢 Serial: 20220000001994")
        print("   📍 Location: Lab B")
        print("   🌡️  Temperature: 35-38°C (Target: 37°C)")
        print("   💧 Humidity: 90-98% (Target: 95%)")
        print("   🫁 CO2: 4.5-5.5% (Target: 5%)")
        print("   🫁 O2: 19-21% (Target: 20.9%)")
        print()
        print("🧊 FREEZER (BINDER UF V 500 E3):")
        print("   📱 Device ID: 9xlWS3FcbndS8B9SPrrka3dweD12")
        print("   🔢 Serial: 20220000007549")
        print("   📍 Location: Lab A")
        print("   🌡️  Temperature: -85 to -75°C (Target: -80°C)")
        print("   ⚠️  Service Status: Service due!")
        print()
    
    def show_firebase_info(self):
        """Show Firebase connection information"""
        print("🔥 Firebase Configuration:")
        print("   🌐 Database URL: https://biotech-lab-digital-twin-default-rtdb.europe-west1.firebasedatabase.app")
        print("   📁 Data Structure:")
        print("      devices/{deviceId}/liveData - Real-time sensor data")
        print("      timeseries/{deviceId} - Historical data")
        print("      alerts - System alerts")
        print("   🔑 Authentication: Firebase Admin SDK")
        print()
    
    def show_flutter_testing_info(self):
        """Show Flutter app testing information"""
        print("📱 Flutter App Testing:")
        print("   1. 🚀 Start device simulators (this menu)")
        print("   2. 📱 Run Flutter app: flutter run -d emulator-5554")
        print("   3. 🔐 Login with owner account")
        print("   4. 📊 Check Dashboard for live device data")
        print("   5. 📱 Test Devices screen for controls")
        print("   6. 📋 Check Logs screen for system logs")
        print("   7. ⚙️  Test Settings screen")
        print()
        print("🎯 Expected Results:")
        print("   ✅ Bottom navigation with 4 tabs")
        print("   ✅ Live device data in Dashboard")
        print("   ✅ Device controls in Devices screen")
        print("   ✅ System logs in Logs screen")
        print("   ✅ User settings in Settings screen")
        print()
    
    def run_menu(self):
        """Main menu loop"""
        while True:
            self.clear_screen()
            self.print_header()
            self.print_status()
            
            print("📋 Menu Options:")
            print("   1. 🧬 Start Incubator Simulator")
            print("   2. 🧊 Start Freezer Simulator")
            print("   3. 🚀 Start All Devices")
            print("   4. 🛑 Stop Incubator Simulator")
            print("   5. 🛑 Stop Freezer Simulator")
            print("   6. 🛑 Stop All Devices")
            print("   7. 📋 Show Device Information")
            print("   8. 🔥 Show Firebase Information")
            print("   9. 📱 Show Flutter Testing Guide")
            print("   0. 🚪 Exit")
            print()
            
            try:
                choice = input("Enter your choice (0-9): ").strip()
                
                if choice == '1':
                    self.start_incubator()
                elif choice == '2':
                    self.start_freezer()
                elif choice == '3':
                    self.start_all_devices()
                elif choice == '4':
                    self.stop_incubator()
                elif choice == '5':
                    self.stop_freezer()
                elif choice == '6':
                    self.stop_all_devices()
                elif choice == '7':
                    self.show_device_info()
                elif choice == '8':
                    self.show_firebase_info()
                elif choice == '9':
                    self.show_flutter_testing_info()
                elif choice == '0':
                    print("🛑 Stopping all devices and exiting...")
                    self.stop_all_devices()
                    break
                else:
                    print("❌ Invalid choice! Please enter 0-9.")
                
                input("\nPress Enter to continue...")
                
            except KeyboardInterrupt:
                print("\n🛑 Stopping all devices and exiting...")
                self.stop_all_devices()
                break
            except Exception as e:
                print(f"❌ Error: {e}")
                input("\nPress Enter to continue...")

def main():
    """Main function"""
    print("🧪 Biotech Lab Device Testing Menu")
    print("Initializing...")
    
    # Check if we're in the right directory
    if not os.path.exists("Incubator") or not os.path.exists("Freezer"):
        print("❌ Error: Incubator and Freezer folders not found!")
        print("Please run this script from the Biotech Lab root directory.")
        sys.exit(1)
    
    # Check Firebase credentials
    if not os.path.exists("Firebase Data/biotech-lab-digital-twin-firebase-adminsdk-fbsvc-57ce8388fe.json"):
        print("❌ Error: Firebase credentials not found!")
        print("Please ensure Firebase Admin SDK key is in Firebase Data folder.")
        sys.exit(1)
    
    # Start the menu
    menu = DeviceTestingMenu()
    menu.run_menu()

if __name__ == "__main__":
    main()
