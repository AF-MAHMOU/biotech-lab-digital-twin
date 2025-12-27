# Biotech Lab Digital Twin System
## Comprehensive Features Presentation

---

## Table of Contents

1. [Overview](#overview)
2. [Multi-Organization Architecture](#multi-organization-architecture)
3. [User Management & Role-Based Access Control](#user-management--role-based-access-control)
4. [Device Management](#device-management)
5. [Real-Time Monitoring](#real-time-monitoring)
6. [Alert System](#alert-system)
7. [Predictive Maintenance & Analytics](#predictive-maintenance--analytics)
8. [Automated Monitoring via GitHub Actions](#automated-monitoring-via-github-actions)
9. [Visual Monitoring & Image System](#visual-monitoring--image-system)
10. [Maintenance Scheduling](#maintenance-scheduling)
11. [Activity Logs & Audit Trail](#activity-logs--audit-trail)
12. [Data Backup & Recovery](#data-backup--recovery)
13. [Security & Compliance](#security--compliance)
14. [Future Enhancements](#future-enhancements)

---

## Overview

The **Biotech Lab Digital Twin System** is a comprehensive IoT platform designed for monitoring, managing, and maintaining critical laboratory equipment. Built on Flutter for cross-platform mobile and web access, with Firebase Realtime Database for real-time data synchronization, the system provides intelligent monitoring, predictive analytics, and automated alerting for biotech laboratory equipment.

### Key Benefits

- **Real-Time Monitoring**: Live telemetry data from all connected devices
- **Predictive Insights**: AI-powered maintenance predictions and health analytics
- **Multi-Tenant Support**: Secure, isolated data per organization
- **Automated Operations**: Background monitoring and alert generation
- **Role-Based Access**: Granular permissions for different user roles
- **Scalable Architecture**: Support for unlimited organizations and devices

---

## Multi-Organization Architecture

### Organization Creation

The system supports a **multi-tenant architecture** where each organization operates in complete data isolation:

#### Features

- **Independent Organizations**: Each organization has its own isolated data space
- **Unique Organization Slugs**: URL-friendly identifiers for easy sharing
- **Organization Profile**: Customizable organization details (name, description)
- **Member Management**: Add, remove, and manage organization members
- **3-Organization Limit**: Each user can belong to up to 3 organizations (enforced at client and database levels)

#### Organization Management

- **Organization Homepage**: Centralized view of all organizations and pending invitations
- **Organization Switching**: Seamless switching between organizations
- **Organization Chat**: Real-time group chat for team communication
- **Member Roles**: Assign different roles (Owner, Admin, Tech, Viewer) to members
- **Invitation System**: Send email invitations to join organizations

#### Organization Tabs

The Organization Management screen provides four key sections:

1. **Members Tab**: View and manage all organization members, their roles, and permissions
2. **Invitations Tab**: Send, revoke, and manage pending invitations
3. **Chat Tab**: Organization-wide group chat for real-time communication
4. **Info Tab**: Organization details, statistics, and settings (owners can edit details)

---

## User Management & Role-Based Access Control

### User Roles

The system implements a **four-tier role-based access control** system:

#### 1. **Owner**
- **Full System Access**: Complete control over organization and all devices
- **Organization Management**: Create, edit, and delete organizations
- **Member Management**: Add, remove, and change member roles
- **Invitation Management**: Send and revoke invitations
- **Device Configuration**: Full access to all device settings
- **Analytics & Reports**: Access to all predictive maintenance data
- **Maintenance Scheduling**: Create and manage maintenance tasks
- **Backup & Recovery**: Create and restore data backups

#### 2. **Admin**
- **Device Management**: Add, remove, and configure devices
- **Alert Management**: Acknowledge and resolve alerts
- **Member Invitations**: Send invitations to new members
- **Maintenance Tasks**: Schedule and manage maintenance
- **Analytics Access**: View predictive maintenance reports
- **Limited Organization Control**: Cannot delete organization or change owner

#### 3. **Tech**
- **Device Configuration**: Configure device settings and thresholds
- **Alert Response**: Acknowledge and investigate alerts
- **Maintenance Execution**: Complete scheduled maintenance tasks
- **Device Setup**: Handle device setup requests and configurations
- **Limited Analytics**: View basic device health metrics

#### 4. **Viewer**
- **Read-Only Access**: View devices, alerts, and data
- **Monitoring**: Access real-time monitoring dashboards
- **Reports**: View weekly alert reports and analytics
- **No Modifications**: Cannot change device settings or acknowledge alerts

### Authentication & Security

- **Firebase Authentication**: Secure email/password authentication
- **Profile Management**: User profiles with display names and avatars
- **Account Settings**: Change password, view account details, sign out
- **Session Management**: Secure session handling and auto-logout
- **Multi-Organization Support**: Users can belong to multiple organizations with different roles

---

## Device Management

### Device Registration

#### Adding Devices

1. **Device Wizard**: Step-by-step guided setup process
2. **Device Type Selection**: Choose from predefined device types:
   - Freezer (-86°C to -60°C)
   - Incubator (35°C to 42°C with CO₂ and humidity control)
   - Centrifuge (vibration monitoring)
   - Microscope (voltage monitoring)
   - Custom devices (configurable parameters)

3. **Device Configuration**:
   - Device name and model
   - Temperature ranges (min/max)
   - Data transmission interval
   - Alert thresholds
   - Sensor configuration

4. **ESP32 Integration**:
   - Unique device ID assignment
   - Firebase authentication credentials
   - Network configuration (WiFi)
   - Telemetry transmission setup

#### Device Setup Workflow

- **Setup Requests**: Tech users can receive and handle device setup requests
- **Configuration Templates**: Pre-configured templates for common device types
- **Validation**: Automatic validation of device parameters before activation
- **Testing**: Built-in connection testing before final registration

### Device Information

Each device profile includes:

- **Basic Information**: Name, model, serial number, device type
- **Configuration**: Temperature ranges, sensor thresholds, data intervals
- **Status Information**: Online/offline status, last data received
- **Location**: Physical location within the facility
- **Metadata**: Installation date, last maintenance, warranty information

### Device Management Features

- **Device Listing**: View all devices in the organization with status indicators
- **Device Details**: Comprehensive device information and telemetry history
- **Device Deletion**: Soft delete with backup option
- **Device Filtering**: Filter by type, status, or location
- **Device Search**: Quick search by name or ID
- **Bulk Operations**: Select multiple devices for batch operations

---

## Real-Time Monitoring

### Live Dashboard

The **Enhanced Dashboard** provides a comprehensive real-time view of all devices:

#### Dashboard Features

1. **Device Cards**:
   - Current temperature display
   - Door status indicator
   - Online/offline status
   - Last update timestamp
   - Quick alert indicators

2. **Organization Context**:
   - Current organization display
   - User role indicator
   - Organization statistics

3. **Real-Time Updates**:
   - Live telemetry data streaming
   - Automatic refresh every 30 seconds
   - Pull-to-refresh capability

4. **Quick Actions**:
   - Navigate to device details
   - View recent alerts
   - Access maintenance schedules

### Device Detail Screen

#### Telemetry Display

- **Temperature Monitoring**: Real-time temperature readings with min/max indicators
- **Door Status**: Current door state (open/closed) with timestamp
- **Sensor Data**: All active sensors displayed with current values
- **Historical Charts**: Time-series graphs for temperature and other metrics
- **Health Metrics**: Device health index and predictive maintenance insights

#### Device-Specific Monitoring

**Freezers**:
- Air temperature monitoring
- Door open duration tracking
- Compressor performance metrics
- Temperature stability analysis

**Incubators**:
- Temperature control
- CO₂ level monitoring (3-7% optimal range)
- Humidity monitoring (80-95% optimal range)
- Environmental stability

**Centrifuges**:
- Vibration monitoring (RMS values)
- Rotation speed tracking
- Mechanical health indicators

**Microscopes**:
- Voltage monitoring
- Power supply stability
- Operating time tracking

---

## Alert System

### Alert Types

#### 1. **Critical Alerts**
- Temperature out of range
- Device offline for extended period
- Sensor failure
- Critical threshold violations
- Immediate notification required

#### 2. **Warning Alerts**
- Approaching threshold limits
- Door open for extended duration
- Data transmission delays
- Minor sensor anomalies
- Maintenance reminders

### Alert Management

#### Alert Features

- **Real-Time Alert Generation**: Automatic alerts based on telemetry analysis
- **Alert Acknowledgment**: Users can acknowledge alerts (Tech and above)
- **Alert Resolution**: Mark alerts as resolved with notes
- **Alert History**: Complete audit trail of all alerts
- **Alert Filtering**: Filter by severity, device, status, or date range
- **Alert Notifications**: Push notifications for critical alerts
- **Email Notifications**: Email alerts for critical events

#### Alert Sources

1. **Telemetry-Based**: Automatic alerts from device data
2. **Logical Alerts**: GitHub Actions checks (every 5 minutes)
3. **Predictive Alerts**: Generated from predictive maintenance analysis
4. **Manual Alerts**: User-created alerts for maintenance or notes

### Weekly Alert Reports

- **Automated Email Reports**: Sent every Monday at 8 AM UTC
- **Organization-Specific**: Separate reports for each organization
- **Report Contents**:
  - Total alerts in the past week
  - Critical vs. warning breakdown
  - Active vs. resolved alerts
  - Detailed alert list with timestamps
  - Device-specific summaries
  - Alert trends and statistics

---

## Predictive Maintenance & Analytics

### Health Index Calculation

Each device has a **Health Index (HI)** ranging from 0.0 to 1.0:

- **1.0**: Excellent health, all systems optimal
- **0.8-0.9**: Good health, minor issues
- **0.6-0.7**: Fair health, maintenance recommended
- **0.4-0.5**: Poor health, maintenance required soon
- **< 0.4**: Critical, immediate maintenance needed
- **0.0**: Unknown/insufficient data

### Remaining Useful Life (RUL)

**Predictive RUL Calculation**:

- Estimates days until device requires maintenance
- Based on current health index and degradation trends
- Considers historical performance and anomaly patterns
- Updates weekly with new data

### Abnormal Event Detection

The system automatically detects:

1. **Temperature Anomalies**:
   - Out-of-range temperatures
   - Rapid temperature changes (>2°C in 5 minutes)
   - Temperature instability (high variance)

2. **Door Anomalies**:
   - Door open too long (>30 minutes)
   - Excessive door events (>20 per day)
   - Door sensor inconsistencies

3. **Sensor-Specific Anomalies**:
   - Humidity deviations (incubators)
   - CO₂ level issues (incubators)
   - Vibration anomalies (centrifuges)
   - Voltage fluctuations (microscopes)

4. **Cross-Feature Anomalies**:
   - Door + temperature correlation issues
   - Temperature + humidity correlation (incubators)
   - Recovery time analysis after disturbances

5. **System Anomalies**:
   - Stuck sensors (constant readings)
   - Clock drift (device time vs. server time)
   - Telemetry rate anomalies (too fast/slow)
   - Data pipeline bugs

### Analytics Features

- **Health History**: Track health index over time (8-week history)
- **Degradation Rate**: Calculate rate of health decline
- **Risk Level Assessment**: Low, Medium, High, Critical classifications
- **Confidence Scores**: Reliability of predictions based on data quality
- **Predictive Insights**: Actionable recommendations for maintenance

### Weekly Analysis

- **Automated Analysis**: Runs every Monday at 2 AM UTC via GitHub Actions
- **Last 7 Days**: Analyzes the most recent week of data
- **Idempotent Processing**: Safe to run multiple times
- **Organization-Scoped**: Analyzes devices within each organization separately

---

## Automated Monitoring via GitHub Actions

The system uses **GitHub Actions** for automated background monitoring and analysis:

### 1. **Logical Alerts Service**

**Schedule**: Runs twice daily (8 AM and 8 PM UTC)

**Functionality**:
- Checks all devices across all organizations
- Validates logical conditions:
  - Door open/closed duration
  - Temperature ranges
  - Missing data detection
  - Device-specific conditions
  - Clock drift detection
  - Sensor stuck detection
  - Telemetry rate anomalies
- Creates alerts when conditions are violated
- Organization-scoped alert generation

### 2. **Predictive Maintenance Analysis**

**Schedule**: Runs weekly (Monday 2 AM UTC)

**Functionality**:
- Analyzes last 7 days of timeseries data
- Detects abnormal behavior patterns
- Calculates health indexes
- Estimates remaining useful life (RUL)
- Generates maintenance predictions
- Updates analytics for each device
- Organization-specific analysis

### 3. **Device Online Status Check**

**Schedule**: Runs every 5 minutes

**Functionality**:
- Checks if devices are actively sending data
- Updates online/offline status
- Compares last data timestamp with thresholds
- Automatic status synchronization
- Organization-scoped status updates

### 4. **Weekly Alert Report**

**Schedule**: Runs every Monday at 8 AM UTC

**Functionality**:
- Gathers all alerts from the past week
- Generates comprehensive email reports
- Sends reports to all organization members
- Includes statistics and detailed alert lists
- Organization-specific reports

### 5. **Logs Generation**

**Schedule**: Runs periodically (configurable)

**Functionality**:
- Analyzes timeseries data for significant changes
- Generates activity logs:
  - Door open/close events
  - Temperature changes (>2°C)
  - Humidity changes (>10%)
  - CO₂ changes (>2%)
  - Vibration changes (centrifuges)
  - Status changes (online/offline)
- Prevents duplicate log entries
- Organization-scoped log generation

### GitHub Actions Benefits

- **No Server Costs**: Runs on GitHub's infrastructure
- **Reliable Execution**: Automatic retries and error handling
- **Scalable**: Handles unlimited organizations and devices
- **Audit Trail**: All actions logged in GitHub Actions history
- **Manual Triggers**: Can be manually triggered for testing

---

## Visual Monitoring & Image System

### Current Image Capabilities

The system includes infrastructure for image capture and storage:

- **Device Image Support**: Each device can have associated images
- **Image Storage**: Firebase Storage integration ready
- **Image Display**: UI components for viewing device images
- **Image Metadata**: Timestamps and captions support

### ESP32-CAM Integration (Future Enhancement)

#### Overview

**ESP32-CAM Module** (specifically the **ESP32-WROVER** development module) can be integrated to provide visual monitoring capabilities:

#### Proposed Features

1. **Automatic Door Open Snapshots**:
   - Camera triggers when door sensor detects "open" state
   - Captures image before door closes
   - Stores image with timestamp and device ID
   - Links image to specific door event in logs

2. **Scheduled Snapshots**:
   - Periodic images (configurable interval)
   - Daily summary images
   - Before/after maintenance images

3. **Motion Detection**:
   - Trigger images on motion detection
   - Useful for security and activity monitoring

4. **Image Management**:
   - View images in device detail screen
   - Image gallery per device
   - Image annotation and notes
   - Delete old images automatically

#### Implementation Details

**Hardware Requirements**:
- ESP32-WROVER development module
- Camera module (OV2640 or OV3660)
- WiFi connectivity
- Power supply

**Integration Points**:
- Add "Camera" sensor type during device setup
- Configure camera parameters (resolution, quality, trigger mode)
- Link camera to door sensor for automatic triggering
- Image upload to Firebase Storage
- Image metadata stored in Realtime Database

**User Interface**:
- Camera configuration in device settings
- Image gallery in device detail screen
- Image viewer with zoom and download
- Image timeline showing capture history

**Use Cases**:
- **Security**: Verify authorized access
- **Inventory**: Visual confirmation of contents
- **Maintenance**: Before/after maintenance documentation
- **Compliance**: Audit trail with visual evidence
- **Remote Monitoring**: Visual check without physical presence

**Note**: This feature is planned for future implementation and can be added to any device after initial setup. The current system architecture already supports image storage and display, making ESP32-CAM integration straightforward when ready.

---

## Maintenance Scheduling

### Maintenance Types

1. **Preventive Maintenance**:
   - Scheduled based on time intervals
   - Routine checks and calibrations
   - Cleaning and lubrication

2. **Predictive Maintenance**:
   - Triggered by health index thresholds
   - Based on degradation trends
   - Recommended by analytics system

3. **Corrective Maintenance**:
   - Linked to resolved alerts
   - Post-failure repairs
   - Emergency maintenance

### Maintenance Features

#### Scheduling

- **Recurring Schedules**: Daily, weekly, monthly, quarterly
- **Date-Based**: Specific dates or date ranges
- **Condition-Based**: Triggered by health metrics or alerts
- **Maintenance Templates**: Pre-configured maintenance tasks

#### Task Management

- **Task Lists**: Breakdown of maintenance steps
- **Assigned Technicians**: Assign tasks to specific users
- **Due Dates**: Clear deadlines and reminders
- **Completion Tracking**: Mark tasks as complete
- **Notes & Documentation**: Add notes and photos

#### Maintenance History

- **Complete History**: All past maintenance records
- **Maintenance Intervals**: Track time between maintenance
- **Cost Tracking**: Record maintenance costs (optional)
- **Parts Inventory**: Track parts used in maintenance

### Maintenance Notifications

- **Upcoming Maintenance**: Notifications for scheduled maintenance
- **Overdue Maintenance**: Alerts for missed maintenance
- **Maintenance Reminders**: Email and push notifications
- **Completion Confirmations**: Notifications when maintenance is complete

---

## Activity Logs & Audit Trail

### Log Types

1. **Device Actions**:
   - Door open/close events
   - Temperature changes
   - Configuration changes
   - Status changes

2. **User Actions**:
   - Login/logout events
   - Device additions/deletions
   - Alert acknowledgments
   - Maintenance completions

3. **System Actions**:
   - Automated alerts
   - Scheduled maintenance triggers
   - Data backups
   - System updates

### Log Features

- **Comprehensive Logging**: All significant events logged
- **Searchable**: Filter by device, user, date, or action type
- **Real-Time**: Logs appear immediately
- **Export**: Download logs as CSV or JSON
- **Retention**: Configurable log retention periods
- **Organization-Scoped**: Logs isolated per organization

### Audit Trail Benefits

- **Compliance**: Meet regulatory requirements
- **Troubleshooting**: Track down issues quickly
- **Accountability**: Know who did what and when
- **Analysis**: Understand usage patterns
- **Security**: Detect unauthorized access

---

## Data Backup & Recovery

### Backup Features

#### Manual Backups

- **On-Demand Backups**: Create backup anytime
- **Backup Scope**: Select devices or entire organization
- **Backup Format**: JSON export format
- **Backup Storage**: Download or store in Firebase

#### Automated Backups

- **Scheduled Backups**: Daily, weekly, or monthly
- **Retention Policy**: Keep last N backups
- **Backup Verification**: Verify backup integrity

#### Backup Contents

- Device configurations
- Telemetry data (configurable time range)
- Alert history
- Maintenance records
- User assignments
- Analytics data

### Recovery Options

- **Full Restore**: Restore entire organization
- **Selective Restore**: Restore specific devices
- **Point-in-Time Recovery**: Restore to specific date
- **Data Import**: Import data from backup files

---

## Security & Compliance

### Data Security

#### Multi-Tenant Isolation

- **Organization Scoping**: All data scoped to organizations
- **Firebase Security Rules**: Database-level access control
- **User Membership Validation**: Verify user belongs to organization
- **Role-Based Permissions**: Enforced at database and application levels

#### Authentication Security

- **Firebase Authentication**: Industry-standard authentication
- **Password Requirements**: Strong password policies
- **Session Management**: Secure session handling
- **Account Lockout**: Protection against brute force

#### Data Encryption

- **In Transit**: HTTPS/TLS encryption
- **At Rest**: Firebase encryption
- **Backup Encryption**: Encrypted backup files

### Compliance Features

- **Audit Logs**: Complete audit trail
- **Data Retention**: Configurable retention policies
- **Access Logs**: Track all data access
- **Privacy Controls**: User data privacy settings
- **GDPR Ready**: Data export and deletion capabilities

### Firebase Security Rules

The system implements comprehensive Firebase Realtime Database security rules:

- **Organization Access**: Users can only access their organizations
- **Role Validation**: Role checks at database level
- **Data Validation**: Schema validation for all writes
- **Service Account Access**: GitHub Actions use service accounts with limited permissions

---

## Future Enhancements

### Planned Features

1. **Mobile App Enhancements**:
   - Push notifications for critical alerts
   - Offline mode with sync
   - Biometric authentication
   - Dark mode improvements

2. **Advanced Analytics**:
   - Machine learning predictions
   - Anomaly detection algorithms
   - Trend forecasting
   - Comparative analytics (device-to-device)

3. **Integration Capabilities**:
   - API for third-party integrations
   - Webhook support
   - MQTT broker integration
   - REST API endpoints

4. **Reporting Enhancements**:
   - Custom report builder
   - PDF report generation
   - Scheduled report delivery
   - Interactive dashboards

5. **ESP32-CAM Visual Monitoring**:
   - Door-triggered snapshots
   - Motion detection
   - Scheduled captures
   - Image analysis

6. **Advanced Maintenance**:
   - Parts inventory management
   - Maintenance cost tracking
   - Vendor management
   - Maintenance contracts

7. **Collaboration Features**:
   - Team annotations on alerts
   - Shared device notes
   - Collaborative troubleshooting
   - Knowledge base

---

## Technical Architecture

### Technology Stack

- **Frontend**: Flutter (iOS, Android, Web)
- **Backend**: Firebase Realtime Database
- **Authentication**: Firebase Authentication
- **Storage**: Firebase Storage (for images)
- **Automation**: GitHub Actions
- **Hosting**: Firebase Hosting
- **Analytics**: Custom predictive maintenance algorithms

### Database Structure

```
organizations/
  {orgId}/
    profile/          # Organization details
    members/          # Organization members and roles
    invites/          # Pending invitations
    devices/          # Device configurations and live data
    alerts/           # Alert records
    timeseries/       # Historical telemetry data
    analytics/        # Predictive maintenance data
    logs/             # Activity logs
    maintenance/      # Maintenance schedules and records
    chat/             # Organization chat messages
users/                # Global user profiles
userOrgs/             # User-organization membership index
```

### Scalability

- **Horizontal Scaling**: Firebase automatically scales
- **Organization Isolation**: Each organization is independent
- **Efficient Queries**: Optimized database queries
- **Data Archiving**: Configurable data retention
- **Caching**: Client-side caching for performance

---

## Conclusion

The **Biotech Lab Digital Twin System** provides a comprehensive, scalable, and secure platform for monitoring and managing laboratory equipment. With features ranging from real-time monitoring to predictive maintenance, automated alerts to visual monitoring capabilities, the system addresses all aspects of modern laboratory equipment management.

### Key Differentiators

1. **Multi-Tenant Architecture**: True data isolation per organization
2. **Predictive Intelligence**: AI-powered maintenance predictions
3. **Automated Operations**: GitHub Actions for continuous monitoring
4. **Role-Based Security**: Granular access control
5. **Comprehensive Monitoring**: Real-time telemetry and visual monitoring
6. **Future-Ready**: ESP32-CAM integration ready for visual monitoring

### Get Started

1. **Create an Organization**: Register and create your organization
2. **Add Devices**: Use the device wizard to add your equipment
3. **Invite Team Members**: Add team members with appropriate roles
4. **Monitor**: Access real-time dashboards and alerts
5. **Maintain**: Use predictive insights for proactive maintenance

---

**Version**: 2.0  
**Last Updated**: January 2025  
**Maintained by**: Biotech Lab Development Team

