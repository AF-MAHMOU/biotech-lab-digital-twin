#!/usr/bin/env python3
"""
Incubator Device Simulator
BINDER CB 170 (E7) - CO₂ Incubator with O₂ and H₂O Control

This simulator sends realistic sensor data to Firebase Realtime Database
with the exact schema that ESP32 firmware will use.

Device Specifications:
- Model: BINDER CB 170 (E7)
- Serial No.: 20220000001994
- Built: 2022
- Location: Lab B
- Sensors: SHT31-D (temp+humidity), Senseair S8/MH-Z19C (CO₂), Magnetic reed switch
"""

import json
import time
import random
import threading
from datetime import datetime, timedelta
from typing import Dict, Any
import firebase_admin
from firebase_admin import credentials, db
import os
import sys

class IncubatorSimulator:
    def __init__(self):
        self.serial = "20220000001994"
        self.device_type = "incubator"
        self.model = "BINDER CB 170"
        self.location = "Lab B"
        
        # Sensor ranges (realistic for incubator)
        self.temp_min = 35.0
        self.temp_max = 38.0
        self.temp_target = 37.0
        self.humidity_min = 90.0
        self.humidity_max = 98.0
        self.humidity_target = 95.0
        self.co2_min = 4.5
        self.co2_max = 5.5
        self.co2_target = 5.0
        self.o2_min = 19.0
        self.o2_max = 21.0
        self.o2_target = 20.9
        
        # Current values
        self.current_temp = 37.0
        self.current_humidity = 95.0
        self.current_co2 = 5.0
        self.current_o2 = 20.9
        self.door_open = False
        self.door_open_time = None
        self.is_online = True
        
        # Firebase setup
        self.setup_firebase()
        
        # Set device profile once
        self.set_device_profile()
        
    def setup_firebase(self):
        """Initialize Firebase connection"""
        try:
            # Check if Firebase is already initialized
            if firebase_admin._apps:
                print("✅ Firebase Admin SDK already initialized")
                return
            
            # Try multiple possible paths for service account
            possible_paths = [
                "biotech-lab-digital-twin-d9ea04e91554.json",  # Same directory
                "../biotech-lab-digital-twin-d9ea04e91554.json",  # Parent directory
                "../../biotech-lab-digital-twin-d9ea04e91554.json",  # Two levels up
                os.path.expanduser("~/biotech-lab-digital-twin-d9ea04e91554.json"),  # Home directory
                "../Firebase Data/biotech-lab-digital-twin-firebase-adminsdk-fbsvc-57ce8388fe.json",  # Original path
            ]
            
            cred_path = None
            for path in possible_paths:
                if os.path.exists(path):
                    cred_path = path
                    break
            
            if not cred_path:
                print(f"❌ Firebase credentials not found. Tried:")
                for path in possible_paths:
                    print(f"   - {path}")
                print("\n💡 To get a service account file:")
                print("   1. Go to Firebase Console > Project Settings > Service Accounts")
                print("   2. Click 'Generate New Private Key'")
                print("   3. Save the JSON file as 'biotech-lab-digital-twin-d9ea04e91554.json'")
                print("   4. Place it in the project root or same directory as this script")
                sys.exit(1)
            
            cred = credentials.Certificate(cred_path)
            firebase_admin.initialize_app(cred, {
                'databaseURL': 'https://biotech-lab-digital-twin-default-rtdb.europe-west1.firebasedatabase.app'
            })
            print(f"✅ Firebase connection established using: {cred_path}")
        except Exception as e:
            print(f"❌ Firebase setup failed: {e}")
            sys.exit(1)
    
    def set_device_profile(self):
        """Set device profile once at startup"""
        profile_data = {
            "model": self.model,
            "type": self.device_type,
            "serialNo": self.serial,
            "built": 2022,
            "firmware": {
                "version": "1.0.0",
                "build": "20241201",
                "esp32": "v4.4.2"
            },
            "location": self.location,
            "ipProtection": "IP20"
        }
        
        try:
            ref = db.reference(f'/devices/{self.serial}/profile')
            ref.set(profile_data)
            print(f"✅ Device profile set for {self.serial}")
            print(f"📋 Profile data: {json.dumps(profile_data, indent=2)}")
        except Exception as e:
            print(f"❌ Failed to set profile: {e}")
            print("🔄 Will retry profile setup in 5 seconds...")
            time.sleep(5)
            try:
                ref = db.reference(f'/devices/{self.serial}/profile')
                ref.set(profile_data)
                print(f"✅ Device profile set for {self.serial} (retry successful)")
            except Exception as retry_e:
                print(f"❌ Profile setup failed after retry: {retry_e}")
    
    def generate_realistic_data(self) -> Dict[str, Any]:
        """Generate realistic sensor data with small variations"""
        # Temperature: slight variations around target
        temp_variation = random.uniform(-0.5, 0.5)
        self.current_temp = max(self.temp_min, min(self.temp_max, self.temp_target + temp_variation))
        
        # Humidity: slight variations around target
        humidity_variation = random.uniform(-2.0, 2.0)
        self.current_humidity = max(self.humidity_min, min(self.humidity_max, self.humidity_target + humidity_variation))
        
        # CO2: slight variations around target
        co2_variation = random.uniform(-0.3, 0.3)
        self.current_co2 = max(self.co2_min, min(self.co2_max, self.co2_target + co2_variation))
        
        # O2: slight variations around target
        o2_variation = random.uniform(-0.2, 0.2)
        self.current_o2 = max(self.o2_min, min(self.o2_max, self.o2_target + o2_variation))
        
        # Door state (1=closed, 0=open)
        door_state = 0 if self.door_open else 1
        
        return {
            "timestamp": int(time.time()),
            "temperatureC": round(self.current_temp, 1),
            "humidity": round(self.current_humidity, 1),
            "co2Percent": round(self.current_co2, 1),
            "o2Percent": round(self.current_o2, 1),
            "door": door_state,
            "status": "online" if self.is_online else "offline"
        }
    
    def send_live_data(self, data: Dict[str, Any]):
        """Send live data to Firebase Realtime Database"""
        try:
            # Send live data
            ref = db.reference(f'/devices/{self.serial}/liveData')
            ref.set(data)
            
            print(f"📊 Live data sent: Temp={data['temperatureC']}°C, Humidity={data['humidity']}%, CO2={data['co2Percent']}%, O2={data['o2Percent']}%, Door={data['door']}")
            
        except Exception as e:
            print(f"❌ Failed to send live data: {e}")
    
    def send_timeseries_data(self, data: Dict[str, Any]):
        """Send batched timeseries data"""
        try:
            # Create timeseries path: /timeseries/{serial}/{YYYYMMDD}/{HHMM}
            now = datetime.now()
            date_str = now.strftime("%Y%m%d")
            time_str = now.strftime("%H%M")
            
            ref = db.reference(f'/timeseries/{self.serial}/{date_str}/{time_str}')
            ref.push(data)
            
            print(f"📈 Timeseries data sent: {date_str}/{time_str}")
            
        except Exception as e:
            print(f"❌ Failed to send timeseries data: {e}")
    
    def simulate_door_events(self):
        """Simulate random door opening/closing events"""
        while True:
            # Random door events every 30-120 seconds
            sleep_time = random.uniform(30, 120)
            time.sleep(sleep_time)
            
            if not self.door_open:
                # Open door
                self.door_open = True
                self.door_open_time = time.time()
                print(f"🚪 INCUBATOR door opened")
                
                # Keep door open for 5-15 seconds
                door_duration = random.uniform(5, 15)
                time.sleep(door_duration)
                
                # Close door
                self.door_open = False
                self.door_open_time = None
                print(f"🚪 INCUBATOR door closed")
    
    def run_live_data_loop(self):
        """Send live data every 15 seconds"""
        while True:
            try:
                data = self.generate_realistic_data()
                self.send_live_data(data)
            except Exception as e:
                print(f"❌ Failed to send live data: {e}")
            time.sleep(15)  # Send every 15 seconds
    
    def run_timeseries_loop(self):
        """Send batched timeseries data every 60 seconds"""
        while True:
            try:
                data = self.generate_realistic_data()
                self.send_timeseries_data(data)
            except Exception as e:
                print(f"❌ Failed to send timeseries data: {e}")
            time.sleep(60)  # Send every 60 seconds
    
    def send_offline_status(self):
        """Send offline status to Firebase before shutting down"""
        try:
            offline_data = {
                "timestamp": int(time.time()),
                "status": "offline",
                "temperatureC": 37.0,
                "humidity": 95.0,
                "co2Percent": 5.0,
                "o2Percent": 20.9,
                "door": 1
            }
            self.send_live_data(offline_data)
            print("📶 Sent offline status to Firebase")
        except Exception as e:
            print(f"⚠️ Failed to send offline status: {e}")

    def run_simulation(self):
        """Main simulation loop"""
        print("🚀 Starting INCUBATOR Device Simulation...")
        print(f"📱 Device Serial: {self.serial}")
        print(f"🏭 Model: {self.model}")
        print(f"📍 Location: {self.location}")
        print("Press Ctrl+C to stop")
        print("=" * 50)
        
        # Start background threads
        door_thread = threading.Thread(target=self.simulate_door_events, daemon=True)
        live_thread = threading.Thread(target=self.run_live_data_loop, daemon=True)
        timeseries_thread = threading.Thread(target=self.run_timeseries_loop, daemon=True)
        
        door_thread.start()
        live_thread.start()
        timeseries_thread.start()
        
        try:
            # Keep main thread alive
            while True:
                time.sleep(1)
        except KeyboardInterrupt:
            print(f"\n🛑 INCUBATOR simulator stopping...")
            self.is_online = False
            self.send_offline_status()
            print("✅ INCUBATOR simulator stopped")

def main():
    print("🧪 BINDER CB 170 Incubator Simulator")
    print("=" * 40)
    
    simulator = IncubatorSimulator()
    simulator.run_simulation()

if __name__ == "__main__":
    main()
