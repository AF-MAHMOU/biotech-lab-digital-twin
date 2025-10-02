#!/usr/bin/env python3
"""
Test script to check Firebase permissions and user roles
"""

import json
import firebase_admin
from firebase_admin import credentials, db

def test_firebase_permissions():
    """Test Firebase permissions and user roles"""
    
    # Initialize Firebase Admin SDK
    cred = credentials.Certificate('Firebase Data/biotech-lab-digital-twin-firebase-adminsdk-fbsvc-57ce8388fe.json')
    firebase_admin.initialize_app(cred, {
        'databaseURL': 'https://biotech-lab-digital-twin-default-rtdb.europe-west1.firebasedatabase.app/'
    })
    
    print("🔍 Testing Firebase Permissions...")
    
    # Check current rules
    try:
        rules_ref = db.reference('.settings/rules')
        rules = rules_ref.get()
        print(f"📋 Current Firebase Rules:")
        print(json.dumps(rules, indent=2))
    except Exception as e:
        print(f"❌ Error getting rules: {e}")
    
    # Check user data
    try:
        user_id = 'MI9BTPUws8W6opDLnbo2SA0PcO73'
        user_ref = db.reference(f'users/{user_id}')
        user_data = user_ref.get()
        print(f"\n👤 User Data for {user_id}:")
        print(json.dumps(user_data, indent=2))
    except Exception as e:
        print(f"❌ Error getting user data: {e}")
    
    # Check configs data
    try:
        config_ref = db.reference('configs')
        config_data = config_ref.get()
        print(f"\n⚙️ Configs Data:")
        print(json.dumps(config_data, indent=2))
    except Exception as e:
        print(f"❌ Error getting configs: {e}")
    
    # Test writing to configs
    try:
        test_config = {
            't_min': 35.0,
            't_max': 40.0
        }
        test_ref = db.reference('configs/test_device')
        test_ref.set(test_config)
        print(f"\n✅ Successfully wrote test config: {test_config}")
        
        # Clean up test data
        test_ref.delete()
        print("🧹 Cleaned up test data")
        
    except Exception as e:
        print(f"❌ Error writing to configs: {e}")

if __name__ == "__main__":
    test_firebase_permissions()
