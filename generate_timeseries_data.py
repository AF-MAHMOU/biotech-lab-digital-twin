#!/usr/bin/env python3
"""
Generate timeseries data for Firebase Realtime Database.
Generates data for:
1. 2 weeks ago: 3-4 hours of room temperature data (ESP32 outside freezer)
2. 1.5 weeks ago: 20 minutes of freezer data (ESP32 connected to actual freezer)
3. Recent: 10-20 minutes of ultra-low freezer data (-87°C to -90°C)
"""

import json
from datetime import datetime, timedelta
import random
import uuid

def generate_timeseries_data():
    """
    Generate timeseries data for the device.
    """
    device_id = "20220000007549"
    data = {}
    
    # Calculate dates (ensure they're within last 20 days)
    today = datetime.now()
    # 2 weeks ago = 14 days ago
    two_weeks_ago = today - timedelta(days=14)
    # 1.5 weeks ago = 10-11 days ago  
    one_and_half_weeks_ago = today - timedelta(days=10)
    # Recent ultra-low freezer data = 3 days ago
    recent_date = today - timedelta(days=3)
    
    print(f"Today: {today.strftime('%Y-%m-%d %H:%M')}")
    print(f"2 weeks ago: {two_weeks_ago.strftime('%Y-%m-%d')}")
    print(f"1.5 weeks ago: {one_and_half_weeks_ago.strftime('%Y-%m-%d')}")
    print(f"Recent ultra-low: {recent_date.strftime('%Y-%m-%d')}")
    
    # 1. Generate room temperature data (2 weeks ago, 3-4 hours)
    # Room temperature: 20-25°C, door might open occasionally
    room_temp_start = two_weeks_ago.replace(hour=14, minute=0, second=0, microsecond=0)
    duration_hours = 3.5  # 3.5 hours
    num_points_room = int(duration_hours * 60)  # 1 point per minute = 210 points
    
    room_date_key = room_temp_start.strftime("%Y%m%d")
    data[room_date_key] = {}
    
    door_state = 1  # 1 = closed, 0 = open
    door_status = "closed"
    
    for i in range(num_points_room):
        timestamp_dt = room_temp_start + timedelta(minutes=i)
        time_key = timestamp_dt.strftime("%H%M")
        timestamp_ms = int(timestamp_dt.timestamp() * 1000)
        
        # Room temperature: 20-25°C with small variations
        base_temp = 22.5
        temp_variation = random.uniform(-2, 2)
        temperature = round(base_temp + temp_variation, 1)
        
        # Occasionally door opens (5% chance, stays open for 2-5 minutes)
        if random.random() < 0.05 and door_state == 1:
            door_state = 0
            door_status = "open"
            door_open_duration = random.randint(2, 5)
        elif door_state == 0:
            door_open_duration -= 1
            if door_open_duration <= 0:
                door_state = 1
                door_status = "closed"
        
        # Status: mostly "online", occasionally "sensor_error" (2% chance)
        if random.random() < 0.02:
            status = "sensor_error"
            temperature = -99  # Error value
        else:
            status = "online"
        
        # Generate a push key (Firebase-style push ID)
        push_key = f"-{uuid.uuid4().hex[:16]}"
        
        if time_key not in data[room_date_key]:
            data[room_date_key][time_key] = {}
        
        data[room_date_key][time_key][push_key] = {
            "deviceId": device_id,
            "door": door_state,
            "doorStatus": door_status,
            "status": status,
            "temperatureC": temperature if status == "online" else -99,
            "timestamp": timestamp_ms
        }
    
    # 2. Generate freezer data (1.5 weeks ago, 20 minutes)
    # Freezer temperature: -20°C to -10°C, door might open briefly
    freezer_start = one_and_half_weeks_ago.replace(hour=10, minute=30, second=0, microsecond=0)
    duration_minutes = 20
    num_points_freezer = duration_minutes  # 1 point per minute = 20 points
    
    freezer_date_key = freezer_start.strftime("%Y%m%d")
    if freezer_date_key not in data:
        data[freezer_date_key] = {}
    
    door_state = 1  # Start with door closed
    door_status = "closed"
    
    for i in range(num_points_freezer):
        timestamp_dt = freezer_start + timedelta(minutes=i)
        time_key = timestamp_dt.strftime("%H%M")
        timestamp_ms = int(timestamp_dt.timestamp() * 1000)
        
        # Freezer temperature: -20°C to -10°C with small variations
        base_temp = -15.0
        temp_variation = random.uniform(-2, 2)
        temperature = round(base_temp + temp_variation, 1)
        
        # Door might open briefly (10% chance, stays open for 1-2 minutes)
        if random.random() < 0.10 and door_state == 1:
            door_state = 0
            door_status = "open"
            door_open_duration = random.randint(1, 2)
            # When door opens, temp rises slightly
            temperature = round(temperature + random.uniform(2, 5), 1)
        elif door_state == 0:
            door_open_duration -= 1
            if door_open_duration <= 0:
                door_state = 1
                door_status = "closed"
            else:
                # Temp continues to rise while door is open
                temperature = round(temperature + random.uniform(1, 3), 1)
        
        # Status: mostly "online", rarely "sensor_error" (1% chance)
        if random.random() < 0.01:
            status = "sensor_error"
            temperature = -99
        else:
            status = "online"
        
        # Generate a push key (Firebase-style push ID)
        push_key = f"-{uuid.uuid4().hex[:16]}"
        
        if time_key not in data[freezer_date_key]:
            data[freezer_date_key][time_key] = {}
        
        data[freezer_date_key][time_key][push_key] = {
            "deviceId": device_id,
            "door": door_state,
            "doorStatus": door_status,
            "status": status,
            "temperatureC": temperature if status == "online" else -99,
            "timestamp": timestamp_ms
        }
    
    # 3. Generate ultra-low freezer data (recent, 10-15 minutes)
    # Ultra-low freezer temperature: -87°C to -90°C
    ultra_low_start = recent_date.replace(hour=15, minute=0, second=0, microsecond=0)
    duration_minutes = 10  # 10 minutes = 10 data points
    num_points_ultra = duration_minutes
    
    ultra_date_key = ultra_low_start.strftime("%Y%m%d")
    if ultra_date_key not in data:
        data[ultra_date_key] = {}
    
    door_state = 1  # Start with door closed
    door_status = "closed"
    
    for i in range(num_points_ultra):
        timestamp_dt = ultra_low_start + timedelta(minutes=i)
        time_key = timestamp_dt.strftime("%H%M")
        timestamp_ms = int(timestamp_dt.timestamp() * 1000)
        
        # Ultra-low freezer temperature: -87°C to -90°C with small variations
        base_temp = -88.5
        temp_variation = random.uniform(-1.5, 1.5)
        temperature = round(base_temp + temp_variation, 1)
        
        # Door stays closed (ultra-low freezers rarely opened)
        # Status: always "online" for ultra-low data
        status = "online"
        
        # Generate a push key (Firebase-style push ID)
        push_key = f"-{uuid.uuid4().hex[:16]}"
        
        if time_key not in data[ultra_date_key]:
            data[ultra_date_key][time_key] = {}
        
        data[ultra_date_key][time_key][push_key] = {
            "deviceId": device_id,
            "door": door_state,
            "doorStatus": door_status,
            "status": status,
            "temperatureC": temperature,
            "timestamp": timestamp_ms
        }
    
    return data

if __name__ == "__main__":
    print("Generating timeseries data...")
    data = generate_timeseries_data()
    
    output_file = "timeseries_data.json"
    with open(output_file, 'w', encoding='utf-8') as f:
        json.dump(data, f, indent=2, ensure_ascii=False)
    
    print(f"\nGenerated timeseries data saved to: {output_file}")
    
    # Print summary
    total_points = 0
    for date_key, time_data in data.items():
        points = sum(len(entries) for entries in time_data.values())
        total_points += points
        date_obj = datetime.strptime(date_key, "%Y%m%d")
        print(f"  - {date_obj.strftime('%Y-%m-%d')}: {points} data points")
    
    print(f"\nTotal data points: {total_points}")
    print(f"\nData structure matches Firebase format:")
    print("  /timeseries/{deviceId}/{date}/{time}/{pushKey}")
    print(f"\nTo import to Firebase:")
    print(f"  1. Open Firebase Console")
    print(f"  2. Go to Realtime Database")
    print(f"  3. Navigate to /timeseries/20220000007549")
    print(f"  4. Import the JSON file")

