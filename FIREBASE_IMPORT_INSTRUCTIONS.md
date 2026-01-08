# Instructions for Adding Timeseries Data to Firebase

## Correct Path Structure

The data should be added under:
```
/organizations/{yourOrgId}/timeseries/20220000007549/20260105/
```

**Important:** Do NOT use `.json` extension. Just use the time as the key name.

## Step-by-Step Instructions

1. Open Firebase Console → Realtime Database
2. Navigate to: `/organizations/{yourOrgId}/timeseries/20220000007549/`
3. If `20260105` folder doesn't exist, create it (click "+" next to the device ID)
4. Click on `20260105` to enter that date folder
5. For each time entry (0820, 0825, 0830, etc.):
   - Click "+" to add a new child
   - Key name: `0820` (just the time, NO .json extension)
   - Value: Paste the JSON object for that time from the file

## Example Entry

For time `0820`, the key should be: `0820` (not `0820.json`)
And the value should be:
```json
{
  "deviceId": "20220000007549",
  "door": 1,
  "doorStatus": "closed",
  "serviceStatus": "OK",
  "status": "online",
  "temperatureC": {
    "air": -76.5,
    "mass": -76.5
  },
  "timestamp": 1767590400000,
  "vibRms": 0
}
```

## Key Rules

- Key names cannot contain: `$` `#` `[` `]` `/` `.`
- Key names in this case are just numbers: `0820`, `0825`, etc. (these are valid)
- Values are JSON objects (paste the entire object)
- No file extensions (.json) should be in key names
