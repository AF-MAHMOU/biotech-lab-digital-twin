import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';

class ImageService {
  static final ImageService _instance = ImageService._internal();
  factory ImageService() => _instance;
  ImageService._internal();

  final ImagePicker _picker = ImagePicker();
  
  // Cloudinary configuration - FREE TIER
  static const String _cloudName = 'dmnobzmu5'; // You'll get this from Cloudinary
  static const String _uploadPreset = 'device_images'; // You'll create this
  static const String _cloudinaryUrl = 'https://api.cloudinary.com/v1_1/$_cloudName/image/upload';

  /// Upload device image to Cloudinary (FREE)
  /// Returns the download URL that everyone can access
  /// Accepts XFile which works on all platforms (mobile, web, desktop)
  Future<String?> uploadDeviceImage(String deviceId, XFile imageFile) async {
    try {
      print('🔄 ImageService: Uploading image to Cloudinary for device $deviceId');
      
      // Create a unique filename
      final fileName = 'device_${deviceId}_${DateTime.now().millisecondsSinceEpoch}';
      
      // Read file as bytes (works on all platforms)
      final bytes = await imageFile.readAsBytes();
      
      // Prepare the multipart request
      final request = http.MultipartRequest('POST', Uri.parse(_cloudinaryUrl));
      
      // Add the image file using bytes (works on web and mobile)
      request.files.add(http.MultipartFile.fromBytes(
        'file',
        bytes,
        filename: fileName,
      ));
      
      // Add upload preset (this makes it public)
      request.fields['upload_preset'] = _uploadPreset;
      
      // Add public ID for unique naming
      request.fields['public_id'] = fileName;
      
      // Add folder organization
      request.fields['folder'] = 'biotech-lab/device-images';
      
      // Add tags for organization
      request.fields['tags'] = 'device,biotech,lab,$deviceId';
      
      // Send the request
      final response = await request.send();
      
      if (response.statusCode == 200) {
        final responseData = await response.stream.bytesToString();
        final jsonData = json.decode(responseData);
        
        final imageUrl = jsonData['secure_url'] as String?;
        
        if (imageUrl != null) {
          print('✅ ImageService: Image uploaded successfully: $imageUrl');
          return imageUrl;
        } else {
          throw Exception('No URL returned from Cloudinary');
        }
      } else {
        final errorData = await response.stream.bytesToString();
        throw Exception('Upload failed: ${response.statusCode} - $errorData');
      }
      
    } catch (e) {
      print('❌ ImageService: Failed to upload image: $e');
      
      // Provide helpful error messages
      if (e.toString().contains('SocketException') || e.toString().contains('network')) {
        throw Exception('Network error. Please check your internet connection.');
      } else if (e.toString().contains('404')) {
        throw Exception('Cloudinary configuration error. Please check your cloud name and upload preset.');
      } else {
        throw Exception('Upload failed: ${e.toString()}');
      }
    }
  }

  /// Fallback method: Convert image to base64 for local storage
  /// Accepts XFile which works on all platforms
  Future<String?> uploadImageAsBase64(String deviceId, XFile imageFile) async {
    try {
      print('🔄 ImageService: Converting image to base64 for device $deviceId');
      
      // Read file as bytes (works on all platforms)
      final bytes = await imageFile.readAsBytes();
      
      // Convert to base64
      final base64String = base64Encode(bytes);
      
      // Create a data URL
      final dataUrl = 'data:image/jpeg;base64,$base64String';
      
      print('✅ ImageService: Image converted to base64 successfully');
      return dataUrl;
      
    } catch (e) {
      print('❌ ImageService: Failed to convert image to base64: $e');
      return null;
    }
  }

  /// Pick image from camera
  /// Returns XFile which works on all platforms
  Future<XFile?> pickImageFromCamera() async {
    try {
      final XFile? image = await _picker.pickImage(
        source: ImageSource.camera,
        imageQuality: 80, // Compress to 80% quality
        maxWidth: 1024,   // Max width 1024px
        maxHeight: 1024,  // Max height 1024px
      );
      
      return image;
    } catch (e) {
      print('❌ ImageService: Failed to pick image from camera: $e');
      return null;
    }
  }

  /// Pick image from gallery
  /// Returns XFile which works on all platforms
  Future<XFile?> pickImageFromGallery() async {
    try {
      final XFile? image = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 80, // Compress to 80% quality
        maxWidth: 1024,   // Max width 1024px
        maxHeight: 1024,  // Max height 1024px
      );
      
      return image;
    } catch (e) {
      print('❌ ImageService: Failed to pick image from gallery: $e');
      return null;
    }
  }

  /// Delete device image from Cloudinary
  Future<bool> deleteDeviceImage(String imageUrl) async {
    try {
      print('🔄 ImageService: Deleting image from Cloudinary: $imageUrl');
      
      // Extract public ID from URL
      // Cloudinary URLs look like: https://res.cloudinary.com/cloudname/image/upload/v1234567890/folder/filename.jpg
      final uri = Uri.parse(imageUrl);
      final pathSegments = uri.pathSegments;
      
      if (pathSegments.length >= 3 && pathSegments[0] == 'image' && pathSegments[1] == 'upload') {
        // Find the public ID (everything after 'upload/')
        final uploadIndex = pathSegments.indexOf('upload');
        if (uploadIndex != -1 && uploadIndex + 1 < pathSegments.length) {
          final publicIdParts = pathSegments.sublist(uploadIndex + 1);
          final publicId = publicIdParts.join('/').replaceAll(RegExp(r'\.[^.]*$'), ''); // Remove file extension
          
          // Delete from Cloudinary
          final deleteUrl = 'https://api.cloudinary.com/v1_1/$_cloudName/image/destroy';
          final response = await http.post(
            Uri.parse(deleteUrl),
            body: {
              'public_id': publicId,
              'upload_preset': _uploadPreset,
            },
          );
          
          if (response.statusCode == 200) {
            print('✅ ImageService: Image deleted successfully');
            return true;
          } else {
            print('❌ ImageService: Failed to delete image: ${response.statusCode}');
            return false;
          }
        }
      }
      
      print('❌ ImageService: Could not extract public ID from URL');
      return false;
      
    } catch (e) {
      print('❌ ImageService: Failed to delete image: $e');
      return false;
    }
  }

  /// Get a placeholder image URL for devices without images
  String getPlaceholderImageUrl(String deviceType) {
    // Using Cloudinary's built-in placeholder service
    switch (deviceType.toLowerCase()) {
      case 'freezer':
        return 'https://res.cloudinary.com/$_cloudName/image/upload/w_400,h_300,c_fill,g_auto,f_auto/sample.jpg';
      case 'incubator':
        return 'https://res.cloudinary.com/$_cloudName/image/upload/w_400,h_300,c_fill,g_auto,f_auto/sample.jpg';
      case 'centrifuge':
        return 'https://res.cloudinary.com/$_cloudName/image/upload/w_400,h_300,c_fill,g_auto,f_auto/sample.jpg';
      case 'microscope':
        return 'https://res.cloudinary.com/$_cloudName/image/upload/w_400,h_300,c_fill,g_auto,f_auto/sample.jpg';
      default:
        return 'https://res.cloudinary.com/$_cloudName/image/upload/w_400,h_300,c_fill,g_auto,f_auto/sample.jpg';
    }
  }

  /// Check if an image URL is valid
  bool isValidImageUrl(String? url) {
    if (url == null || url.isEmpty) return false;
    
    // Check if it's a Cloudinary URL, base64 data URL, or other valid HTTP/HTTPS URL
    return url.startsWith('https://res.cloudinary.com/') ||
           url.startsWith('data:image/') ||
           url.startsWith('https://') ||
           url.startsWith('http://');
  }

  /// Get optimized image URL with size parameters
  String getOptimizedImageUrl(String imageUrl, {int width = 400, int height = 300}) {
    if (!isValidImageUrl(imageUrl)) return imageUrl;
    
    // For Cloudinary URLs, we can add transformation parameters
    if (imageUrl.contains('res.cloudinary.com')) {
      // Insert transformation parameters before the filename
      final parts = imageUrl.split('/');
      final filenameIndex = parts.indexWhere((part) => part.contains('.'));
      
      if (filenameIndex != -1) {
        final filename = parts[filenameIndex];
        parts[filenameIndex] = 'w_$width,h_$height,c_fill,g_auto,f_auto/$filename';
        return parts.join('/');
      }
    }
    
    // For base64 or other URLs, return as-is
    return imageUrl;
  }
}
