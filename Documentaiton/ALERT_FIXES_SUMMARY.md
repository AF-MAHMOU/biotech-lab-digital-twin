# Archived: Alert Timestamp & Source Field Fixes

> **Note**: This document is archived. For current alert system information, see [Alert System Guide](./ALERT_SYSTEM_GUIDE.md)

---

# Alert Timestamp & Source Field Fixes (Historical)

## Issues Fixed (Historical Context)

These issues have been resolved. Current alert system documentation covers the correct format and usage.
- Telemetry alerts: stored in **milliseconds** (`1761244858322`)
- Logical alerts: stored in **seconds** (`~/ 1000`)
- AlertModel expected milliseconds, causing wrong dates ("21313151 days ago")

**Solution:**
- ✅ All alerts now use **milliseconds** consistently
- ✅ Updated `logical_alert_service.dart` - removed `~/ 1000`
- ✅ Updated `device_provider.dart` - removed `~/ 1000` 
- ✅ Updated Cloud Function - uses `Date.now()` (milliseconds)
- ✅ AlertModel now handles **both formats** for backward compatibility:
  - If timestamp < 946684800000 (year 2001), assumes seconds → converts to ms
  - Otherwise, treats as milliseconds

**Files Changed:**
- `lib/services/logical_alert_service.dart` - line 616
- `lib/state/devices/device_provider.dart` - lines 226, 252
- `lib/data/models/alert_model.dart` - `_normalizeTimestamp()` helper
- `functions/src/index.ts` - line 342

### 2. ✅ Missing Source Field (Bug B)

**Problem:**
- No way to distinguish telemetry alerts from logical alerts
- Can't filter by source in UI

**Solution:**
- ✅ Added `source` field to all alerts:
  - `'source': 'telemetry'` - for device telemetry alerts
  - `'source': 'logical'` - for logical/system alerts
- ✅ Updated AlertModel to include optional `source` field
- ✅ Updated both Flutter service and Cloud Function

**Files Changed:**
- `lib/data/models/alert_model.dart` - added `source` field
- `lib/services/logical_alert_service.dart` - line 619
- `lib/state/devices/device_provider.dart` - line 229
- `functions/src/index.ts` - line 345

### 3. ✅ Permission Updates (Optional)

**Current Rules:**
- Only owner/admin/tech can create alerts from Flutter
- Cloud Functions use Admin SDK (bypasses rules)

**Updated Rules:**
- Added `tech` role to alert creation permissions (line 118 in `fixed_rules.json`)
- Tech users can now create logical alerts from Flutter service

**Note:** Cloud Functions bypass rules anyway, so this mainly affects Flutter service as backup.

---

## Testing

### Verify Timestamp Fix:
1. Create a new logical alert
2. Check Firebase → alerts → verify timestamp is large number (milliseconds)
3. Check UI - should show correct "X minutes ago" instead of "21313151 days ago"

### Verify Source Field:
1. Check Firebase → alerts → new alerts should have `source: 'logical'` or `source: 'telemetry'`
2. In Flutter, you can filter:
   ```dart
   final telemetryAlerts = alerts.where((a) => a.source == 'telemetry').toList();
   final logicalAlerts = alerts.where((a) => a.source == 'logical').toList();
   ```

### Backward Compatibility:
- Old alerts with seconds timestamps will still display correctly
- Old alerts without `source` field will have `source: null`

---

## Next Steps

1. ✅ All fixes applied
2. ⏳ Test with new alerts (should show correct timestamps)
3. ⏳ Apply updated Firebase rules (if you want tech users to create alerts)
4. ⏳ Deploy Cloud Function (for independent operation)

---

## Example Usage (Filtering by Source)

```dart
// In your alerts screen
final allAlerts = deviceProvider.alerts;

// Show only telemetry alerts
final telemetryAlerts = allAlerts.where((a) => a.source == 'telemetry').toList();

// Show only logical/system alerts  
final logicalAlerts = allAlerts.where((a) => a.source == 'logical').toList();

// Show all alerts (backward compatible)
final allAlertsCompat = allAlerts.where((a) => a.source == null || a.source == 'telemetry' || a.source == 'logical').toList();
```

