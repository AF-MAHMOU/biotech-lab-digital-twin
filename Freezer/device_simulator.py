#!/usr/bin/env python3
"""
Freezer Device Simulator
BINDER UF V 500 (E3) - Ultra-Low Temperature Freezer

This simulator sends realistic sensor data to Firebase Realtime Database
as if it were the actual ESP32 device running in the lab.

Device Specifications:
- Model: BINDER UF V 500 (E3)
- Serial No.: 20220000007549
- Built: 2022
- UUID: 9xlWS3FcbndS8B9SPrrka3dweD12
- Password: Freezer!!33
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

class FreezerSimulator:
    def __init__(self):
        self.device_id = "9xlWS3FcbndS8B9SPrrka3dweD12"
        self.device_type = "freezer"
        self.model = "BINDER UF V 500"
        self.serial_no = "20220000007549"
        self.location = "Lab A"
        
        # Sensor ranges (realistic for ultra-low temperature freezer)
        self.temp_min = -85.0
        self.temp_max = -75.0
        self.temp_target = -80.0
        
        # Current values
        self.current_temp = -80.0
        self.door_status = "closed"
        self.service_status = "Service due!"  # As shown in the device details
        self.battery_level = 95.0
        self.is_online = True
        
        # Firebase setup
        self.setup_firebase()
        
    def setup_firebase(self):
        """Initialize Firebase connection"""
        try:
            # Use the Firebase Admin SDK key
            cred_path = "../Firebase Data/biotech-lab-digital-twin-firebase-adminsdk-fbsvc-57ce8388fe.json"
            if not os.path.exists(cred_path):
                print(f"❌ Firebase credentials not found at: {cred_path}")
                print("Please ensure the Firebase Admin SDK key is in the correct location.")
                sys.exit(1)
                
            cred = credentials.Certificate(cred_path)
            firebase_admin.initialize_app(cred, {
                'databaseURL': 'https://biotech-lab-digital-twin-default-rtdb.europe-west1.firebasedatabase.app'
            })
            print("✅ Firebase connection established")
        except Exception as e:
            print(f"❌ Firebase setup failed: {e}")
            sys.exit(1)
    
    def generate_realistic_data(self) -> Dict[str, Any]:
        """Generate realistic sensor data with small variations"""
        # Temperature: slight variations around target (ultra-low temp)
        temp_variation = random.uniform(-1.0, 1.0)
        self.current_temp = max(self.temp_min, min(self.temp_max, self.temp_target + temp_variation))
        
        # Battery: slowly decreasing
        if random.random() < 0.01:  # 1% chance to decrease battery
            self.battery_level = max(80.0, self.battery_level - 0.1)
        
        # Door status: occasionally change
        if random.random() < 0.03:  # 3% chance to change door status
            self.door_status = "open" if self.door_status == "closed" else "closed"
        
        return {
            "temperatureC": round(self.current_temp, 1),
            "temperatureF": round(self.current_temp * 9/5 + 32, 1),
            "doorStatus": self.door_status,
            "serviceStatus": self.service_status,
            "batteryLevel": round(self.battery_level, 1),
            "status": "online" if self.is_online else "offline",
            "lastUpdate": int(time.time() * 1000),  # Firebase timestamp
            "pressure": round(random.uniform(25.0, 28.0), 1),  # Operating pressure
            "refrigerantLevel": round(random.uniform(0.8, 1.0), 2)  # Refrigerant level
        }
    
    def send_data_to_firebase(self, data: Dict[str, Any]):
        """Send sensor data to Firebase Realtime Database"""
        try:
            # Update device live data
            ref = db.reference(f'devices/{self.device_id}/liveData')
            ref.set(data)
            
            # Add to timeseries for historical data
            timeseries_ref = db.reference(f'timeseries/{self.device_id}')
            timeseries_ref.push({
                **data,
                "timestamp": int(time.time() * 1000)
            })
            
            # Update device info
            device_ref = db.reference(f'devices/{self.device_id}')
            device_ref.update({
                "model": self.model,
                "type": self.device_type,
                "serialNo": self.serial_no,
                "location": self.location,
                "lastSeen": int(time.time() * 1000),
                "status": "online"
            })
            
            print(f"📊 Data sent: Temp={data['temperatureC']}°C, Door={data['doorStatus']}, Service={data['serviceStatus']}")
            
        except Exception as e:
            print(f"❌ Failed to send data to Firebase: {e}")
    
    def simulate_alerts(self):
        """Simulate occasional alerts"""
        if random.random() < 0.03:  # 3% chance for alert
            alert_types = [
                {"type": "temperature_high", "message": "Temperature above normal range", "severity": "critical"},
                {"type": "temperature_low", "message": "Temperature below normal range", "severity": "critical"},
                {"type": "door_open", "message": "Door has been open for extended period", "severity": "warning"},
                {"type": "service_due", "message": "Service due! Please schedule maintenance", "severity": "warning"},
                {"type": "pressure_high", "message": "Operating pressure above normal", "severity": "warning"},
                {"type": "refrigerant_low", "message": "Refrigerant level low", "severity": "warning"}
            ]
            
            alert = random.choice(alert_types)
            alert_data = {
                "deviceId": self.device_id,
                "type": alert["type"],
                "message": alert["message"],
                "severity": alert["severity"],
                "timestamp": int(time.time() * 1000),
                "status": "active"
            }
            
            try:
                alerts_ref = db.reference('alerts')
                alerts_ref.push(alert_data)
                print(f"🚨 Alert generated: {alert['message']}")
            except Exception as e:
                print(f"❌ Failed to send alert: {e}")
    
    def run_simulation(self):
        """Main simulation loop"""
        print("🚀 Starting Freezer Device Simulation...")
        print(f"📱 Device ID: {self.device_id}")
        print(f"🏭 Model: {self.model}")
        print(f"🔢 Serial: {self.serial_no}")
        print(f"📍 Location: {self.location}")
        print("=" * 50)
        
        try:
            while True:
                # Generate and send data
                data = self.generate_realistic_data()
                self.send_data_to_firebase(data)
                
                # Occasionally generate alerts
                self.simulate_alerts()
                
                # Wait before next update
                time.sleep(600)  # Send data every 10 minutes
                
        except KeyboardInterrupt:
            print("\n🛑 Simulation stopped by user")
            self.is_online = False
            # Send offline status
            try:
                ref = db.reference(f'devices/{self.device_id}/liveData/status')
                ref.set("offline")
                print("📴 Device marked as offline")
            except:
                pass
        except Exception as e:
            print(f"❌ Simulation error: {e}")

def main():
    print("🧊 BINDER UF V 500 Freezer Simulator")
    print("=" * 40)
    
    simulator = FreezerSimulator()
    simulator.run_simulation()

if __name__ == "__main__":
    main()
