import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import '../core/utils/debug_logger.dart';
import 'app_error_handler.dart';

class NetworkService {
  static final NetworkService _instance = NetworkService._internal();
  factory NetworkService() => _instance;
  NetworkService._internal();

  Timer? _connectivityTimer;
  bool _isConnected = true;
  final List<VoidCallback> _listeners = [];

  bool get isConnected => _isConnected;

  void addListener(VoidCallback listener) {
    _listeners.add(listener);
  }

  void removeListener(VoidCallback listener) {
    _listeners.remove(listener);
  }

  void initialize() {
    // Start connectivity check in background
    Future.microtask(() => _startConnectivityCheck());
  }

  void _startConnectivityCheck() {
    // Check connectivity every 30 seconds in background
    _connectivityTimer = Timer.periodic(const Duration(seconds: 30), (timer) {
      _checkConnectivityInBackground();
    });
  }

  void _checkConnectivityInBackground() {
    // Run connectivity check in background isolate
    Future.microtask(() => _checkConnectivity());
  }

  Future<void> _checkConnectivity() async {
    try {
      final result = await InternetAddress.lookup('google.com');
      final isConnected = result.isNotEmpty && result[0].rawAddress.isNotEmpty;
      
      if (_isConnected != isConnected) {
        _isConnected = isConnected;
        _notifyListeners();
        
        if (!isConnected) {
          DebugLogger.warning('Network disconnected');
          // Only clear auth state after extended network outage (30 seconds)
          _handleNetworkDisconnection();
        } else {
          DebugLogger.success('Network reconnected');
        }
      }
    } catch (e) {
      if (_isConnected) {
        _isConnected = false;
        _notifyListeners();
        DebugLogger.error('Network error', e);
        // Only start the disconnection timer, don't clear auth immediately
        _handleNetworkDisconnection();
      }
    }
  }

  void _notifyListeners() {
    for (final listener in _listeners) {
      try {
        listener();
      } catch (e) {
        DebugLogger.error('Error notifying network listener', e);
      }
    }
  }

  void _handleNetworkDisconnection() {
    // Just log the disconnection, don't clear auth state
    DebugLogger.info('Network disconnected - monitoring...');
    // Removed auth state clearing to prevent unwanted logouts
  }

  void dispose() {
    _connectivityTimer?.cancel();
    _listeners.clear();
  }
}
