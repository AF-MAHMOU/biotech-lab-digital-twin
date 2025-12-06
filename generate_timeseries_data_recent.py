#!/usr/bin/env python3
"""
Generate timeseries data with more recent dates to ensure visibility.
"""

import json
from datetime import datetime, timedelta
import random

def generate_timeseries_data():
    """
    Generate timeseries data for the device with recent dates.
    """
    device_id = "20220000007549"
    data = {}
    
    # Calculate dates (more recent to ensure they show up)
    today = datetime.now()
    # Use 5 days ago and 3 days ago to ensure they're definitely visible
    room_temp_date = today - timedelta(days=5)
    freezer_date = today - timedelta(days=3)
    
    print(f"Today: {today.strftime('%Y-%m-%d %H:%M')}")
    print(f"Room temp data date: {room_temp_date.strftime('%Y-%m-%d')}")
    print(f"Freezer data date: {freezer_date.strftime('%Y-%m-%d')}")
    
    # 1. Generate room temperature data (5 days ago, 3.5 hours)
    room_temp_start = room_temp_date.replace(hour=14, minute=0, second=0, microsecond=0)
    duration_hours = 3.5
    num_points_room = int(duration_hours * 60)  # 210 points
    
    room_date_key = room_temp_start.strftime("%Y%m%d")
    data[room_date_key] = {}
    
    door_state = 1
    door_status = "closed"
    door_open_duration = 0
    
    for i in range(num_points_room):
        timestamp_dt = room_temp_start + timedelta(minutes=i)
        time_key = timestamp_dt.strftime("%H%M")
        # Ensure timestamp is in milliseconds
        timestamp_ms = int(timestamp_dt.timestamp() * 1000)
        
        # Room temperature: 20-25°C
        base_temp = 22.5
        temp_variation = random.uniform(-2, 2)
        temperature = round(base_temp + temp_variation, 1)
        
        # Door logic
        if door_open_duration > 0:
            door_open_duration -= 1
            if door_open_duration <= 0:
                door_state = 1
                door_status = "closed"
        elif random.random() < 0.05 and door_state == 1:
            door_state = 0
            door_status = "open"
            door_open_duration = random.randint(2, 5)
        
        # Status
        if random.random() < 0.02:
            status = "sensor_error"
            temperature = -99
        else:
            status = "online"
        
        data[room_date_key][time_key] = {
            "deviceId": device_id,
            "door": door_state,
            "doorStatus": door_status,
            "status": status,
            "temperatureC": temperature if status == "online" else -99,
            "timestamp": timestamp_ms
        }
    
    # 2. Generate freezer data (3 days ago, 20 minutes)
    freezer_start = freezer_date.replace(hour=10, minute=30, second=0, microsecond=0)
    duration_minutes = 20
    num_points_freezer = duration_minutes
    
    freezer_date_key = freezer_start.strftime("%Y%m%d")
    if freezer_date_key not in data:
        data[freezer_date_key] = {}
    
    door_state = 1
    door_status = "closed"
    door_open_duration = 0
    
    for i in range(num_points_freezer):
        timestamp_dt = freezer_start + timedelta(minutes=i)
        time_key = timestamp_dt.strftime("%H%M")
        timestamp_ms = int(timestamp_dt.timestamp() * 1000)
        
        # Freezer temperature: -20°C to -10°C
        base_temp = -15.0
        temp_variation = random.uniform(-2, 2)
        temperature = round(base_temp + temp_variation, 1)
        
        # Door logic
        if door_open_duration > 0:
            door_open_duration -= 1
            if door_open_duration <= 0:
                door_state = 1
                door_status = "closed"
            else:
                temperature = round(temperature + random.uniform(1, 3), 1)
        elif random.random() < 0.10 and door_state == 1:
            door_state = 0
            door_status = "open"
            door_open_duration = random.randint(1, 2)
            temperature = round(temperature + random.uniform(2, 5), 1)
        
        # Status
        if random.random() < 0.01:
            status = "sensor_error"
            temperature = -99
        else:
            status = "online"
        
        data[freezer_date_key][time_key] = {
            "deviceId": device_id,
            "door": door_state,
            "doorStatus": door_status,
            "status": status,
            "temperatureC": temperature if status == "online" else -99,
            "timestamp": timestamp_ms
        }
    
    return data

if __name__ == "__main__":
    print("Generating timeseries data with recent dates...")
    data = generate_timeseries_data()
    
    output_file = "timeseries_data.json"
    with open(output_file, 'w', encoding='utf-8') as f:
        json.dump(data, f, indent=2, ensure_ascii=False)
    
    print(f"\nGenerated timeseries data saved to: {output_file}")
    
    # Print summary with timestamp verification
    total_points = 0
    for date_key in sorted(data.keys()):
        points = len(data[date_key])
        total_points += points
        date_obj = datetime.strptime(date_key, "%Y%m%d")
        
        # Check first and last timestamps
        time_keys = sorted(data[date_key].keys())
        first_entry = data[date_key][time_keys[0]]
        last_entry = data[date_key][time_keys[-1]]
        
        first_ts = first_entry['timestamp'] / 1000
        last_ts = last_entry['timestamp'] / 1000
        first_dt = datetime.fromtimestamp(first_ts)
        last_dt = datetime.fromtimestamp(last_ts)
        
        print(f"\n{date_obj.strftime('%Y-%m-%d')} ({date_key}):")
        print(f"  Data points: {points}")
        print(f"  First timestamp: {first_dt.strftime('%Y-%m-%d %H:%M:%S')} ({first_entry['timestamp']})")
        print(f"  Last timestamp: {last_dt.strftime('%Y-%m-%d %H:%M:%S')} ({last_entry['timestamp']})")
        print(f"  Days from today: {(datetime.now() - first_dt).days}")
    
    print(f"\nTotal data points: {total_points}")
    print(f"\nFirebase path: /timeseries/20220000007549/")

