/**
 * GitHub Actions script to send weekly alert reports via email
 * 
 * This script runs every Monday at 8 AM UTC and sends an email report
 * containing all alerts from the previous week.
 * 
 * Uses nodemailer with Gmail to send the reports.
 */

const admin = require('firebase-admin');
const nodemailer = require('nodemailer');

// Initialize Firebase Admin SDK from service account
try {
  if (!process.env.FIREBASE_SERVICE_ACCOUNT) {
    throw new Error('FIREBASE_SERVICE_ACCOUNT environment variable is not set');
  }

  const serviceAccount = JSON.parse(process.env.FIREBASE_SERVICE_ACCOUNT.trim());
  
  // Get database URL from environment
  let databaseURL = process.env.FIREBASE_DATABASE_URL;
  if (!databaseURL || databaseURL.trim() === '') {
    throw new Error('FIREBASE_DATABASE_URL environment variable is not set');
  }
  
  // Clean up the URL
  databaseURL = databaseURL
    .trim()
    .replace(/^["']|["']$/g, '')
    .replace(/\/+$/, '')
    .replace(/\s+/g, '')
    .replace(/[\n\r]/g, '');
  
  if (!databaseURL.startsWith('https://')) {
    throw new Error(`Invalid database URL: must start with https://. Got: ${databaseURL}`);
  }
  
  if (!databaseURL.includes('.firebasedatabase.app')) {
    throw new Error(`Invalid database URL: must contain .firebasedatabase.app. Got: ${databaseURL}`);
  }
  
  console.log(`📡 Using database URL: ${databaseURL}`);

  if (!admin.apps.length) {
    admin.initializeApp({
      credential: admin.credential.cert(serviceAccount),
      databaseURL: databaseURL,
    });
    console.log('✅ Firebase Admin initialized');
  }
} catch (error) {
  console.error('❌ Failed to initialize Firebase Admin:', error.message);
  if (error.message.includes('JSON') || error.name === 'SyntaxError') {
    console.error('   Make sure FIREBASE_SERVICE_ACCOUNT is valid JSON');
  }
  if (error.message.includes('not set') || error.message.includes('empty')) {
    console.error('   Make sure ALERT_REPORT_BOT secret is configured in GitHub');
  }
  process.exit(1);
}

const db = admin.database();

// Gmail configuration from environment variables
const GMAIL_USER = process.env.GMAIL_USER;
const GMAIL_APP_PASSWORD = process.env.GMAIL_APP_PASSWORD;
if (!GMAIL_USER || !GMAIL_APP_PASSWORD) {
  console.error('❌ Missing GMAIL_USER or GMAIL_APP_PASSWORD environment variable');
  process.exit(1);
}
// If REPORT_RECIPIENTS is set, use it; otherwise fetch all users from Firebase
const USE_CUSTOM_RECIPIENTS = process.env.REPORT_RECIPIENTS && process.env.REPORT_RECIPIENTS.trim() !== '';

/**
 * Main function to generate and send weekly alert report
 */
async function sendWeeklyReport() {
  console.log('📧 Starting weekly alert report generation...');
  
  try {
    // Calculate date range (last 7 days)
    const now = new Date();
    const oneWeekAgo = new Date(now.getTime() - 7 * 24 * 60 * 60 * 1000);
    const startTimestamp = oneWeekAgo.getTime();
    const endTimestamp = now.getTime();
    
    console.log(`📅 Fetching alerts from ${oneWeekAgo.toISOString()} to ${now.toISOString()}`);
    
    // Get all organizations
    const orgsRef = db.ref('organizations');
    const orgsSnapshot = await orgsRef.once('value');
    
    if (!orgsSnapshot.exists()) {
      console.log('⚠️ No organizations found in database');
      process.exit(0);
    }
    
    const organizations = orgsSnapshot.val();
    const orgIds = Object.keys(organizations);
    console.log(`🏢 Found ${orgIds.length} organizations`);
    
    // Process each organization
    for (const orgId of orgIds) {
      try {
        // Get organization profile
        const orgProfileRef = db.ref(`organizations/${orgId}/profile`);
        const orgProfileSnapshot = await orgProfileRef.once('value');
        const orgProfile = orgProfileSnapshot.val();
        const orgName = orgProfile?.name || 'Unknown Organization';
        
        console.log(`\n📊 Processing organization: ${orgName} (${orgId})`);
        
        // Fetch alerts for this organization
        const alertsRef = db.ref(`organizations/${orgId}/alerts`);
        const alertsSnapshot = await alertsRef.once('value');
        
        if (!alertsSnapshot.exists()) {
          console.log(`   ⚠️ No alerts found for ${orgName}`);
          continue;
        }
        
        const allAlerts = alertsSnapshot.val();
        const alertIds = Object.keys(allAlerts);
        
        // Filter alerts from the last week
        const weeklyAlerts = [];
        for (const alertId of alertIds) {
          const alert = allAlerts[alertId];
          const alertTimestamp = alert.timestamp || 0;
          
          // Handle both seconds and milliseconds timestamps
          const normalizedTimestamp = alertTimestamp < 1000000000000 
            ? alertTimestamp * 1000 
            : alertTimestamp;
          
          if (normalizedTimestamp >= startTimestamp && normalizedTimestamp <= endTimestamp) {
            weeklyAlerts.push({
              id: alertId,
              ...alert,
              timestamp: normalizedTimestamp,
            });
          }
        }
        
        // Sort by timestamp (newest first)
        weeklyAlerts.sort((a, b) => b.timestamp - a.timestamp);
        
        console.log(`   📊 Found ${weeklyAlerts.length} alerts in the last week for ${orgName}`);
        
        // Get organization members to send report to
        const membersRef = db.ref(`organizations/${orgId}/members`);
        const membersSnapshot = await membersRef.once('value');
        const members = membersSnapshot.val() || {};
        const memberUserIds = Object.keys(members);
        
        // Get user emails for organization members
        const recipients = await getOrganizationMemberEmails(memberUserIds);
        console.log(`   📧 Sending report to ${recipients.length} members of ${orgName}`);
        
        // Generate and send email report for this organization
        if (recipients.length > 0) {
          await sendEmailReport(weeklyAlerts, startTimestamp, endTimestamp, recipients, orgName);
        }
      } catch (error) {
        console.error(`❌ Error processing organization ${orgId}:`, error);
        // Continue with next organization
      }
    }
    
    console.log('\n✅ Weekly alert report sent successfully for all organizations');
    process.exit(0);
  } catch (error) {
    console.error('❌ Error generating weekly alert report:', error);
    process.exit(1);
  }
}

/**
 * Get user emails for organization members
 */
async function getOrganizationMemberEmails(memberUserIds) {
  try {
    // If custom recipients are set, use those
    if (USE_CUSTOM_RECIPIENTS) {
      return process.env.REPORT_RECIPIENTS.split(',').map(email => email.trim());
    }
    
    if (!memberUserIds || memberUserIds.length === 0) {
      return [];
    }
    
    // Fetch user emails from Firebase
    const usersRef = db.ref('users');
    const userEmails = [];
    
    for (const userId of memberUserIds) {
      try {
        const userSnapshot = await usersRef.child(userId).once('value');
        if (userSnapshot.exists()) {
          const user = userSnapshot.val();
          const email = user.email;
          
          if (email && email.trim() !== '') {
            userEmails.push(email.trim());
          }
        }
      } catch (error) {
        console.error(`   ⚠️ Error fetching user ${userId}:`, error.message);
      }
    }
    
    // Remove duplicates
    const uniqueEmails = [...new Set(userEmails)];
    
    return uniqueEmails.length > 0 ? uniqueEmails : [];
  } catch (error) {
    console.error('❌ Error fetching organization member emails:', error);
    return [];
  }
}

/**
 * Send email report with alerts
 */
async function sendEmailReport(alerts, startTimestamp, endTimestamp, recipients, organizationName = 'System') {
  try {
    // Create transporter
    const transporter = nodemailer.createTransport({
      service: 'gmail',
      auth: {
        user: GMAIL_USER,
        pass: GMAIL_APP_PASSWORD,
      },
    });
    
    // Calculate statistics
    const criticalCount = alerts.filter(a => a.severity === 'critical').length;
    const warningCount = alerts.filter(a => a.severity === 'warning').length;
    const activeCount = alerts.filter(a => a.status === 'active').length;
    const acknowledgedCount = alerts.filter(a => a.ackBy && a.ackBy !== '').length;
    const closedCount = alerts.filter(a => a.status === 'closed' || a.closedBy).length;
    
    // Format date range
    const startDate = new Date(startTimestamp).toLocaleDateString('en-US', {
      weekday: 'long',
      year: 'numeric',
      month: 'long',
      day: 'numeric',
    });
    const endDate = new Date(endTimestamp).toLocaleDateString('en-US', {
      weekday: 'long',
      year: 'numeric',
      month: 'long',
      day: 'numeric',
    });
    
    // Generate HTML email content
    const htmlContent = generateEmailHTML(alerts, {
      startDate,
      endDate,
      criticalCount,
      warningCount,
      activeCount,
      acknowledgedCount,
      closedCount,
      totalCount: alerts.length,
      organizationName: organizationName,
    });
    
    // Generate plain text version
    const textContent = generateEmailText(alerts, {
      startDate,
      endDate,
      criticalCount,
      warningCount,
      activeCount,
      acknowledgedCount,
      closedCount,
      totalCount: alerts.length,
      organizationName: organizationName,
    });
    
    // Send email to all recipients
    for (const recipient of recipients) {
      await transporter.sendMail({
        from: `"Biotech Lab System" <${GMAIL_USER}>`,
        to: recipient,
        subject: `📊 ${organizationName} - Weekly Alert Report - ${alerts.length} Alerts (${startDate} to ${endDate})`,
        text: textContent,
        html: htmlContent,
      });
      
      console.log(`   ✅ Email sent to ${recipient}`);
    }
    
    console.log(`✅ Sent ${recipients.length} email(s) successfully`);
  } catch (error) {
    console.error('❌ Error sending email:', error);
    throw error;
  }
}

/**
 * Generate HTML email content
 */
function generateEmailHTML(alerts, stats) {
  let html = `
    <!DOCTYPE html>
    <html>
    <head>
      <style>
        body { font-family: Arial, sans-serif; line-height: 1.6; color: #333; }
        .container { max-width: 800px; margin: 0 auto; padding: 20px; }
        .header { background: #2196F3; color: white; padding: 20px; border-radius: 5px 5px 0 0; }
        .content { background: #f9f9f9; padding: 20px; border: 1px solid #ddd; }
        .stats { display: flex; flex-wrap: wrap; gap: 15px; margin: 20px 0; }
        .stat-box { background: white; padding: 15px; border-radius: 5px; flex: 1; min-width: 150px; box-shadow: 0 2px 4px rgba(0,0,0,0.1); }
        .stat-label { font-size: 12px; color: #666; text-transform: uppercase; }
        .stat-value { font-size: 24px; font-weight: bold; margin-top: 5px; }
        .critical { color: #f44336; }
        .warning { color: #ff9800; }
        .alert-item { background: white; padding: 15px; margin: 10px 0; border-left: 4px solid #ddd; border-radius: 3px; }
        .alert-critical { border-left-color: #f44336; }
        .alert-warning { border-left-color: #ff9800; }
        .alert-header { display: flex; justify-content: space-between; align-items: center; margin-bottom: 10px; }
        .alert-severity { padding: 3px 10px; border-radius: 3px; font-size: 12px; font-weight: bold; }
        .severity-critical { background: #f44336; color: white; }
        .severity-warning { background: #ff9800; color: white; }
        .alert-time { color: #666; font-size: 12px; }
        .no-alerts { text-align: center; padding: 40px; color: #666; }
        .footer { text-align: center; padding: 20px; color: #666; font-size: 12px; }
      </style>
    </head>
    <body>
      <div class="container">
        <div class="header">
          <h1>📊 ${stats.organizationName || 'Weekly Alert Report'}</h1>
          <p>Weekly Alert Report - ${stats.startDate} to ${stats.endDate}</p>
        </div>
        <div class="content">
          <div class="stats">
            <div class="stat-box">
              <div class="stat-label">Total Alerts</div>
              <div class="stat-value">${stats.totalCount}</div>
            </div>
            <div class="stat-box">
              <div class="stat-label">Critical</div>
              <div class="stat-value critical">${stats.criticalCount}</div>
            </div>
            <div class="stat-box">
              <div class="stat-label">Warning</div>
              <div class="stat-value warning">${stats.warningCount}</div>
            </div>
            <div class="stat-box">
              <div class="stat-label">Active</div>
              <div class="stat-value">${stats.activeCount}</div>
            </div>
            <div class="stat-box">
              <div class="stat-label">Acknowledged</div>
              <div class="stat-value">${stats.acknowledgedCount}</div>
            </div>
            <div class="stat-box">
              <div class="stat-label">Closed</div>
              <div class="stat-value">${stats.closedCount}</div>
            </div>
          </div>
  `;
  
  if (alerts.length === 0) {
    html += `
      <div class="no-alerts">
        <h2>✅ No Alerts This Week</h2>
        <p>Great job! No alerts were generated during this period.</p>
      </div>
    `;
  } else {
    html += '<h2>Alert Details</h2>';
    alerts.forEach(alert => {
      const severityClass = alert.severity === 'critical' ? 'alert-critical' : 'alert-warning';
      const severityBadgeClass = alert.severity === 'critical' ? 'severity-critical' : 'severity-warning';
      const alertDate = new Date(alert.timestamp).toLocaleString('en-US', {
        year: 'numeric',
        month: 'short',
        day: 'numeric',
        hour: '2-digit',
        minute: '2-digit',
      });
      
      html += `
        <div class="alert-item ${severityClass}">
          <div class="alert-header">
            <div>
              <strong>${alert.deviceName || alert.deviceId || 'Unknown Device'}</strong>
              <span class="alert-severity ${severityBadgeClass}">${alert.severity.toUpperCase()}</span>
            </div>
            <div class="alert-time">${alertDate}</div>
          </div>
          <p><strong>Message:</strong> ${alert.message || 'No message'}</p>
          <p><strong>Status:</strong> ${alert.status || 'unknown'} ${alert.ackBy ? '(Acknowledged)' : ''} ${alert.closedBy ? '(Closed)' : ''}</p>
        </div>
      `;
    });
  }
  
  html += `
        </div>
        <div class="footer">
          <p>This is an automated report from Biotech Lab Monitoring System</p>
          <p>Generated on ${new Date().toLocaleString()}</p>
        </div>
      </div>
    </body>
    </html>
  `;
  
  return html;
}

/**
 * Generate plain text email content
 */
function generateEmailText(alerts, stats) {
  let text = `
${stats.organizationName || 'WEEKLY ALERT REPORT'}
${'='.repeat((stats.organizationName || 'WEEKLY ALERT REPORT').length)}

Period: ${stats.startDate} to ${stats.endDate}

STATISTICS:
-----------
Total Alerts: ${stats.totalCount}
Critical: ${stats.criticalCount}
Warning: ${stats.warningCount}
Active: ${stats.activeCount}
Acknowledged: ${stats.acknowledgedCount}
Closed: ${stats.closedCount}

`;

  if (alerts.length === 0) {
    text += '✅ No Alerts This Week\nGreat job! No alerts were generated during this period.\n';
  } else {
    text += 'ALERT DETAILS:\n-----------\n\n';
    alerts.forEach((alert, index) => {
      const alertDate = new Date(alert.timestamp).toLocaleString('en-US', {
        year: 'numeric',
        month: 'short',
        day: 'numeric',
        hour: '2-digit',
        minute: '2-digit',
      });
      
      text += `${index + 1}. [${alert.severity.toUpperCase()}] ${alert.deviceName || alert.deviceId || 'Unknown Device'}\n`;
      text += `   Time: ${alertDate}\n`;
      text += `   Message: ${alert.message || 'No message'}\n`;
      text += `   Status: ${alert.status || 'unknown'} ${alert.ackBy ? '(Acknowledged)' : ''} ${alert.closedBy ? '(Closed)' : ''}\n\n`;
    });
  }
  
  text += `\n---\nThis is an automated report from Biotech Lab Monitoring System\nGenerated on ${new Date().toLocaleString()}`;
  
  return text;
}

// Run the report
sendWeeklyReport();

