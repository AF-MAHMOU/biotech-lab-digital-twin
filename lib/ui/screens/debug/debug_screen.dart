import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/constants/app_colors.dart';
import '../../../state/auth/auth_provider.dart';
import '../main/main_navigation_screen.dart';

class DebugScreen extends StatelessWidget {
  const DebugScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Debug Screen'),
      ),
      body: Consumer<AuthProvider>(
        builder: (context, authProvider, child) {
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Authentication Status:',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(height: 16),
                Text('Is Authenticated: ${authProvider.isAuthenticated}'),
                Text('Is Loading: ${authProvider.isLoading}'),
                Text('Error: ${authProvider.error ?? "None"}'),
                const SizedBox(height: 16),
                if (authProvider.user != null) ...[
                  Text('User UID: ${authProvider.user!.uid}'),
                  Text('User Email: ${authProvider.user!.email}'),
                  Text('User Role: ${authProvider.activeRole ?? "No role"}'),
                  Text('Display Name: ${authProvider.user!.displayName}'),
                ] else ...[
                  const Text('No user data'),
                ],
                const SizedBox(height: 32),
                ElevatedButton(
                  onPressed: () {
                    Navigator.of(context).pushReplacement(
                      MaterialPageRoute(
                        builder: (context) => const MainNavigationScreen(),
                      ),
                    );
                  },
                  child: const Text('Go to Main Navigation'),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
