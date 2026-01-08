#!/usr/bin/env python3
import json
from datetime import datetime, timedelta
import time

# Get current time and time one hour ago
now = datetime.now()
hour_ago = now - timedelta(hours=1)

# Format date as YYYYMMDD
date_str = now.strftime("%Y%m%d")

# Generate data points for the past hour (12 points, every 5 minutes)
data = {}
time_key = hour_ago.replace(minute=(hour_ago.minute // 5) * 5, second=0, microsecond=0)

for i in range(12):
    # Format time as HHMM
    time_str = time_key.strftime("%H%M")
    
    # Calculate timestamp in milliseconds
    timestamp_ms = int(time_key.timestamp() * 1000)
    
    # Temperature varies from -76°C (closed) to -35°C (open)
    if i < 3:
        # First 15 minutes: door closed, stable at -76°C
        temp = -76.5 + (i * 0.3)
        door = 1
        door_status = "closed"
    elif i < 6:
        # Next 15 minutes: door opens, temperature rises
        temp = -45.3 + ((i - 3) * 7.1)
        door = 0
        door_status = "open"
    elif i < 7:
        # Door closes
        temp = -42.5
        door = 1
        door_status = "closed"
    else:
        # Door closed, cooling down
        temp = -58.3 + ((i - 7) * -2.1)
        door = 1
        door_status = "closed"
    
    data[time_str] = {
        "deviceId": "20220000007549",
        "door": door,
        "doorStatus": door_status,
        "serviceStatus": "OK",
        "status": "online",
        "temperatureC": {
            "air": round(temp, 1),
            "mass": round(temp, 1)
        },
        "timestamp": timestamp_ms,
        "vibRms": 0
    }
    
    # Move to next 5-minute interval
    time_key += timedelta(minutes=5)

# Create final JSON structure
result = {
    date_str: data
}

# Print JSON
print(json.dumps(result, indent=2))
