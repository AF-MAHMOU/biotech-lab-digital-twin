import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/utils/theme_utils.dart';
import '../../../state/auth/auth_provider.dart';
import '../../../state/devices/device_provider.dart';
import '../../../data/models/device_model.dart';
import 'add_device_wizard_screen.dart';
import 'device_comparison_screen.dart';
import 'utils/devices_view_model.dart';
import 'widgets/device_list_view.dart';

class DevicesScreen extends StatefulWidget {
  const DevicesScreen({super.key});

  @override
  State<DevicesScreen> createState() => _DevicesScreenState();
}

class _DevicesScreenState extends State<DevicesScreen> {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Devices'),
        actions: [
          IconButton(
            icon: const Icon(Icons.compare_arrows),
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => const DeviceComparisonScreen(),
                ),
              );
            },
            tooltip: 'Compare Devices',
          ),
          if (DevicesViewModel.canConfigureDevice(context))
            IconButton(
              icon: const Icon(Icons.refresh),
              onPressed: () => setState(() {}),
              tooltip: 'Refresh Devices',
            ),
        ],
      ),
      body: Consumer<DeviceProvider>(
        builder: (context, deviceProvider, child) {
          final devices = deviceProvider.devices;
          final onlineCount = devices.where((d) => d.isDeviceOnline).length;
          
          return RefreshIndicator(
            onRefresh: () async {
              // Refresh device data
              setState(() {});
            },
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Devices Header
                  Row(
                    children: [
                      Icon(Icons.devices, color: AppColors.primary),
                      const SizedBox(width: 8),
                      const Text(
                        'Devices',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const Spacer(),
                      if (devices.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: AppColors.statusOk.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Text(
                            '$onlineCount/${devices.length} Online',
                            style: TextStyle(
                              color: AppColors.statusOk,
                              fontWeight: FontWeight.bold,
                              fontSize: 12,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  
                  // Show loading/error status
                  if (deviceProvider.isLoading)
                    const Center(child: CircularProgressIndicator()),
                  if (deviceProvider.error != null)
                    Card(
                      color: Colors.red.shade50,
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Row(
                          children: [
                            Icon(Icons.error_outline, color: Colors.red),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text('Error: ${deviceProvider.error}'),
                            ),
                            IconButton(
                              icon: Icon(Icons.close, color: Colors.red),
                              onPressed: () {
                                deviceProvider.clearError();
                              },
                              tooltip: 'Dismiss Error',
                            ),
                          ],
                        ),
                      ),
                    ),
                  
                  // Device Cards - Dynamic list of all devices
                  if (!deviceProvider.isLoading && devices.isEmpty)
                    _buildEmptyState(),
                  if (!deviceProvider.isLoading && devices.isNotEmpty)
                    DeviceListView(
                      devices: devices,
                      showDeleteButton: DevicesViewModel.canAddDevice(context),
                    ),
                  
                  const SizedBox(height: 32),
                  
                  // Add Device Section
                  if (DevicesViewModel.canAddDevice(context))
                    Column(
                      children: [
                        // Expandable Manual Section
                        _AddDeviceManualSection(),
                        const SizedBox(height: 16),
                        // Add Device Button
                        SizedBox(
                          width: double.infinity,
                          child: ElevatedButton.icon(
                            onPressed: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) => const AddDeviceWizardScreen(),
                                ),
                              );
                            },
                            icon: const Icon(Icons.add_circle_outline, size: 24),
                            label: const Text(
                              'Add New Device',
                              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  
                  const SizedBox(height: 32),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildEmptyState() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.devices_outlined, size: 64, color: AppColors.textSecondary.withOpacity(0.5)),
            const SizedBox(height: 16),
            Text(
              'No Devices Found',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Add your first device to get started',
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 14,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }


}

// Manual Section Widget
class _AddDeviceManualSection extends StatefulWidget {
  const _AddDeviceManualSection();

  @override
  State<_AddDeviceManualSection> createState() => _AddDeviceManualSectionState();
}

class _AddDeviceManualSectionState extends State<_AddDeviceManualSection> {
  bool _isExpanded = false;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Warning Banner (Expandable)
        GestureDetector(
          onTap: () {
            setState(() => _isExpanded = !_isExpanded);
          },
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.orange.shade50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.orange.shade200, width: 2),
            ),
            child: Row(
              children: [
                Icon(Icons.warning_amber_rounded, color: Colors.orange.shade700, size: 24),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Please read manual carefully before adding device',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: Colors.orange.shade900,
                      fontSize: 13,
                    ),
                  ),
                ),
                Icon(
                  _isExpanded ? Icons.expand_less : Icons.expand_more,
                  color: Colors.orange.shade700,
                ),
              ],
            ),
          ),
        ),
        
        // Manual Content (Expandable)
        if (_isExpanded)
          AnimatedSize(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeInOut,
            child: Container(
              margin: const EdgeInsets.only(top: 12),
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: context.themeCardBackground,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.orange.shade200, width: 1),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withOpacity(0.05),
                    blurRadius: 10,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: _buildManualContent(),
            ),
          ),
      ],
    );
  }

  Widget _buildManualContent() {
    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Title
          Row(
            children: [
              Icon(Icons.menu_book, color: AppColors.primary, size: 28),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Device Setup Manual',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            'Open the sections you need. You don\'t have to read everything every time.',
            style: TextStyle(
              fontSize: 12,
              color: context.themeTextSecondary,
            ),
          ),
          const SizedBox(height: 16),
          
          // Introduction (non-collapsible)
          _buildSection(
            title: 'Getting Started',
            content: 'Adding a device to the system requires careful preparation and following the correct steps. This guide will walk you through the entire process to ensure successful device integration.',
          ),
          
          // Section 1: Before You Begin (Collapsible)
          _buildSectionTile(
            title: '1. Before You Begin - Checklist',
            child: _buildSection(
              title: '1. Before You Begin - Checklist',
              content: 'Before starting the device setup, gather the following information:',
              showTitle: false,
              items: [
                'Device serial number (found on device label/sticker)',
                'Device model name (e.g., "BIND UF V 500")',
                'Device type (freezer, incubator, etc.)',
                'Device build year (if available)',
                'Device location in the lab',
                'Network SSID and password for WiFi connection',
                'Device manual (for port information if using built-in ESP)',
              ],
              visualModel: _buildRequiredInfoVisual(),
            ),
          ),
          
          // Section 2: What to Check For (Collapsible)
          _buildSectionTile(
            title: '2. What to Check For',
            child: _buildSection(
              title: '2. What to Check For',
              content: 'Important verification steps:',
              showTitle: false,
              items: [
                'Verify serial number matches the physical device',
                'Confirm device type is correctly identified',
                'Check if device has built-in ESP32 support (consult manual)',
                'Ensure network credentials are correct and accessible',
                'Verify sensor compatibility with your device model',
                'Confirm all required equipment is available (for external sensors)',
              ],
            ),
          ),
          
          // Section 3: Step-by-Step Process (Collapsible)
          _buildSectionTile(
            title: '3. Step-by-Step Setup Process',
            child: _buildSection(
              title: '3. Step-by-Step Setup Process',
              content: 'Follow these steps in order:',
              showTitle: false,
              items: [
                'Step 1: Enter device serial number and use search to auto-fill details',
                'Step 2: Select sensors and configure ESP support type (external or built-in)',
                'Step 3: Enter network credentials (SSID and password)',
                'Step 4: Download the generated ESP32 code',
                'Step 5: Send setup information to tech team (if needed)',
              ],
              visualModel: _buildProcessFlowVisual(),
            ),
          ),
          
          // Section 4: ESP Support Types (Collapsible)
          _buildSectionTile(
            title: '4. Understanding ESP Support Types',
            child: _buildSection(
              title: '4. Understanding ESP Support Types',
              content: 'Choose the correct ESP support type for your device:',
              showTitle: false,
              subsections: [
                {
                  'title': 'External Sensors',
                  'description': 'Use this if your device requires external ESP32 module and sensors',
                  'checklist': [
                    'Device does not have built-in WiFi/ESP support',
                    'You will connect external sensors to ESP32 board',
                    'You need to wire sensors manually',
                    'You have all required equipment (see equipment list)',
                  ],
                },
                {
                  'title': 'Built-in ESP',
                  'description': 'Use this if your device has integrated ESP32 support',
                  'checklist': [
                    'Device manual confirms built-in ESP32/WiFi capability',
                    'Device has USB or direct programming ports',
                    'Port information is available in device documentation',
                    'You can upload code directly to the device',
                  ],
                },
              ],
              visualModel: _buildEspComparisonVisual(),
            ),
          ),
          
          // Section 5: Common Mistakes to Avoid (Collapsible)
          _buildSectionTile(
            title: '5. What NOT to Do - Common Mistakes',
            child: _buildSection(
              title: '5. What NOT to Do - Common Mistakes',
              content: 'Avoid these common errors:',
              showTitle: false,
              items: [
                'AVOID: Skipping the device search. The search auto-fills important information and reduces manual entry errors.',
                'AVOID: Entering incorrect serial numbers. This causes device conflicts and prevents proper device identification.',
                'AVOID: Selecting wrong ESP type. Always check the device manual first to confirm ESP capabilities.',
                'AVOID: Using weak passwords. Use secure passwords for device authentication to maintain security.',
                'AVOID: Forgetting to download credentials. Save them securely as they are only shown once during setup.',
                'AVOID: Skipping equipment gathering. Ensure all parts are available before starting the setup process.',
                'AVOID: Ignoring placeholder ports. Replace them with actual port numbers from your device manual before uploading code.',
              ],
            ),
          ),
          
          // Section 6: Best Practices (Collapsible)
          _buildSectionTile(
            title: '6. Best Practices',
            child: _buildSection(
              title: '6. Best Practices',
              content: 'Follow these recommendations for successful setup:',
              showTitle: false,
              items: [
                'RECOMMENDED: Always use the search feature to auto-fill device information and reduce errors.',
                'RECOMMENDED: Keep device credentials in a secure location for future reference and troubleshooting.',
                'RECOMMENDED: Test network connection before finalizing setup to ensure proper connectivity.',
                'RECOMMENDED: Review generated code for placeholder ports when using built-in ESP support.',
                'RECOMMENDED: Send setup information to tech team for equipment assembly when using external sensors.',
                'RECOMMENDED: Verify device appears online after setup completion to confirm successful integration.',
                'RECOMMENDED: Keep device manual handy for reference during setup and troubleshooting.',
              ],
            ),
          ),
          
          // Section 7: Troubleshooting (Collapsible)
          _buildSectionTile(
            title: '7. Troubleshooting Tips',
            child: _buildSection(
              title: '7. Troubleshooting Tips',
              content: 'If you encounter issues:',
              showTitle: false,
              items: [
                'Device not found in search: Verify serial number and model, or enter manually',
                'Cannot proceed to next step: Check that all required fields are filled',
                'Duplicate device warning: Device with same serial already exists - check device list',
                'Network connection fails: Verify SSID and password are correct',
                'Code generation fails: Ensure all previous steps are completed',
                'Device doesn\'t appear online: Check network connection and device power',
              ],
              visualModel: _buildTroubleshootingFlowVisual(),
            ),
          ),
          
          // Section 8: After Setup (Collapsible)
          _buildSectionTile(
            title: '8. After Device Setup',
            child: _buildSection(
              title: '8. After Device Setup',
              content: 'Once your device is added:',
              showTitle: false,
              items: [
                'Device will appear in the devices list',
                'Tech team will receive setup instructions (if sent)',
                'You can view device details and live data',
                'Configure device settings as needed',
                'Monitor device status and alerts',
              ],
              visualModel: _buildDashboardVisual(),
            ),
          ),
          
          const SizedBox(height: 16),
          
          // Closing Note
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.blue.shade50,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.blue.shade200),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.lightbulb_outline, color: Colors.blue.shade700, size: 24),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Important Note',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.blue.shade900,
                          fontSize: 14,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Take your time with each step. Rushing through the setup can lead to errors that are difficult to fix later. If you\'re unsure about any step, consult the device manual or contact support.',
                        style: TextStyle(
                          color: Colors.blue.shade900,
                          fontSize: 12,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Widget _buildSectionTile({required String title, required Widget child}) {
    return Theme(
      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
      child: ExpansionTile(
        tilePadding: EdgeInsets.zero,
        childrenPadding: EdgeInsets.zero,
        title: Text(
          title,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: context.themeTextPrimary,
          ),
        ),
        children: [
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }

  Widget _buildSection({
    required String title,
    required String content,
    List<String>? items,
    List<Map<String, dynamic>>? subsections,
    bool showTitle = true,
    Widget? visualModel,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (showTitle) ...[
          Text(
            title,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 12),
        ],
        Text(
          content,
          style: TextStyle(
            fontSize: 14,
            color: context.themeTextSecondary,
            height: 1.5,
          ),
        ),
        
        if (visualModel != null) ...[
          const SizedBox(height: 16),
          visualModel,
        ],
        
        if (items != null) ...[
          const SizedBox(height: 12),
          ...items.map((item) => Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 4, right: 12),
                  child: Icon(
                    item.startsWith('AVOID:')
                        ? Icons.warning_amber_rounded
                        : item.startsWith('RECOMMENDED:')
                            ? Icons.check_circle
                            : Icons.circle,
                    size: 16,
                    color: item.startsWith('AVOID:')
                        ? Colors.orange.shade700
                        : item.startsWith('RECOMMENDED:')
                            ? Colors.green.shade600
                            : AppColors.primary,
                  ),
                ),
                Expanded(
                  child: Text(
                    item,
                    style: TextStyle(
                      fontSize: 13,
                      color: context.themeTextSecondary,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          )),
        ],
        
        if (subsections != null) ...[
          const SizedBox(height: 12),
          ...subsections.map((subsection) => Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: context.themeSurface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: context.themeBorder),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  subsection['title'] ?? '',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  subsection['description'] ?? '',
                  style: TextStyle(
                    fontSize: 13,
                    color: context.themeTextSecondary,
                    height: 1.4,
                  ),
                ),
                if (subsection['checklist'] != null) ...[
                  const SizedBox(height: 12),
                  ...(subsection['checklist'] as List<String>).map((item) => Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.check, size: 16, color: Colors.green.shade600),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            item,
                            style: TextStyle(
                              fontSize: 12,
                              color: context.themeTextSecondary,
                              height: 1.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )),
                ],
              ],
            ),
          )),
        ],
        
        const SizedBox(height: 24),
        Divider(color: context.themeBorder),
        const SizedBox(height: 24),
      ],
    );
  }

  // Visual Models for Sections
  Widget _buildRequiredInfoVisual() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.blue.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.blue.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Required Information',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: Colors.blue.shade900,
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _buildInfoCard('Serial', Icons.qr_code),
              _buildInfoCard('Model', Icons.devices),
              _buildInfoCard('Type', Icons.category),
              _buildInfoCard('Location', Icons.location_on),
              _buildInfoCard('WiFi', Icons.wifi),
              _buildInfoCard('Manual', Icons.menu_book),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildInfoCard(String label, IconData icon) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: context.themeCardBackground,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.blue.shade300),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: Colors.blue.shade700),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: context.themeTextPrimary,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProcessFlowVisual() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.green.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.green.shade200),
      ),
      child: Column(
        children: [
          _buildFlowStep('1', 'Enter Serial', Icons.search, true),
          _buildFlowArrow(),
          _buildFlowStep('2', 'Select Sensors', Icons.tune, true),
          _buildFlowArrow(),
          _buildFlowStep('3', 'Network Config', Icons.wifi, true),
          _buildFlowArrow(),
          _buildFlowStep('4', 'Download Code', Icons.download, true),
          _buildFlowArrow(),
          _buildFlowStep('5', 'Send to Tech', Icons.send, false),
        ],
      ),
    );
  }

  Widget _buildFlowStep(String number, String label, IconData icon, bool isRequired) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isRequired ? Colors.green.shade400 : Colors.grey.shade300,
          width: 2,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: isRequired ? Colors.green.shade600 : Colors.grey.shade400,
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Text(
                number,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Icon(icon, color: Colors.green.shade700, size: 20),
          const SizedBox(width: 8),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Colors.green.shade900,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFlowArrow() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Icon(Icons.arrow_downward, color: Colors.green.shade600, size: 20),
    );
  }

  Widget _buildEspComparisonVisual() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.purple.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.purple.shade200),
      ),
      child: Row(
        children: [
          Expanded(
            child: _buildEspTypeCard(
              'External',
              Icons.extension,
              Colors.orange,
              ['ESP32 Board', 'External Sensors', 'Manual Wiring'],
            ),
          ),
          const SizedBox(width: 16),
          Container(
            width: 2,
            height: 120,
            color: Colors.purple.shade300,
          ),
          const SizedBox(width: 16),
          Expanded(
            child: _buildEspTypeCard(
              'Built-in',
              Icons.memory,
              Colors.blue,
              ['Integrated ESP32', 'Direct Upload', 'Port Config'],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEspTypeCard(String title, IconData icon, MaterialColor color, List<String> features) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.shade300, width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: color.shade700, size: 24),
              const SizedBox(width: 8),
              Text(
                title,
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: color.shade900,
                  fontSize: 14,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ...features.map((feature) => Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(
              children: [
                Icon(Icons.check_circle, size: 14, color: color.shade600),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    feature,
                    style: TextStyle(
                      fontSize: 11,
                      color: color.shade800,
                    ),
                  ),
                ),
              ],
            ),
          )),
        ],
      ),
    );
  }

  Widget _buildTroubleshootingFlowVisual() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.orange.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.orange.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.bug_report, color: Colors.orange.shade700),
              const SizedBox(width: 8),
              Text(
                'Troubleshooting Flow',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Colors.orange.shade900,
                  fontSize: 14,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _buildTroubleStep('Issue Found', Icons.warning, Colors.orange),
          _buildTroubleArrow(),
          _buildTroubleStep('Check Details', Icons.search, Colors.blue),
          _buildTroubleArrow(),
          _buildTroubleStep('Verify Fix', Icons.check_circle, Colors.green),
        ],
      ),
    );
  }

  Widget _buildTroubleStep(String label, IconData icon, MaterialColor color) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.shade300, width: 2),
      ),
      child: Row(
        children: [
          Icon(icon, color: color.shade700, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: color.shade900,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTroubleArrow() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Icon(Icons.arrow_downward, color: Colors.orange.shade600, size: 20),
    );
  }

  Widget _buildDashboardVisual() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.teal.shade50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.teal.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.dashboard, color: Colors.teal.shade700),
              const SizedBox(width: 8),
              Text(
                'Device Dashboard',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Colors.teal.shade900,
                  fontSize: 14,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _buildDashboardCard('Device List', Icons.devices, Colors.teal),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildDashboardCard('Live Data', Icons.show_chart, Colors.blue),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _buildDashboardCard('Settings', Icons.settings, Colors.blueGrey),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildDashboardCard('Alerts', Icons.notifications, Colors.orange),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDashboardCard(String label, IconData icon, MaterialColor color) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.shade300),
      ),
      child: Column(
        children: [
          Icon(icon, color: color.shade700, size: 24),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: color.shade900,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

}
