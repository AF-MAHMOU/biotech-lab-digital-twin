/**
 * Shared device type configuration
 * Used by both logical-alerts and predictive-maintenance
 * 
 * To update thresholds, modify this file and both scripts will use the new values
 */

const DEVICE_TYPE_CONFIG = {
  freezer: {
    sensors: ['temperature', 'door'],
    temperatureRange: { min: -90, max: -50 },
    normalTempRange: { min: -86, max: -60 },
    thresholds: {
      tempHigh: -70,        // Critical: above this
      tempWarning: -75,     // Warning: above this
      tempLow: -90,         // Critical: below this
      doorOpenMaxMinutes: 30,
      doorClosedMaxDays: 4,
      recoveryTimeMaxMinutes: 15, // Time to recover after door open
    },
    analysis: {
      varianceBaseline: 0.5, // Expected temp variance (°C)
      recoveryTimeBaseline: 10, // Baseline recovery time (minutes)
    }
  },
  
  incubator: {
    sensors: ['temperature', 'humidity', 'co2', 'o2', 'door'],
    temperatureRange: { min: 35, max: 42 },
    humidityRange: { min: 80, max: 95 },
    co2Range: { min: 0, max: 20 },
    o2Range: { min: 0, max: 25 },
    thresholds: {
      tempHigh: 38.5,
      tempLow: 36.0,
      tempWarningHigh: 38.0,
      tempWarningLow: 36.5,
      humidityLow: 80,
      co2High: 5.2,
      co2Low: 4.5,
      o2High: 21.0,
      o2Low: 19.0,
      doorOpenMaxMinutes: 5,
      recoveryTimeMaxMinutes: 10,
    },
    analysis: {
      varianceBaseline: 0.3, // Expected temp variance (°C)
      recoveryTimeBaseline: 5, // Baseline recovery time (minutes)
    }
  },
  
  centrifuge: {
    sensors: ['vibration', 'temperature', 'door'],
    temperatureRange: { min: 0, max: 40 },
    vibrationRange: { min: 0, max: 50 },
    thresholds: {
      vibrationHigh: 0.05,      // Critical
      vibrationWarning: 0.03,    // Warning
      tempHigh: 40,
      tempLow: 0,
      doorOpenMaxMinutes: 60,
      recoveryTimeMaxMinutes: 5,
    },
    analysis: {
      varianceBaseline: 1.0, // Expected temp variance (°C)
      recoveryTimeBaseline: 3, // Baseline recovery time (minutes)
    }
  },
  
  microscope: {
    sensors: ['voltage', 'temperature'],
    temperatureRange: { min: 15, max: 35 },
    voltageRange: { min: 100, max: 240 },
    thresholds: {
      voltageLow: 100,
      voltageHigh: 240,
      voltageWarningLow: 110,
      voltageWarningHigh: 230,
      tempHigh: 35,
      tempLow: 15,
    },
    analysis: {
      varianceBaseline: 2.0, // Expected temp variance (°C)
    }
  },
  
  other: {
    // Generic thresholds - will use device config if available
    sensors: [],
    thresholds: {},
    analysis: {
      varianceBaseline: 1.0,
      recoveryTimeBaseline: 10,
    }
  }
};

/**
 * Get device type configuration
 * @param {string} deviceType - Device type (freezer, incubator, etc.)
 * @returns {object} Device configuration
 */
function getDeviceConfig(deviceType) {
  const normalizedType = (deviceType || 'other').toLowerCase();
  return DEVICE_TYPE_CONFIG[normalizedType] || DEVICE_TYPE_CONFIG.other;
}

/**
 * Get sensor display name
 */
function getSensorDisplayName(sensor) {
  const names = {
    temperature: 'Temperature',
    humidity: 'Humidity',
    co2: 'CO₂',
    o2: 'O₂',
    door: 'Door',
    vibration: 'Vibration',
    voltage: 'Voltage',
    pressure: 'Pressure',
  };
  return names[sensor] || sensor;
}

module.exports = {
  DEVICE_TYPE_CONFIG,
  getDeviceConfig,
  getSensorDisplayName,
};

