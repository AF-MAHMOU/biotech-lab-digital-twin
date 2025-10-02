#!/usr/bin/env python3
"""
Script to update Firebase Realtime Database security rules
"""

import json
import firebase_admin
from firebase_admin import credentials, db

def update_firebase_rules():
    """Update Firebase Realtime Database security rules"""
    
    # Initialize Firebase Admin SDK
    cred = credentials.Certificate('Firebase Data/biotech-lab-digital-twin-firebase-adminsdk-fbsvc-57ce8388fe.json')
    firebase_admin.initialize_app(cred, {
        'databaseURL': 'https://biotech-lab-digital-twin-default-rtdb.europe-west1.firebasedatabase.app/'
    })
    
    # Read the updated rules
    with open('Firebase Data/fixed_rules.json', 'r') as f:
        rules = json.load(f)
    
    print("Updating Firebase security rules...")
    print(f"New rules: {json.dumps(rules, indent=2)}")
    
    # Note: Firebase Admin SDK doesn't have a direct method to update rules
    # Rules need to be updated through Firebase Console or Firebase CLI
    print("\n⚠️  IMPORTANT: Firebase Admin SDK cannot update security rules directly.")
    print("Please update the rules manually in Firebase Console:")
    print("1. Go to Firebase Console > Realtime Database > Rules")
    print("2. Copy the rules from 'Firebase Data/fixed_rules.json'")
    print("3. Paste and publish the rules")
    
    print("\nOr use Firebase CLI:")
    print("firebase deploy --only database")

if __name__ == "__main__":
    update_firebase_rules()
