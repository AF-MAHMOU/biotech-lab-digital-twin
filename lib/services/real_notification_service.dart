import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'dart:typed_data';
import 'alert_state_service.dart';

class RealNotificationService {
  static final RealNotificationService _instance = RealNotificationService._internal();
  factory RealNotificationService() => _instance;
  RealNotificationService._internal();

  final FirebaseMessaging _firebaseMessaging = FirebaseMessaging.instance;
  final FlutterLocalNotificationsPlugin _localNotifications = FlutterLocalNotificationsPlugin();
  bool _isInitialized = false;

  Future<void> initialize() async {
    if (_isInitialized) return;

    // Initialize Firebase messaging
    await _initializeFirebaseMessaging();
    
    // Initialize local notifications
    await _initializeLocalNotifications();

    _isInitialized = true;
  }

  Future<void> _initializeFirebaseMessaging() async {
    // Request permission for notifications
    NotificationSettings settings = await _firebaseMessaging.requestPermission(
      alert: true,
      announcement: false,
      badge: true,
      carPlay: false,
      criticalAlert: true,
      provisional: false,
      sound: true,
    );

    print('Notification permission status: ${settings.authorizationStatus}');

    // Handle background messages
    FirebaseMessaging.onBackgroundMessage(_firebaseMessageHandler);

    // Handle foreground messages
    FirebaseMessaging.onMessage.listen(_handleForegroundMessage);

    // Handle notification taps when app is in background
    FirebaseMessaging.onMessageOpenedApp.listen(_handleNotificationTap);

    // Handle notification tap when app is terminated
    RemoteMessage? initialMessage = await _firebaseMessaging.getInitialMessage();
    if (initialMessage != null) {
      _handleNotificationTap(initialMessage);
    }
  }

  Future<void> _initializeLocalNotifications() async {
    const AndroidInitializationSettings initializationSettingsAndroid =
        AndroidInitializationSettings('@mipmap/ic_launcher');

    const DarwinInitializationSettings initializationSettingsIOS =
        DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    const InitializationSettings initializationSettings =
        InitializationSettings(
      android: initializationSettingsAndroid,
      iOS: initializationSettingsIOS,
    );

    await _localNotifications.initialize(
      initializationSettings,
      onDidReceiveNotificationResponse: _onNotificationTap,
    );

    // Create notification channel for critical alerts
    await _createNotificationChannel();
  }

  Future<void> _createNotificationChannel() async {
    const AndroidNotificationChannel channel = AndroidNotificationChannel(
      'critical_alerts',
      'Critical Lab Alerts',
      description: 'Notifications for critical laboratory equipment alerts',
      importance: Importance.max,
      enableVibration: true,
      playSound: true,
      sound: RawResourceAndroidNotificationSound('alert_sound'),
    );

    await _localNotifications
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.createNotificationChannel(channel);
  }

  void _handleForegroundMessage(RemoteMessage message) {
    print('🚨 FOREGROUND ALERT: ${message.notification?.title} - ${message.notification?.body}');
    
    // Check if alert has been viewed before showing notification
    final alertId = message.data['alertId'];
    if (alertId != null) {
      // Check viewed status asynchronously
      AlertStateService().isAlertViewed(alertId).then((isViewed) {
        if (isViewed) {
          print('⏭️ Alert $alertId already viewed - skipping foreground notification');
          return;
        }
        
        // Show notification only if not viewed
        _showSystemNotification(
          title: message.notification?.title ?? 'Lab Alert',
          body: message.notification?.body ?? 'Critical alert from lab equipment',
        );
      });
    } else {
      // No alert ID, show notification anyway
      _showSystemNotification(
        title: message.notification?.title ?? 'Lab Alert',
        body: message.notification?.body ?? 'Critical alert from lab equipment',
      );
    }
  }

  void _handleNotificationTap(RemoteMessage message) {
    print('Notification tapped: ${message.notification?.title}');
    // Navigate to alerts screen or device detail
  }

  void _onNotificationTap(NotificationResponse response) {
    print('Local notification tapped: ${response.payload}');
    // Handle notification tap
  }

  Future<void> _showSystemNotification({required String title, required String body}) async {
    final AndroidNotificationDetails androidDetails = AndroidNotificationDetails(
      'critical_alerts',
      'Critical Lab Alerts',
      channelDescription: 'Notifications for critical laboratory equipment alerts',
      importance: Importance.max,
      priority: Priority.high,
      icon: '@mipmap/ic_launcher',
      color: Color(0xFFD32F2F), // Red color for critical alerts
      enableVibration: true,
      playSound: false, // Disable notification sound - using in-app audio instead
      // sound: RawResourceAndroidNotificationSound('alert_sound'), // Removed - using in-app audio
      vibrationPattern: Int64List.fromList([0, 1000, 500, 1000]),
      fullScreenIntent: true,
      category: AndroidNotificationCategory.alarm,
    );

    const DarwinNotificationDetails iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: false, // Disable notification sound - using in-app audio instead
      // sound: 'alert_sound.mp3', // Removed - using in-app audio
      interruptionLevel: InterruptionLevel.critical,
    );

    final NotificationDetails notificationDetails = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    await _localNotifications.show(
      DateTime.now().millisecondsSinceEpoch.remainder(100000),
      title,
      body,
      notificationDetails,
    );
  }

  // Public method to show critical alerts
  Future<void> showCriticalAlert({required String title, required String body}) async {
    print('🚨 SHOWING CRITICAL ALERT: $title - $body');
    await _showSystemNotification(title: title, body: body);
  }

  // Method to check if alert should be shown (not already viewed)
  Future<bool> shouldShowAlert(String alertId) async {
    final alertStateService = AlertStateService();
    final isViewed = await alertStateService.isAlertViewed(alertId);
    print('🔍 Alert $alertId: isViewed=$isViewed, shouldShow=${!isViewed}');
    return !isViewed;
  }


  // Simple method to show a snackbar notification
  void showSnackbarNotification(BuildContext context, String title, String body) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
            Text(body),
          ],
        ),
        backgroundColor: Colors.red.shade600,
        duration: const Duration(seconds: 5),
        action: SnackBarAction(
          label: 'Dismiss',
          textColor: Colors.white,
          onPressed: () {
            ScaffoldMessenger.of(context).hideCurrentSnackBar();
          },
        ),
      ),
    );
  }

  Future<String?> getFCMToken() async {
    return await _firebaseMessaging.getToken();
  }

  Future<void> subscribeToAlerts() async {
    await _firebaseMessaging.subscribeToTopic('lab_alerts');
    print('✅ Subscribed to lab_alerts topic');
  }

  Future<void> unsubscribeFromAlerts() async {
    await _firebaseMessaging.unsubscribeFromTopic('lab_alerts');
    print('✅ Unsubscribed from lab_alerts topic');
  }

  // Register FCM token with Firebase Functions
  Future<void> registerFCMToken(String deviceId, String userId) async {
    try {
      final token = await getFCMToken();
      if (token != null) {
        print('📱 Registering FCM token for device $deviceId, user $userId');
        
        // Store token locally for now (in production, you'd call Firebase Functions)
        // This is a placeholder - in production you'd call the Cloud Function
        print('FCM Token: $token');
        
        // TODO: Call Firebase Function to store FCM token
        // await FirebaseFunctions.instance.httpsCallable('storeFCMToken').call({
        //   'deviceId': deviceId,
        //   'fcmToken': token,
        //   'userId': userId,
        // });
      }
    } catch (e) {
      print('❌ Error registering FCM token: $e');
    }
  }

  // Method to trigger notification when app is in background
  Future<void> triggerBackgroundAlert({required String title, required String body, String? alertId}) async {
    print('🚨 TRIGGERING BACKGROUND ALERT: $title - $body');
    
    // If alertId is provided, check if alert has been viewed
    if (alertId != null) {
      final shouldShow = await shouldShowAlert(alertId);
      if (!shouldShow) {
        print('⏭️ Alert $alertId already viewed - skipping notification');
        return;
      }
    }
    
    try {
      // Show notification directly using local notifications
      await _showSystemNotification(title: title, body: body);
      print('✅ Background alert notification shown successfully');
    } catch (e) {
      print('❌ Failed to show background alert: $e');
      
      // Fallback: Create a simulated background message
      final RemoteMessage simulatedMessage = RemoteMessage(
        data: {'source': 'manual'},
        notification: RemoteNotification(
          title: title,
          body: body,
        ),
      );
      
      // Call the background handler
      await _firebaseMessageHandler(simulatedMessage);
    }
  }
}

// Background message handler (must be top-level function)
Future<void> _firebaseMessageHandler(RemoteMessage message) async {
  print('🚨 BACKGROUND ALERT: ${message.notification?.title} - ${message.notification?.body}');
  
  // Check if alert has been viewed before showing notification
  final alertId = message.data['alertId'];
  if (alertId != null) {
    final alertStateService = AlertStateService();
    final isViewed = await alertStateService.isAlertViewed(alertId);
    if (isViewed) {
      print('⏭️ Alert $alertId already viewed - skipping Firebase notification');
      return;
    }
  }
  
  // Initialize Firebase if not already done
  await Firebase.initializeApp();
  
  // Initialize local notifications
  final FlutterLocalNotificationsPlugin localNotifications = FlutterLocalNotificationsPlugin();
  
  const AndroidInitializationSettings initializationSettingsAndroid =
      AndroidInitializationSettings('@mipmap/ic_launcher');

  const InitializationSettings initializationSettings =
      InitializationSettings(
    android: initializationSettingsAndroid,
  );

  await localNotifications.initialize(initializationSettings);
  
  // Show system notification
  final AndroidNotificationDetails androidDetails = AndroidNotificationDetails(
    'critical_alerts',
    'Critical Lab Alerts',
    channelDescription: 'Notifications for critical laboratory equipment alerts',
    importance: Importance.max,
    priority: Priority.high,
    icon: '@mipmap/ic_launcher',
    color: Color(0xFFD32F2F),
    enableVibration: true,
    playSound: false, // Disable notification sound - using in-app audio instead
    fullScreenIntent: true,
    category: AndroidNotificationCategory.alarm,
  );

  final NotificationDetails notificationDetails = NotificationDetails(
    android: androidDetails,
  );
  
  await localNotifications.show(
    DateTime.now().millisecondsSinceEpoch.remainder(100000),
    message.notification?.title ?? 'Lab Alert',
    message.notification?.body ?? 'Critical alert from lab equipment',
    notificationDetails,
  );
}
