#!/usr/bin/env python3
"""
Biotech Lab Device Testing GUI
Simple tkinter interface for running device simulators and triggering alerts
"""

import tkinter as tk
from tkinter import ttk, messagebox, scrolledtext
import subprocess
import threading
import time
import json
import os
import sys
from datetime import datetime
import firebase_admin
from firebase_admin import credentials, db

class DeviceTestingGUI:
    def __init__(self, root):
        self.root = root
        self.root.title("🧪 Biotech Lab Device Testing")
        self.root.geometry("800x600")
        self.root.configure(bg='#f0f0f0')
        
        # Device simulator processes
        self.freezer_process = None
        self.incubator_process = None
        
        # Create GUI first
        self.create_widgets()
        
        # Then setup Firebase (after log_text exists)
        self.setup_firebase()
        
    def setup_firebase(self):
        """Initialize Firebase connection"""
        try:
            # Check if Firebase is already initialized
            if not firebase_admin._apps:
                cred_path = "Firebase Data/biotech-lab-digital-twin-firebase-adminsdk-fbsvc-57ce8388fe.json"
                if os.path.exists(cred_path):
                    cred = credentials.Certificate(cred_path)
                    firebase_admin.initialize_app(cred, {
                        'databaseURL': 'https://biotech-lab-digital-twin-default-rtdb.europe-west1.firebasedatabase.app/'
                    })
                    self.log_message("✅ Firebase connected successfully")
                else:
                    self.log_message("❌ Firebase credentials not found!")
            else:
                self.log_message("✅ Firebase already connected")
        except Exception as e:
            self.log_message(f"❌ Firebase connection error: {e}")
    
    def create_widgets(self):
        """Create the GUI widgets"""
        # Title
        title_frame = tk.Frame(self.root, bg='#2c3e50', height=60)
        title_frame.pack(fill='x', padx=10, pady=5)
        title_frame.pack_propagate(False)
        
        title_label = tk.Label(title_frame, text="🧪 Biotech Lab Device Testing", 
                              font=('Arial', 16, 'bold'), fg='white', bg='#2c3e50')
        title_label.pack(expand=True)
        
        # Main content frame
        main_frame = tk.Frame(self.root, bg='#f0f0f0')
        main_frame.pack(fill='both', expand=True, padx=10, pady=5)
        
        # Device Controls Section
        self.create_device_controls(main_frame)
        
        # Alert Controls Section
        self.create_alert_controls(main_frame)
        
        # Status Log Section
        self.create_status_log(main_frame)
        
    def create_device_controls(self, parent):
        """Create device control section"""
        device_frame = tk.LabelFrame(parent, text="🔧 Device Simulators", 
                                    font=('Arial', 12, 'bold'), bg='#f0f0f0')
        device_frame.pack(fill='x', pady=5)
        
        # Freezer Controls
        freezer_frame = tk.Frame(device_frame, bg='#f0f0f0')
        freezer_frame.pack(fill='x', padx=10, pady=5)
        
        tk.Label(freezer_frame, text="🧊 Freezer (BINDER UF V 500)", 
                font=('Arial', 10, 'bold'), bg='#f0f0f0').pack(anchor='w')
        
        freezer_btn_frame = tk.Frame(freezer_frame, bg='#f0f0f0')
        freezer_btn_frame.pack(fill='x', pady=2)
        
        self.freezer_start_btn = tk.Button(freezer_btn_frame, text="▶️ Start", 
                                          command=self.start_freezer, bg='#27ae60', fg='white',
                                          font=('Arial', 9, 'bold'))
        self.freezer_start_btn.pack(side='left', padx=5)
        
        self.freezer_stop_btn = tk.Button(freezer_btn_frame, text="⏹️ Stop", 
                                         command=self.stop_freezer, bg='#e74c3c', fg='white',
                                         font=('Arial', 9, 'bold'), state='disabled')
        self.freezer_stop_btn.pack(side='left', padx=5)
        
        self.freezer_status_label = tk.Label(freezer_btn_frame, text="Status: Stopped", 
                                            bg='#f0f0f0', fg='#e74c3c')
        self.freezer_status_label.pack(side='left', padx=20)
        
        # Incubator Controls
        incubator_frame = tk.Frame(device_frame, bg='#f0f0f0')
        incubator_frame.pack(fill='x', padx=10, pady=5)
        
        tk.Label(incubator_frame, text="🌡️ Incubator (BINDER CB 170)", 
                font=('Arial', 10, 'bold'), bg='#f0f0f0').pack(anchor='w')
        
        incubator_btn_frame = tk.Frame(incubator_frame, bg='#f0f0f0')
        incubator_btn_frame.pack(fill='x', pady=2)
        
        self.incubator_start_btn = tk.Button(incubator_btn_frame, text="▶️ Start", 
                                            command=self.start_incubator, bg='#27ae60', fg='white',
                                            font=('Arial', 9, 'bold'))
        self.incubator_start_btn.pack(side='left', padx=5)
        
        self.incubator_stop_btn = tk.Button(incubator_btn_frame, text="⏹️ Stop", 
                                           command=self.stop_incubator, bg='#e74c3c', fg='white',
                                           font=('Arial', 9, 'bold'), state='disabled')
        self.incubator_stop_btn.pack(side='left', padx=5)
        
        self.incubator_status_label = tk.Label(incubator_btn_frame, text="Status: Stopped", 
                                              bg='#f0f0f0', fg='#e74c3c')
        self.incubator_status_label.pack(side='left', padx=20)
        
        # Global Controls
        global_frame = tk.Frame(device_frame, bg='#f0f0f0')
        global_frame.pack(fill='x', padx=10, pady=5)
        
        tk.Button(global_frame, text="🚀 Start All Devices", 
                 command=self.start_all_devices, bg='#3498db', fg='white',
                 font=('Arial', 10, 'bold')).pack(side='left', padx=5)
        
        tk.Button(global_frame, text="🛑 Stop All Devices", 
                 command=self.stop_all_devices, bg='#e74c3c', fg='white',
                 font=('Arial', 10, 'bold')).pack(side='left', padx=5)
    
    def create_alert_controls(self, parent):
        """Create alert control section"""
        alert_frame = tk.LabelFrame(parent, text="🚨 Alert Triggers", 
                                   font=('Arial', 12, 'bold'), bg='#f0f0f0')
        alert_frame.pack(fill='x', pady=5)
        
        # Alert type selection
        type_frame = tk.Frame(alert_frame, bg='#f0f0f0')
        type_frame.pack(fill='x', padx=10, pady=5)
        
        tk.Label(type_frame, text="Alert Type:", bg='#f0f0f0').pack(side='left')
        
        self.alert_type_var = tk.StringVar(value="temperature_high")
        alert_types = [
            ("🌡️ Temperature High", "temperature_high"),
            ("🌡️ Temperature Low", "temperature_low"),
            ("🚪 Door Open", "door_open"),
            ("🔧 Service Due", "service_due"),
            ("⚠️ CO2 High", "co2_high"),
            ("⚠️ CO2 Low", "co2_low"),
            ("🔋 Battery Low", "battery_low"),
            ("📡 Connection Lost", "connection_lost")
        ]
        
        alert_combo = ttk.Combobox(type_frame, textvariable=self.alert_type_var, 
                                  values=[desc for desc, _ in alert_types], width=20)
        alert_combo.pack(side='left', padx=10)
        
        # Device selection
        device_frame = tk.Frame(alert_frame, bg='#f0f0f0')
        device_frame.pack(fill='x', padx=10, pady=5)
        
        tk.Label(device_frame, text="Device:", bg='#f0f0f0').pack(side='left')
        
        self.device_var = tk.StringVar(value="freezer")
        device_combo = ttk.Combobox(device_frame, textvariable=self.device_var, 
                                   values=["freezer", "incubator"], width=15)
        device_combo.pack(side='left', padx=10)
        
        # Trigger button
        tk.Button(device_frame, text="🚨 Trigger Alert", 
                 command=self.trigger_alert, bg='#e67e22', fg='white',
                 font=('Arial', 10, 'bold')).pack(side='left', padx=20)
    
    def create_status_log(self, parent):
        """Create status log section"""
        log_frame = tk.LabelFrame(parent, text="📋 Status Log", 
                                  font=('Arial', 12, 'bold'), bg='#f0f0f0')
        log_frame.pack(fill='both', expand=True, pady=5)
        
        self.log_text = scrolledtext.ScrolledText(log_frame, height=15, 
                                                 font=('Consolas', 9), bg='#2c3e50', fg='#ecf0f1')
        self.log_text.pack(fill='both', expand=True, padx=5, pady=5)
        
        # Clear log button
        tk.Button(log_frame, text="🗑️ Clear Log", 
                 command=self.clear_log, bg='#95a5a6', fg='white').pack(pady=5)
    
    def log_message(self, message):
        """Add message to log"""
        timestamp = datetime.now().strftime("%H:%M:%S")
        log_entry = f"[{timestamp}] {message}\n"
        
        self.log_text.insert(tk.END, log_entry)
        self.log_text.see(tk.END)
        self.root.update_idletasks()
    
    def clear_log(self):
        """Clear the log"""
        self.log_text.delete(1.0, tk.END)
    
    def start_freezer(self):
        """Start freezer simulator"""
        try:
            if self.freezer_process is None:
                self.log_message("🚀 Starting Freezer simulator...")
                self.freezer_process = subprocess.Popen(
                    [sys.executable, "Freezer/device_simulator.py"],
                    stdout=subprocess.PIPE,
                    stderr=subprocess.PIPE,
                    text=True
                )
                
                self.freezer_start_btn.config(state='disabled')
                self.freezer_stop_btn.config(state='normal')
                self.freezer_status_label.config(text="Status: Running", fg='#27ae60')
                self.log_message("✅ Freezer simulator started")
            else:
                self.log_message("⚠️ Freezer simulator already running")
        except Exception as e:
            self.log_message(f"❌ Failed to start Freezer: {e}")
    
    def stop_freezer(self):
        """Stop freezer simulator"""
        try:
            if self.freezer_process:
                self.freezer_process.terminate()
                self.freezer_process = None
                
                self.freezer_start_btn.config(state='normal')
                self.freezer_stop_btn.config(state='disabled')
                self.freezer_status_label.config(text="Status: Stopped", fg='#e74c3c')
                self.log_message("🛑 Freezer simulator stopped")
            else:
                self.log_message("⚠️ Freezer simulator not running")
        except Exception as e:
            self.log_message(f"❌ Failed to stop Freezer: {e}")
    
    def start_incubator(self):
        """Start incubator simulator"""
        try:
            if self.incubator_process is None:
                self.log_message("🚀 Starting Incubator simulator...")
                self.incubator_process = subprocess.Popen(
                    [sys.executable, "Incubator/device_simulator.py"],
                    stdout=subprocess.PIPE,
                    stderr=subprocess.PIPE,
                    text=True
                )
                
                self.incubator_start_btn.config(state='disabled')
                self.incubator_stop_btn.config(state='normal')
                self.incubator_status_label.config(text="Status: Running", fg='#27ae60')
                self.log_message("✅ Incubator simulator started")
            else:
                self.log_message("⚠️ Incubator simulator already running")
        except Exception as e:
            self.log_message(f"❌ Failed to start Incubator: {e}")
    
    def stop_incubator(self):
        """Stop incubator simulator"""
        try:
            if self.incubator_process:
                self.incubator_process.terminate()
                self.incubator_process = None
                
                self.incubator_start_btn.config(state='normal')
                self.incubator_stop_btn.config(state='disabled')
                self.incubator_status_label.config(text="Status: Stopped", fg='#e74c3c')
                self.log_message("🛑 Incubator simulator stopped")
            else:
                self.log_message("⚠️ Incubator simulator not running")
        except Exception as e:
            self.log_message(f"❌ Failed to stop Incubator: {e}")
    
    def start_all_devices(self):
        """Start all device simulators"""
        self.log_message("🚀 Starting all device simulators...")
        self.start_freezer()
        time.sleep(1)  # Small delay between starts
        self.start_incubator()
    
    def stop_all_devices(self):
        """Stop all device simulators"""
        self.log_message("🛑 Stopping all device simulators...")
        self.stop_freezer()
        self.stop_incubator()
    
    def trigger_alert(self):
        """Trigger a manual alert"""
        try:
            alert_type = self.alert_type_var.get()
            device_type = self.device_var.get()
            
            # Map display names to actual alert types
            alert_mapping = {
                "🌡️ Temperature High": "temperature_high",
                "🌡️ Temperature Low": "temperature_low",
                "🚪 Door Open": "door_open",
                "🔧 Service Due": "service_due",
                "⚠️ CO2 High": "co2_high",
                "⚠️ CO2 Low": "co2_low",
                "🔋 Battery Low": "battery_low",
                "📡 Connection Lost": "connection_lost"
            }
            
            actual_alert_type = alert_mapping.get(alert_type, alert_type)
            
            # Get device ID based on type
            device_id = "9xlWS3FcbndS8B9SPrrka3dweD12" if device_type == "freezer" else "SXL90OgtnvVaySjf0uZAmxDN7503"
            
            # Create alert message
            alert_messages = {
                "temperature_high": "Temperature above normal range",
                "temperature_low": "Temperature below normal range",
                "door_open": "Door has been open for extended period",
                "service_due": "Service due soon",
                "co2_high": "CO2 concentration above normal range",
                "co2_low": "CO2 concentration below normal range",
                "battery_low": "Battery level critically low",
                "connection_lost": "Device connection lost"
            }
            
            alert_data = {
                "deviceId": device_id,
                "type": actual_alert_type,
                "message": alert_messages.get(actual_alert_type, "Manual alert triggered"),
                "severity": "warning",
                "timestamp": int(time.time() * 1000),
                "status": "active",
                "source": "manual_trigger"
            }
            
            # Send to Firebase
            alerts_ref = db.reference('alerts')
            alerts_ref.push(alert_data)
            
            self.log_message(f"🚨 Alert triggered: {alert_messages.get(actual_alert_type, 'Manual alert')} for {device_type}")
            
        except Exception as e:
            self.log_message(f"❌ Failed to trigger alert: {e}")
    
    def on_closing(self):
        """Handle window closing"""
        self.stop_all_devices()
        self.root.destroy()

def main():
    """Main function"""
    print("🧪 Starting Biotech Lab Device Testing GUI...")
    
    # Check if tkinter is available
    try:
        import tkinter as tk
    except ImportError:
        print("❌ tkinter is not available. Please install python3-tkinter")
        return
    
    root = tk.Tk()
    app = DeviceTestingGUI(root)
    
    # Handle window closing
    root.protocol("WM_DELETE_WINDOW", app.on_closing)
    
    # Start the GUI
    root.mainloop()

if __name__ == "__main__":
    main()
