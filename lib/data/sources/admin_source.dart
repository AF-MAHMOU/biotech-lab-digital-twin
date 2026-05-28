import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/user_model.dart';
import '../../core/constants/app_constants.dart';

class AdminSource {
  static String get _baseUrl => AppConstants.cloudFunctionsBaseUrl;
  
  // Firebase Admin SDK service account key - MOVED TO ENVIRONMENT VARIABLES
  // This file should NEVER contain actual private keys in production!
  // Use environment variables or secure key management instead.

  /// Get access token for Firebase Admin SDK
  Future<String> _getAccessToken() async {
    try {
      final response = await http.post(
        Uri.parse('https://oauth2.googleapis.com/token'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'grant_type': 'urn:ietf:params:oauth:grant-type:jwt-bearer',
          'assertion': await _createJWT(),
        }),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return data['access_token'];
      } else {
        throw Exception('Failed to get access token: ${response.body}');
      }
    } catch (e) {
      throw Exception('Error getting access token: $e');
    }
  }

  /// Create JWT for service account authentication
  Future<String> _createJWT() async {
    // This is a simplified JWT creation
    // In production, you'd use a proper JWT library
    final header = {
      'alg': 'RS256',
      'typ': 'JWT',
    };

    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    if (AppConstants.adminServiceAccountEmail.trim().isEmpty) {
      throw Exception('ADMIN_SERVICE_ACCOUNT_EMAIL is not configured');
    }
    final payload = {
      'iss': AppConstants.adminServiceAccountEmail,
      'scope': 'https://www.googleapis.com/auth/firebase.database https://www.googleapis.com/auth/identitytoolkit',
      'aud': 'https://oauth2.googleapis.com/token',
      'exp': now + 3600,
      'iat': now,
    };

    // Note: In a real implementation, you'd need to sign this JWT with the private key
    // For now, we'll use a simpler approach with Cloud Functions
    return 'simplified_jwt_token';
  }

  /// Change user role using Firebase Admin SDK
  Future<bool> changeUserRole(String userId, String newRole) async {
    try {
      if (_baseUrl.trim().isEmpty) {
        throw Exception('CLOUD_FUNCTIONS_BASE_URL is not configured');
      }
      // For now, we'll use a Cloud Function approach
      // You'll need to deploy a Cloud Function that handles role changes
      
      final response = await http.post(
        Uri.parse('$_baseUrl/changeUserRole'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer ${await _getAccessToken()}',
        },
        body: jsonEncode({
          'userId': userId,
          'role': newRole,
        }),
      );

      return response.statusCode == 200;
    } catch (e) {
      throw Exception('Failed to change user role: $e');
    }
  }

  /// Get all users (for owner management)
  Future<List<UserModel>> getAllUsers() async {
    try {
      if (_baseUrl.trim().isEmpty) {
        throw Exception('CLOUD_FUNCTIONS_BASE_URL is not configured');
      }
      final response = await http.get(
        Uri.parse('$_baseUrl/getAllUsers'),
        headers: {
          'Authorization': 'Bearer ${await _getAccessToken()}',
        },
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return (data['users'] as List)
            .map<UserModel>((user) => UserModel.fromJson(user))
            .toList();
      } else {
        throw Exception('Failed to get users: ${response.body}');
      }
    } catch (e) {
      throw Exception('Error getting users: $e');
    }
  }
}
