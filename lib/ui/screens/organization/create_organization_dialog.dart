import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/constants/app_colors.dart';
import '../../../data/sources/organization_source.dart';
import '../../../state/auth/auth_provider.dart';

class CreateOrganizationDialog extends StatefulWidget {
  const CreateOrganizationDialog({super.key});

  @override
  State<CreateOrganizationDialog> createState() => _CreateOrganizationDialogState();
}

class _CreateOrganizationDialogState extends State<CreateOrganizationDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _orgSource = OrganizationSource();
  bool _isLoading = false;
  String? _error;

  String _generateSlug(String name) {
    return name
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9\s-]'), '')
        .replaceAll(RegExp(r'\s+'), '-')
        .replaceAll(RegExp(r'-+'), '-')
        .trim()
        .replaceAll(RegExp(r'^-|-$'), '');
  }

  Future<void> _createOrganization() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      // Check organization limit (max 3 OWNED orgs)
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final ownedOrgCount = authProvider.ownedOrganizationsCount;
      if (ownedOrgCount >= 3) {
        setState(() {
          _error = 'You have reached the maximum limit of 3 organizations you can own. You can still join other organizations, but cannot create more.';
          _isLoading = false;
        });
        return;
      }

      final name = _nameController.text.trim();
      final slug = _generateSlug(name);

      if (slug.isEmpty) {
        setState(() {
          _error = 'Invalid organization name';
          _isLoading = false;
        });
        return;
      }

      // Check if slug is available
      final isAvailable = await _orgSource.isSlugAvailable(slug);
      if (!isAvailable) {
        setState(() {
          _error = 'Organization name is already taken. Please choose another.';
          _isLoading = false;
        });
        return;
      }

      // Return the result
      if (mounted) {
        Navigator.of(context).pop({
          'name': name,
          'slug': slug,
        });
      }
    } catch (e) {
      setState(() {
        _error = 'Error: $e';
        _isLoading = false;
      });
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Create Organization'),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              controller: _nameController,
              decoration: const InputDecoration(
                labelText: 'Organization Name',
                hintText: 'Enter organization name',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.business_center),
              ),
              textCapitalization: TextCapitalization.words,
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Please enter an organization name';
                }
                if (value.trim().length < 3) {
                  return 'Organization name must be at least 3 characters';
                }
                return null;
              },
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(
                _error!,
                style: const TextStyle(
                  color: AppColors.error,
                  fontSize: 12,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isLoading ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _isLoading ? null : _createOrganization,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
          ),
          child: _isLoading
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                  ),
                )
              : const Text('Create'),
        ),
      ],
    );
  }
}

