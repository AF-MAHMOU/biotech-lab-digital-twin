#!/usr/bin/env python3
"""
Alert Sender - Test Script
Sends test alerts to Firebase Realtime Database to test alert sounds in the app.
Uses Firebase Admin SDK for authentication.
"""

import os
import sys
import json
import time
import uuid
from datetime import datetime
from pathlib import Path

try:
    import firebase_admin
    from firebase_admin import credentials, db
except ImportError:
    print("❌ Error: 'firebase-admin' package not installed.")
    print("📦 Install it with: pip install firebase-admin")
    sys.exit(1)


class AlertSender:
    """Send test alerts to Firebase Realtime Database"""
    
    def __init__(self, service_account_path=None, database_url=None):
        """
        Initialize the alert sender.
        
        Args:
            service_account_path: Path to Firebase service account JSON file
            database_url: Firebase Realtime Database URL (optional, auto-detected from service account)
        """
        # Initialize Firebase Admin SDK
        if not firebase_admin._apps:
            if service_account_path:
                if not os.path.exists(service_account_path):
                    raise FileNotFoundError(f"Service account file not found: {service_account_path}")
                
                cred = credentials.Certificate(service_account_path)
                firebase_admin.initialize_app(cred, {
                    'databaseURL': database_url or 'https://biotech-lab-digital-twin-default-rtdb.europe-west1.firebasedatabase.app'
                })
                print(f"✅ Initialized Firebase Admin SDK with service account: {service_account_path}")
            else:
                # Try to find service account in common locations
                possible_paths = [
                    'biotech-lab-digital-twin-d9ea04e91554.json',
                    '../biotech-lab-digital-twin-d9ea04e91554.json',
                    '../../biotech-lab-digital-twin-d9ea04e91554.json',
                    os.path.expanduser('~/biotech-lab-digital-twin-d9ea04e91554.json'),
                ]
                
                service_account_found = None
                for path in possible_paths:
                    if os.path.exists(path):
                        service_account_found = path
                        break
                
                if service_account_found:
                    cred = credentials.Certificate(service_account_found)
                    firebase_admin.initialize_app(cred, {
                        'databaseURL': database_url or 'https://biotech-lab-digital-twin-default-rtdb.europe-west1.firebasedatabase.app'
                    })
                    print(f"✅ Initialized Firebase Admin SDK with service account: {service_account_found}")
                else:
                    raise FileNotFoundError(
                        "Service account file not found. Please provide --service-account path.\n"
                        "Or place 'biotech-lab-digital-twin-d9ea04e91554.json' in the script directory."
                    )
        else:
            print("✅ Firebase Admin SDK already initialized")
        
        self.db_ref = db.reference()
    
    def _get_device_list(self):
        """Get list of devices from Firebase"""
        try:
            devices_ref = self.db_ref.child('devices')
            devices = devices_ref.get()
            return devices or {}
        except Exception as e:
            print(f"⚠️  Warning: Error fetching devices: {e}")
            return {}
    
    def _get_device_name(self, device_id):
        """Get device name from device ID"""
        devices = self._get_device_list()
        if device_id in devices:
            device_data = devices[device_id]
            if isinstance(device_data, dict) and 'profile' in device_data:
                profile = device_data['profile']
                if isinstance(profile, dict) and 'name' in profile:
                    return profile['name']
        return f"Device {device_id[:8]}"
    
    def send_alert(self, severity="critical", device_id=None, message=None, source="test"):
        """
        Send a test alert to Firebase.
        
        Args:
            severity: 'critical' or 'warning'
            device_id: Device ID (if None, uses first available device or generates test ID)
            message: Alert message (if None, uses default message)
            source: Alert source ('test', 'telemetry', 'logical')
        
        Returns:
            bool: True if successful, False otherwise
        """
        # Generate alert ID
        alert_id = str(uuid.uuid4())
        
        # Get or generate device ID
        if device_id is None:
            devices = self._get_device_list()
            if devices:
                device_id = list(devices.keys())[0]
                print(f"📱 Using first available device: {device_id}")
            else:
                device_id = "test-device-001"
                print(f"⚠️  No devices found, using test device ID: {device_id}")
        
        # Get device name
        device_name = self._get_device_name(device_id)
        
        # Default messages
        if message is None:
            messages = {
                "critical": f"🚨 CRITICAL TEST ALERT: {device_name} - Critical condition detected!",
                "warning": f"⚠️ WARNING TEST ALERT: {device_name} - Warning condition detected!"
            }
            message = messages.get(severity, f"Test alert from {device_name}")
        
        # Create alert data
        alert_data = {
            "deviceId": device_id,
            "deviceName": device_name,
            "severity": severity,
            "message": message,
            "timestamp": int(time.time() * 1000),  # Milliseconds
            "status": "active",
            "source": source
        }
        
        # Send to Firebase using Admin SDK
        try:
            alerts_ref = self.db_ref.child('alerts').child(alert_id)
            alerts_ref.set(alert_data)
            
            print(f"✅ Alert sent successfully!")
            print(f"   ID: {alert_id}")
            print(f"   Severity: {severity.upper()}")
            print(f"   Device: {device_name} ({device_id})")
            print(f"   Message: {message}")
            return True
                
        except Exception as e:
            print(f"❌ Error sending alert: {e}")
            return False
    
    def send_critical_alert(self, device_id=None, message=None):
        """Send a critical test alert"""
        return self.send_alert("critical", device_id, message)
    
    def send_warning_alert(self, device_id=None, message=None):
        """Send a warning test alert"""
        return self.send_alert("warning", device_id, message)
    
    def test_all_alert_types(self, device_id=None):
        """Test all alert types with delays between them"""
        print("=" * 60)
        print("🧪 TESTING ALL ALERT TYPES")
        print("=" * 60)
        print()
        
        # Test critical alert
        print("[1/2] Testing CRITICAL alert...")
        self.send_critical_alert(device_id)
        print()
        
        # Wait 3 seconds
        print("⏳ Waiting 3 seconds before next alert...\n")
        time.sleep(3)
        
        # Test warning alert
        print("[2/2] Testing WARNING alert...")
        self.send_warning_alert(device_id)
        print()
        
        print("=" * 60)
        print("✅ All alerts sent!")
        print("=" * 60)
        print("\n💡 Check your app - you should hear the alert sounds!")
    
    def list_devices(self):
        """List all available devices"""
        devices = self._get_device_list()
        
        if not devices:
            print("❌ No devices found in database")
            return []
        
        print("=" * 60)
        print("📱 AVAILABLE DEVICES")
        print("=" * 60)
        print()
        
        device_list = []
        for device_id, device_data in devices.items():
            if isinstance(device_data, dict) and 'profile' in device_data:
                profile = device_data['profile']
                if isinstance(profile, dict):
                    name = profile.get('name', 'Unknown')
                    device_type = profile.get('type', 'Unknown')
                    print(f"  • {name}")
                    print(f"    ID: {device_id}")
                    print(f"    Type: {device_type}")
                    print()
                    device_list.append((device_id, name, device_type))
        
        print("=" * 60)
        return device_list
    
    def interactive_menu(self):
        """Interactive menu for sending alerts"""
        print("Welcome! This tool sends test alerts to Firebase.")
        print("Your app will detect them and play alert sounds.\n")
        
        while True:
            print("\n" + "=" * 60)
            print("📋 MAIN MENU")
            print("=" * 60)
            print()
            print("Options:")
            print("  1. Send CRITICAL alert")
            print("  2. Send WARNING alert")
            print("  3. Test ALL alert types (critical + warning)")
            print("  4. List available devices")
            print("  5. Exit")
            print()
            
            choice = input("Select an option (1-5): ").strip()
            
            if choice == '1':
                print()
                print("[CRITICAL ALERT]")
                print("-" * 60)
                self.send_critical_alert()
                print("\n💡 Check your app - you should hear the critical alert sound!")
                input("\nPress Enter to continue...")
                
            elif choice == '2':
                print()
                print("[WARNING ALERT]")
                print("-" * 60)
                self.send_warning_alert()
                print("\n💡 Check your app - you should hear the warning alert sound!")
                input("\nPress Enter to continue...")
                
            elif choice == '3':
                print()
                self.test_all_alert_types()
                input("\nPress Enter to continue...")
                
            elif choice == '4':
                print()
                self.list_devices()
                input("\nPress Enter to continue...")
                
            elif choice == '5' or choice.lower() == 'q':
                print("\n👋 Goodbye!")
                break
                
            else:
                print("❌ Invalid option. Please select 1-5.")
                time.sleep(1)


def main():
    """Main function"""
    import argparse
    
    parser = argparse.ArgumentParser(
        description="Send test alerts to Firebase Realtime Database",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog="""
Examples:
  # Send a critical alert
  python test_alert_sender.py --critical
  
  # Send a warning alert
  python test_alert_sender.py --warning
  
  # Test all alert types
  python test_alert_sender.py --all
  
  # Send alert to specific device
  python test_alert_sender.py --critical --device-id "your-device-id"
  
  # List all devices
  python test_alert_sender.py --list-devices
  
  # Custom message
  python test_alert_sender.py --critical --message "Custom test message"
        """
    )
    
    parser.add_argument(
        "--critical",
        action="store_true",
        help="Send a critical alert"
    )
    parser.add_argument(
        "--warning",
        action="store_true",
        help="Send a warning alert"
    )
    parser.add_argument(
        "--all",
        action="store_true",
        help="Test all alert types (critical and warning)"
    )
    parser.add_argument(
        "--device-id",
        type=str,
        help="Device ID to send alert for (default: first available device)"
    )
    parser.add_argument(
        "--message",
        type=str,
        help="Custom alert message"
    )
    parser.add_argument(
        "--list-devices",
        action="store_true",
        help="List all available devices"
    )
    parser.add_argument(
        "--service-account",
        type=str,
        help="Path to Firebase service account JSON file (required for authentication)"
    )
    parser.add_argument(
        "--database-url",
        type=str,
        help="Firebase Realtime Database URL (default: from config)"
    )
    
    args = parser.parse_args()
    
    # Initialize sender
    try:
        sender = AlertSender(
            service_account_path=args.service_account,
            database_url=args.database_url
        )
    except FileNotFoundError as e:
        print(f"❌ {e}")
        print("\n💡 To get a service account file:")
        print("   1. Go to Firebase Console > Project Settings > Service Accounts")
        print("   2. Click 'Generate New Private Key'")
        print("   3. Save the JSON file")
        print("   4. Run: python test_alert_sender.py --service-account path/to/file.json --all")
        sys.exit(1)
    except Exception as e:
        print(f"❌ Error initializing Firebase: {e}")
        sys.exit(1)
    
    # List devices if requested
    if args.list_devices:
        sender.list_devices()
        return
    
    # Check if any action is specified
    if not (args.critical or args.warning or args.all or args.list_devices):
        # No arguments provided - run interactive menu
        print("=" * 60)
        print("🎵 ALERT SENDER - INTERACTIVE MODE")
        print("=" * 60)
        print()
        sender.interactive_menu()
        return
    
    # Execute actions
    if args.all:
        sender.test_all_alert_types(args.device_id)
    elif args.critical:
        sender.send_critical_alert(args.device_id, args.message)
        print("\n💡 Check your app - you should hear the critical alert sound!")
    elif args.warning:
        sender.send_warning_alert(args.device_id, args.message)
        print("\n💡 Check your app - you should hear the warning alert sound!")


if __name__ == "__main__":
    main()

