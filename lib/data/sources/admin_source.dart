import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/user_model.dart';

class AdminSource {
  static const String _baseUrl = 'https://us-central1-biotech-lab-digital-twin.cloudfunctions.net';
  
  // Firebase Admin SDK service account key (from your Firebase Data folder)
  static const String _serviceAccountKey = '''
  {
    "type": "removed_service_account",
    "project_id": "biotech-lab-digital-twin",
    "private_key_id": "REMOVED_KEY_ID",
    "private_key_removed": "REMOVED_PRIVATE_KEY_BEGIN\\nMIIEvQIBADANBgkqhkiG9w0BAQEFAASCBKcwggSjAgEAAoIBAQDSIqECyrbgIq9a\\nbcZjio9Ymnty18YgUqWTLRz0Q5dPtQqi7QkQbM2jziQHBLpnV4k7VOKrGOTPRugo\\nFgZFjx2dWBr5rrfFNMLzjT9/JlvA4tjjcJ8xfIuBcFshK1LfYvbdj2JB5WeWVp5m\\nFquR4GHWMU2n6ejSBpEUWTCexJY/ZlTx6b+mctSb9rRvDmoX+Wk0lA1HoEznsWqN\\nAbhS7gOmQznCqEpaY+RwIRxHCyPmUV+xjnQMCAOHXF35Wrv9dCF7F4j8T8fsrTii\\nOecj/rJOzgJ1DrS9Gdun6I5phycWdmjzieiGXI9nVQ2utoxvMCXlrC61QGgm6Vpl\\nR/uU8jYHAgMBAAECggUAUN2zsbPaOZoPelDZcnAdpv7YOANSgxjbEC7hwByMy8dD\\nfxySCuicIIgRdEP9Cgz1Skhp7Gcpkpzadaa4JiejwWvpAaIbpYAe8AQw5dkYoTuL\\nNMef87bWpuranwKho0bd8ridmvdR7FiMH4Rk5UAA1qFlnZNWHhEZ3sdN/yNvIJkp\\nESWHTyecEkIOgylZSVHj5G/8Oyux71PhRZ1uSiN6K47h/r/8v04drqQ+AoD1d5pa\\nn8nAiVxF9ssFXs2sJHWs/5vboEQsFY87o8K4mukBXTDQ7QTZ5Aljxhsw43cD0BtN\\ncyZXMVoP3jKmER1DexYPgndAVBsFSSxQ8H55bOe3KQKBgQD/ATlq8Are0d7pRul2\\nXCodKlNYW9bmcwi+7e3QV2RwcuUo6iSwUa980W8uBIDRVfMTF7Li95VByu0RMY+W\\nOdPPkMgzz6/wQckM20xnVw4/RaaR78ANF0nu3txCzok3+WtySYLI2QwNbYrB/UqT\\nJzKmwzOqy7+be+btB3ZR4D++nwKBgQDS9JNQ9HogjgGD//Hez9HShTTpAGSW+Dsu\\nalV2x1nii+ogZmcS5dWKhlb50Z3bfkGz+iBDBtQJHlySFab9+RSarl4jzmT/IVbJ\\nwlNuf2tB1FBewQZVa3wYF6YI0Z4gQCrYeNnVfDll3xwKMcgDH6WRMnhn3Ny7wV60\\nOpZrpacXmQKBgQCCVkTbtK9JrilqQFVpqrfXyl9pJR/VD+zjcccAmvp6Qy9/1xVD\\njazNdlqGQcT5uh2Qn6dOPM9sHmVHSXajiREK4WyClt/NREKXsKr/ks50Zow5wTn/\\nNu0SC5S3DMuz8WcKtioDsHRplJi8iFMKnZlVBSauYI+h0BV7BzphpOXP7wKBgC/1\\nQCRwX+9UuU17+02vK0FT3TJ3T2bu6e1kaSeGrI2PR1u0TAyEyaYjYlSK7fs/WcqD\\nu5/hRoUILP1dBMjKPn/n0ikLu/QwbR2TGwqM1yJxFRBli34R4HVNswZgOTWVwOfT\\nmZoqEpZxQVuj85eaMzauJadfE6Nvk4sfoqC4WSNJAoGAVNSNIVuCt8XE+CaDr4UY\\nwOX8YCWMZqIgWEH0reezZ2C0bN2cYEzD7Uf7fkGKQZGk/QHj0BGwQMbCK3r8+avK\\nlt3MwMUYb83ve/pS5HKxP7d2fb1jaGq86Mi3q1Xs8hs813FB4gCZWbLs0yJt26+J\\n5CNV6E+5dTG/un5okRBT1Pw=\\nREMOVED_PRIVATE_KEY_END\\n",
    "client_email_removed": "REMOVED_SERVICE_ACCOUNT_EMAIL",
    "client_id": "106267179965389308963",
    "auth_uri": "https://accounts.google.com/o/oauth2/auth",
    "token_uri": "https://oauth2.googleapis.com/token",
    "auth_provider_x509_cert_url": "https://www.googleapis.com/oauth2/v1/certs",
    "client_x509_cert_url": "https://www.googleapis.com/robot/v1/metadata/x509/firebase-adminsdk-fbsvc%40biotech-lab-digital-twin.iam.gserviceaccount.com",
    "universe_domain": "googleapis.com"
  }
  ''';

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
    final payload = {
      'iss': 'REMOVED_SERVICE_ACCOUNT_EMAIL',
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
