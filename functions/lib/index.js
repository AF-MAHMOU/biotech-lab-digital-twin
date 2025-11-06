"use strict";
Object.defineProperty(exports, "__esModule", { value: true });
exports.checkLogicalAlerts = void 0;
const functions = require("firebase-functions");
const admin = require("firebase-admin");
const fs = require("fs");
const path = require("path");
// Initialize Firebase Admin SDK
// When deployed to Firebase Functions, uses default credentials automatically
// For local testing, can use service account file if available
if (!admin.apps.length) {
    try {
        // Try to use service account file (for local development/testing)
        const serviceAccountPath = path.join(__dirname, '../biotech-lab-digital-twin-d9ea04e91554.json');
        if (fs.existsSync(serviceAccountPath)) {
            const serviceAccount = JSON.parse(fs.readFileSync(serviceAccountPath, 'utf8'));
            admin.initializeApp({
                credential: admin.credential.cert(serviceAccount),
                databaseURL: 'https://biotech-lab-digital-twin-default-rtdb.europe-west1.firebasedatabase.app',
            });
            console.log('✅ Firebase Admin initialized with service account: logical-alerts-bot');
        }
        else {
            // Use default credentials (works in deployed Functions environment)
            admin.initializeApp({
                databaseURL: 'https://biotech-lab-digital-twin-default-rtdb.europe-west1.firebasedatabase.app',
            });
            console.log('✅ Firebase Admin initialized with default credentials');
        }
    }
    catch (error) {
        // Fallback to default initialization
        admin.initializeApp({
            databaseURL: 'https://biotech-lab-digital-twin-default-rtdb.europe-west1.firebasedatabase.app',
        });
        console.log('✅ Firebase Admin initialized with default credentials (fallback)');
    }
}
/**
 * Scheduled function that runs every 5 minutes to check for logical alert conditions
 * across all devices in the database.
 *
 * This runs independently of user activity and ensures continuous monitoring.
 */
exports.checkLogicalAlerts = functions.pubsub
    .schedule('every 5 minutes')
    .timeZone('UTC')
    .onRun(async (context) => {
    console.log('🔍 Running logical alert checks...');
    const db = admin.database();
    const devicesRef = db.ref('devices');
    try {
        // Get all devices
        const devicesSnapshot = await devicesRef.once('value');
        const devices = devicesSnapshot.val();
        if (!devices) {
            console.log('ℹ️ No devices found');
            return null;
        }
        const deviceIds = Object.keys(devices);
        console.log(`📊 Checking ${deviceIds.length} devices`);
        // Check each device
        const checkPromises = deviceIds.map((deviceId) => checkDeviceConditions(db, deviceId, devices[deviceId]));
        await Promise.all(checkPromises);
        console.log('✅ Logical alert checks completed');
        return null;
    }
    catch (error) {
        console.error('❌ Error in logical alert checks:', error);
        return null;
    }
});
/**
 * Check all logical conditions for a specific device
 */
async function checkDeviceConditions(db, deviceId, deviceData) {
    try {
        const liveData = deviceData?.liveData;
        if (!liveData) {
            return; // No live data available
        }
        // 1. Check door conditions
        await checkDoorConditions(db, deviceId, deviceData, liveData);
        // 2. Check temperature conditions
        await checkTemperatureConditions(db, deviceId, deviceData, liveData);
        // 3. Check for missing data
        await checkMissingData(db, deviceId, deviceData, liveData);
        // 4. Check device type specific conditions
        await checkDeviceTypeSpecificConditions(db, deviceId, deviceData, liveData);
    }
    catch (error) {
        console.error(`❌ Error checking device ${deviceId}:`, error);
    }
}
/**
 * Check door-related conditions
 */
async function checkDoorConditions(db, deviceId, deviceData, liveData) {
    const doorStatus = liveData.doorStatus;
    const timestamp = liveData.timestamp;
    if (!doorStatus || !timestamp)
        return;
    // Normalize timestamp - handle both seconds and milliseconds
    const timestampMs = timestamp < 1000000000000 ? timestamp * 1000 : timestamp;
    const now = Date.now(); // Current time in milliseconds
    const timeSinceUpdate = Math.floor((now - timestampMs) / 1000); // Convert to seconds for comparison
    const doorOpenThreshold = 30 * 60; // 30 minutes in seconds
    const doorClosedThreshold = 4 * 24 * 60 * 60; // 4 days in seconds
    // Check if door is open too long
    if (doorStatus.toLowerCase() === 'open' && timeSinceUpdate >= doorOpenThreshold) {
        const minutes = Math.floor(timeSinceUpdate / 60);
        await createAlert(db, deviceId, deviceData, {
            type: 'door_open_too_long',
            severity: 'warning',
            message: `Door has been open for ${minutes} minutes. This may affect device performance.`,
        });
    }
    // Check if door closed too long
    if (doorStatus.toLowerCase() === 'closed' && timeSinceUpdate >= doorClosedThreshold) {
        const days = Math.floor(timeSinceUpdate / 86400);
        await createAlert(db, deviceId, deviceData, {
            type: 'door_closed_too_long',
            severity: 'warning',
            message: `Door has been closed for ${days} days. Device may not be in use or sensor may be faulty.`,
        });
    }
}
/**
 * Check temperature conditions
 */
async function checkTemperatureConditions(db, deviceId, deviceData, liveData) {
    const temperature = liveData.temperatureC;
    if (temperature === undefined || temperature === null)
        return;
    const config = deviceData?.config;
    const deviceType = deviceData?.type?.toLowerCase();
    // Get temperature range from config or defaults
    let minTemp;
    let maxTemp;
    if (config?.tMin && config?.tMax && config.tMin !== 0 && config.tMax !== 0) {
        minTemp = config.tMin;
        maxTemp = config.tMax;
    }
    else {
        // Use device type defaults
        switch (deviceType) {
            case 'freezer':
                minTemp = -86.0;
                maxTemp = -60.0;
                break;
            case 'incubator':
                minTemp = 35.0;
                maxTemp = 42.0;
                break;
            case 'centrifuge':
                minTemp = 0.0;
                maxTemp = 40.0;
                break;
            case 'microscope':
                minTemp = 15.0;
                maxTemp = 35.0;
                break;
            default:
                minTemp = -50.0;
                maxTemp = 50.0;
        }
    }
    // Check if temperature is out of range
    if (temperature < minTemp || temperature > maxTemp) {
        await createAlert(db, deviceId, deviceData, {
            type: 'temperature_out_of_range',
            severity: 'critical',
            message: `Temperature (${temperature.toFixed(1)}°C) is outside range (${minTemp}°C - ${maxTemp}°C).`,
        });
    }
    // Freezer-specific: Check if temperature too high
    if (deviceType === 'freezer' && temperature > -20) {
        await createAlert(db, deviceId, deviceData, {
            type: 'freezer_temperature_high',
            severity: 'critical',
            message: `Freezer temperature (${temperature.toFixed(1)}°C) is critically high. Contents may be compromised.`,
        });
    }
}
/**
 * Check for missing data
 */
async function checkMissingData(db, deviceId, deviceData, liveData) {
    const timestamp = liveData.timestamp;
    if (!timestamp) {
        await createAlert(db, deviceId, deviceData, {
            type: 'no_data',
            severity: 'critical',
            message: 'No telemetry data received from device. Device may be offline or malfunctioning.',
        });
        return;
    }
    // Normalize timestamp - handle both seconds and milliseconds
    const timestampMs = timestamp < 1000000000000 ? timestamp * 1000 : timestamp;
    const now = Date.now(); // Current time in milliseconds
    const timeSinceLastData = Math.floor((now - timestampMs) / 1000); // Convert to seconds for comparison
    const expectedInterval = deviceData?.config?.dataIntervalSeconds || 30;
    const noDataThreshold = 60 * 60; // 1 hour
    // If no data for longer than expected interval + threshold
    if (timeSinceLastData >= (expectedInterval * 2 + noDataThreshold)) {
        const hours = Math.floor(timeSinceLastData / 3600);
        await createAlert(db, deviceId, deviceData, {
            type: 'data_missing',
            severity: 'warning',
            message: `No telemetry data received for ${hours} hours. Expected interval: ${expectedInterval}s.`,
        });
    }
}
/**
 * Check device type specific conditions
 */
async function checkDeviceTypeSpecificConditions(db, deviceId, deviceData, liveData) {
    const deviceType = deviceData?.type?.toLowerCase();
    switch (deviceType) {
        case 'incubator':
            await checkIncubatorConditions(db, deviceId, deviceData, liveData);
            break;
        case 'centrifuge':
            await checkCentrifugeConditions(db, deviceId, deviceData, liveData);
            break;
        // Add more device types as needed
    }
}
/**
 * Check incubator-specific conditions
 */
async function checkIncubatorConditions(db, deviceId, deviceData, liveData) {
    // Check CO2 levels
    if (liveData.co2Percent !== undefined && liveData.co2Percent !== null) {
        const co2 = liveData.co2Percent;
        if (co2 < 3.0 || co2 > 7.0) {
            await createAlert(db, deviceId, deviceData, {
                type: 'incubator_co2_out_of_range',
                severity: 'warning',
                message: `CO₂ level (${co2.toFixed(1)}%) is outside optimal range (3-7%). Cell culture may be affected.`,
            });
        }
    }
    // Check humidity
    if (liveData.humidity !== undefined && liveData.humidity !== null) {
        const humidity = liveData.humidity;
        if (humidity < 80 || humidity > 95) {
            await createAlert(db, deviceId, deviceData, {
                type: 'incubator_humidity_out_of_range',
                severity: 'warning',
                message: `Humidity (${humidity.toFixed(1)}%) is outside optimal range (80-95%).`,
            });
        }
    }
}
/**
 * Check centrifuge-specific conditions
 */
async function checkCentrifugeConditions(db, deviceId, deviceData, liveData) {
    // Check vibration
    if (liveData.vibRms !== undefined && liveData.vibRms !== null) {
        const vibration = liveData.vibRms;
        if (vibration > 50) {
            await createAlert(db, deviceId, deviceData, {
                type: 'centrifuge_high_vibration',
                severity: 'warning',
                message: `Centrifuge vibration (${vibration.toFixed(1)}) is unusually high. Device may need maintenance.`,
            });
        }
    }
}
/**
 * Create an alert if it doesn't already exist
 */
async function createAlert(db, deviceId, deviceData, alertData) {
    try {
        // Check if alert already exists
        const alertsRef = db.ref('alerts');
        const existingAlertsSnapshot = await alertsRef
            .orderByChild('deviceId')
            .equalTo(deviceId)
            .once('value');
        const existingAlerts = existingAlertsSnapshot.val() || {};
        const typeKeyword = alertData.type.split('_').join(' ').toLowerCase();
        // Check if similar alert already exists
        const existingAlert = Object.values(existingAlerts).find((alert) => alert.status === 'active' &&
            (alert.message.toLowerCase().includes(typeKeyword) ||
                alert.message.toLowerCase().includes(alertData.type.split('_')[0].toLowerCase())));
        if (existingAlert) {
            return; // Alert already exists
        }
        // Create new alert
        const newAlertRef = alertsRef.push();
        await newAlertRef.set({
            deviceId: deviceId,
            deviceName: deviceData?.name || deviceData?.model || deviceId,
            message: alertData.message,
            severity: alertData.severity,
            timestamp: Date.now(), // Current time in milliseconds (consistent with telemetry)
            status: 'active',
            type: alertData.type,
            source: 'logical', // Distinguish from telemetry alerts
        });
        console.log(`✅ Created alert for ${deviceId}: ${alertData.type}`);
    }
    catch (error) {
        console.error(`❌ Error creating alert for ${deviceId}:`, error);
    }
}
//# sourceMappingURL=index.js.map