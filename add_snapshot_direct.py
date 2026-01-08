#!/usr/bin/env python3
"""
Generate complete JSON for Firebase snapshot import
"""
import json

# Snapshot data
snapshot_json = {
    "organizations": {
        "-GIU_MIGRATION_202501": {
            "devices": {
                "20220000007549": {
                    "snapshots": {
                        "1765711252302": {
                            "url": "https://res.cloudinary.com/dmnobzmu5/image/upload/v1767597907/device_20220000007549_1765711252302_1_wo3uhh.jpg",
                            "publicId": "device_20220000007549_1765711252302_1_wo3uhh",
                            "timestamp": 1765711252302
                        }
                    },
                    "latestSnapshot": {
                        "url": "https://res.cloudinary.com/dmnobzmu5/image/upload/v1767597907/device_20220000007549_1765711252302_1_wo3uhh.jpg",
                        "publicId": "device_20220000007549_1765711252302_1_wo3uhh",
                        "timestamp": 1765711252302
                    }
                }
            }
        }
    }
}

print("COMPLETE JSON FOR FIREBASE IMPORT:")
print("=" * 80)
print(json.dumps(snapshot_json, indent=2))
print("=" * 80)
print("\nHOW TO USE:")
print("1. Copy the JSON above")
print("2. In Firebase Console -> Realtime Database")
print("3. Click the three dots (menu) at the root level")
print("4. Select 'Import JSON'")
print("5. Paste the JSON")
print("6. Click 'Import'")
print("\nNOTE: This will add data to /organizations/-GIU_MIGRATION_202501/devices/20220000007549/")
print("Make sure this path exists in your database!")
