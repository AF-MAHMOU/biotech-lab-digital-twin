import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../core/constants/app_colors.dart';

class DeviceCodeSuccessScreen extends StatelessWidget {
  final String filePath;
  final String deviceSerial;
  final String deviceModel;
  final List<String> selectedSensors;

  const DeviceCodeSuccessScreen({
    super.key,
    required this.filePath,
    required this.deviceSerial,
    required this.deviceModel,
    required this.selectedSensors,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Code Generated Successfully'),
        backgroundColor: Colors.green,
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Success Icon
            Center(
              child: Container(
                width: 100,
                height: 100,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.green.shade100,
                ),
                child: Icon(
                  Icons.check_circle,
                  size: 70,
                  color: Colors.green.shade700,
                ),
              ),
            ),
            const SizedBox(height: 24),
            
            // Success Message
            Center(
              child: Text(
                'ESP32 Code Generated!',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: Colors.green.shade700,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Center(
              child: Text(
                'Your device code has been saved successfully',
                style: TextStyle(
                  color: Colors.grey.shade600,
                  fontSize: 14,
                ),
              ),
            ),
            const SizedBox(height: 32),
            
            // File Information
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.description, color: AppColors.primary, size: 24),
                      const SizedBox(width: 12),
                      const Text(
                        'File Information',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const Divider(),
                  _buildInfoRow('Device Model', deviceModel),
                  _buildInfoRow('Serial Number', deviceSerial),
                  _buildInfoRow('File Path', filePath.split('/').last, isFilePath: true),
                  _buildInfoRow('Generated', DateFormat('MMM dd, yyyy • hh:mm a').format(DateTime.now())),
                ],
              ),
            ),
            const SizedBox(height: 24),
            
            // Sensors Configured
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.blue.shade50,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.blue.shade200),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.sensors, color: Colors.blue.shade700, size: 24),
                      const SizedBox(width: 12),
                      Text(
                        'Sensors Configured',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Colors.blue.shade700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: selectedSensors.map((sensor) {
                      return Chip(
                        label: Text(_getSensorName(sensor)),
                        avatar: Icon(_getSensorIcon(sensor), size: 18),
                        backgroundColor: Colors.white,
                      );
                    }).toList(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 32),
            
            // Next Steps
            const Text(
              'Next Steps',
              style: TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 16),
            
            _buildStepCard(
              '1',
              'Install Arduino IDE',
              'Download and install Arduino IDE from arduino.cc',
              Icons.computer,
            ),
            _buildStepCard(
              '2',
              'Install ESP32 Board Support',
              'Go to Preferences → Additional Boards Manager URLs\nAdd: https://raw.githubusercontent.com/espressif/arduino-esp32/gh-pages/package_esp32_index.json\nThen: Tools → Board → Boards Manager → Search "ESP32" and install',
              Icons.library_books,
            ),
            _buildStepCard(
              '3',
              'Install Required Libraries',
              'Go to Sketch → Include Library → Manage Libraries\nInstall: ArduinoJson, OneWire, DallasTemperature',
              Icons.code,
            ),
            _buildStepCard(
              '4',
              'Connect ESP32',
              'Connect your ESP32 to your computer via USB cable',
              Icons.usb,
            ),
            _buildStepCard(
              '5',
              'Open and Upload Code',
              'Open the generated .ino file in Arduino IDE\nSelect your ESP32 board and port\nClick Upload to flash the firmware',
              Icons.upload_file,
            ),
            _buildStepCard(
              '6',
              'Verify Connection',
              'Check Serial Monitor (115200 baud) to verify the device is connecting to WiFi and Firebase',
              Icons.check_circle_outline,
            ),
            const SizedBox(height: 24),
            
            // Action Buttons
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => Navigator.of(context).popUntil((route) => route.isFirst),
                    icon: const Icon(Icons.home),
                    label: const Text('Go to Devices'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.download),
                    label: const Text('Download Again'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
  
  Widget _buildInfoRow(String label, String value, {bool isFilePath = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$label:',
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary,
                fontSize: isFilePath ? 11 : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
  
  Widget _buildStepCard(String number, String title, String description, IconData icon) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.primary,
            ),
            child: Center(
              child: Text(
                number,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Icon(icon, color: AppColors.primary, size: 24),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  description,
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
  
  IconData _getSensorIcon(String sensor) {
    switch (sensor) {
      case 'temperature': return Icons.thermostat;
      case 'humidity': return Icons.water_drop;
      case 'co2': return Icons.cloud;
      case 'o2': return Icons.air;
      case 'door': return Icons.door_front_door;
      case 'vibration': return Icons.vibration;
      case 'pressure': return Icons.speed;
      case 'voltage': return Icons.electrical_services;
      default: return Icons.sensors;
    }
  }
  
  String _getSensorName(String sensor) {
    switch (sensor) {
      case 'temperature': return 'Temperature';
      case 'humidity': return 'Humidity';
      case 'co2': return 'CO₂';
      case 'o2': return 'O₂';
      case 'door': return 'Door';
      case 'vibration': return 'Vibration';
      case 'pressure': return 'Pressure';
      case 'voltage': return 'Voltage';
      default: return sensor;
    }
  }
}

