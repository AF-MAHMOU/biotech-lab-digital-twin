#!/usr/bin/env python3
"""
Script to add a snapshot to Firebase Realtime Database manually.

Usage:
    python add_snapshot_to_firebase.py

This script generates the JSON structure needed to add a snapshot to Firebase.
You'll need to manually paste this into Firebase Console.
"""

import json
from datetime import datetime

# Snapshot details from Cloudinary URL
CLOUDINARY_URL = "https://res.cloudinary.com/dmnobzmu5/image/upload/v1767597907/device_20220000007549_1765711252302_1_wo3uhh.jpg"

# Extract public_id from URL
# URL format: https://res.cloudinary.com/{cloud_name}/image/upload/{version}/{public_id}.{format}
# From the URL: device_20220000007549_1765711252302_1_wo3uhh.jpg
# The public_id is: device_20220000007549_1765711252302_1_wo3uhh
PUBLIC_ID = "device_20220000007549_1765711252302_1_wo3uhh"

# Extract timestamp from filename (1765711252302)
# This appears to be the timestamp in milliseconds
TIMESTAMP_MS = 1765711252302

# Device ID from the filename
DEVICE_ID = "20220000007549"

# Organization ID - UPDATE THIS with your actual org ID
ORG_ID = "-GIU_MIGRATION_202501"  # Change this to your organization ID

# Create the snapshot object
snapshot_data = {
    "url": CLOUDINARY_URL,
    "publicId": PUBLIC_ID,
    "timestamp": TIMESTAMP_MS
}

# Firebase path structure
firebase_path = f"/organizations/{ORG_ID}/devices/{DEVICE_ID}/snapshots/{TIMESTAMP_MS}"

print("=" * 80)
print("FIREBASE SNAPSHOT DATA")
print("=" * 80)
print(f"\nFirebase Path:")
print(firebase_path)
print(f"\nSnapshot JSON (paste this as the value):")
print(json.dumps(snapshot_data, indent=2))
print("\n" + "=" * 80)
print("INSTRUCTIONS:")
print("=" * 80)
print("""
1. Open Firebase Console -> Realtime Database
2. Navigate to the path shown above
3. Click the "+" button to add a new child
4. Key: """ + str(TIMESTAMP_MS) + """ (the timestamp number)
5. Value: Paste the JSON above
6. Click Save

Additionally, update the latestSnapshot node:
- Path: /organizations/""" + ORG_ID + """/devices/""" + DEVICE_ID + """/latestSnapshot
- Value: Same JSON as above

The snapshot should now appear in the app!
""")

# Also generate the latestSnapshot data
print("\n" + "=" * 80)
print("LATEST SNAPSHOT NODE")
print("=" * 80)
print(f"\nFirebase Path:")
print(f"/organizations/{ORG_ID}/devices/{DEVICE_ID}/latestSnapshot")
print(f"\nValue (same JSON):")
print(json.dumps(snapshot_data, indent=2))
print("\n" + "=" * 80)
