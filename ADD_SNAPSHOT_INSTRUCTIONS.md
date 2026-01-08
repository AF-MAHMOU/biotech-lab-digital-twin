# How to Add Snapshot to Firebase (Manual Method)

## ⚠️ DO NOT Import JSON at Root Level
Importing JSON at the root level will **OVERWRITE** your entire database!

## ✅ Correct Method: Manual Addition

### Step 1: Add Snapshot to `/snapshots/{timestamp}`

1. Open Firebase Console → Realtime Database
2. Navigate to: `/organizations/-GIU_MIGRATION_202501/devices/20220000007549/`
3. If `snapshots` doesn't exist:
   - Click "+" next to `20220000007549`
   - Key: `snapshots`
   - Type: Leave empty or set as `object`
   - Click "Add"
4. Click on `snapshots` to enter it
5. Click "+" to add a new child
6. Key: `1765711252302` (just the number, no quotes or special characters)
7. Type: `object`
8. Value: Paste this JSON:
   ```json
   {
     "url": "https://res.cloudinary.com/dmnobzmu5/image/upload/v1767597907/device_20220000007549_1765711252302_1_wo3uhh.jpg",
     "publicId": "device_20220000007549_1765711252302_1_wo3uhh",
     "timestamp": 1765711252302
   }
   ```
9. Click "Add" or "Save"

### Step 2: Add/Update `latestSnapshot`

1. Navigate back to: `/organizations/-GIU_MIGRATION_202501/devices/20220000007549/`
2. If `latestSnapshot` exists, click on it to edit
3. If `latestSnapshot` doesn't exist:
   - Click "+" next to `20220000007549`
   - Key: `latestSnapshot`
   - Type: `object`
4. Value: Paste the same JSON as above
5. Click "Save"

## ✅ That's it!

The snapshot should now appear in your app without overwriting any existing data.
