# How to Import Timeseries Data to Firebase

## Data Summary
- **Device ID**: 20220000007549
- **Date 1**: 2025-11-09 (2 weeks ago) - 210 data points (3.5 hours of room temp data)
- **Date 2**: 2025-11-13 (1.5 weeks ago) - 20 data points (20 minutes of freezer data)

## Import Steps

### Option 1: Import via Firebase Console (Recommended)

1. **Open Firebase Console**
   - Go to https://console.firebase.google.com
   - Select your project: `biotech-lab-digital-twin`

2. **Navigate to Realtime Database**
   - Click on "Realtime Database" in the left menu
   - Make sure you're in the correct database (not Firestore)

3. **Navigate to the timeseries path**
   - The path should be: `/timeseries/20220000007549`
   - If this path doesn't exist, you may need to create it first

4. **Import the data**
   - You have two options:

   **Option A: Import entire JSON file**
   - Click on the `20220000007549` node
   - Click the "..." menu (three dots)
   - Select "Import JSON"
   - Paste the entire contents of `timeseries_data.json`
   - Click "Import"

   **Option B: Import date by date (if Option A doesn't work)**
   - Click on `20220000007549` node
   - Create a new child node with key `20251109`
   - Click on `20251109`
   - Import JSON for just that date from the file
   - Repeat for `20251113`

### Option 2: Import via Firebase CLI

```bash
# Install Firebase CLI if not already installed
npm install -g firebase-tools

# Login to Firebase
firebase login

# Import the data
firebase database:set /timeseries/20220000007549 timeseries_data.json --project biotech-lab-digital-twin
```

### Option 3: Import via REST API (Programmatic)

You can use the Firebase REST API to import the data programmatically.

## Verify the Import

After importing, verify the data:

1. In Firebase Console, navigate to `/timeseries/20220000007549`
2. You should see two date nodes: `20251109` and `20251113`
3. Click on `20251109` - you should see time keys like `1400`, `1401`, etc.
4. Click on one time key - you should see the data structure with:
   - `deviceId`: "20220000007549"
   - `door`: 1 or 0
   - `doorStatus`: "closed" or "open"
   - `status`: "online" or "sensor_error"
   - `temperatureC`: a number (or -99 for errors)
   - `timestamp`: a large number (milliseconds since epoch)

## Troubleshooting

### Data doesn't appear in the app

1. **Check the path**: Make sure data is at `/timeseries/20220000007549/` not `/timeseries/20220000007549/20251109/` directly
2. **Check timestamps**: The app filters by timestamp range. Make sure your custom date range includes:
   - Start date: Before 2025-11-09
   - End date: After 2025-11-13
3. **Refresh the app**: Close and reopen the app, or pull to refresh
4. **Check device ID**: Make sure you're viewing the correct device (20220000007549)

### Timestamp format issues

The timestamps are in **milliseconds** since Unix epoch. Example:
- `1762689600000` = November 9, 2025 14:00:00 UTC

If you see timestamps that look wrong, they should be 13 digits (milliseconds).

## Data Structure

The JSON structure matches Firebase format:
```
/timeseries/
  └── 20220000007549/
      ├── 20251109/
      │   ├── 1400/
      │   │   ├── deviceId: "20220000007549"
      │   │   ├── door: 1
      │   │   ├── doorStatus: "closed"
      │   │   ├── status: "online"
      │   │   ├── temperatureC: 24.3
      │   │   └── timestamp: 1762689600000
      │   ├── 1401/ ...
      │   └── ...
      └── 20251113/
          ├── 1030/ ...
          └── ...
```

## Notes

- The data includes realistic temperature variations
- Door opens/closes are simulated
- Occasional sensor errors are included (2% for room temp, 1% for freezer)
- All timestamps are in milliseconds and correctly formatted

