import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../core/constants/app_colors.dart';
import '../../services/cloudinary_image_service.dart';

class DeviceImageWidget extends StatelessWidget {
  final String? imageUrl;
  final String deviceType;
  final double width;
  final double height;
  final BoxFit fit;
  final BorderRadius? borderRadius;
  final bool showPlaceholder;
  final Widget? placeholder;
  final Widget? errorWidget;

  const DeviceImageWidget({
    super.key,
    this.imageUrl,
    required this.deviceType,
    this.width = 120,
    this.height = 120,
    this.fit = BoxFit.cover,
    this.borderRadius,
    this.showPlaceholder = true,
    this.placeholder,
    this.errorWidget,
  });

  @override
  Widget build(BuildContext context) {
    final imageService = ImageService();
    final effectiveBorderRadius = borderRadius ?? BorderRadius.circular(16);
    
    // If no image URL, show placeholder
    if (imageUrl == null || imageUrl!.isEmpty) {
      return _buildPlaceholder(effectiveBorderRadius);
    }

    // If image URL is valid, show cached network image
    if (imageService.isValidImageUrl(imageUrl)) {
      return ClipRRect(
        borderRadius: effectiveBorderRadius,
        child: CachedNetworkImage(
          imageUrl: imageUrl!, // Use the URL directly without optimization for now
          width: width,
          height: height,
          fit: fit,
          placeholder: (context, url) => _buildLoadingPlaceholder(effectiveBorderRadius),
          errorWidget: (context, url, error) {
            // Show question mark placeholder on error
            return _buildErrorPlaceholder(effectiveBorderRadius);
          },
          memCacheWidth: width.toInt(),
          memCacheHeight: height.toInt(),
          maxWidthDiskCache: width.toInt() * 2,
          maxHeightDiskCache: height.toInt() * 2,
        ),
      );
    }

    // If invalid URL, show error placeholder
    return _buildErrorPlaceholder(effectiveBorderRadius);
  }

  Widget _buildPlaceholder(BorderRadius borderRadius) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: borderRadius,
        border: Border.all(color: AppColors.border.withOpacity(0.3)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.help_outline_rounded,
            size: width * 0.5,
            color: AppColors.textSecondary.withOpacity(0.6),
          ),
        ],
      ),
    );
  }

  Widget _buildLoadingPlaceholder(BorderRadius borderRadius) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: borderRadius,
        border: Border.all(color: AppColors.border.withOpacity(0.3)),
      ),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SizedBox(
              width: width * 0.2,
              height: width * 0.2,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Loading...',
              style: TextStyle(
                color: AppColors.textSecondary,
                fontSize: width * 0.08,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorPlaceholder(BorderRadius borderRadius) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: borderRadius,
        border: Border.all(color: AppColors.border.withOpacity(0.3)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.help_outline_rounded,
            size: width * 0.5,
            color: AppColors.textSecondary.withOpacity(0.6),
          ),
        ],
      ),
    );
  }

}

/// A specialized widget for device list cards
class DeviceCardImage extends StatelessWidget {
  final String? imageUrl;
  final String deviceType;

  const DeviceCardImage({
    super.key,
    this.imageUrl,
    required this.deviceType,
  });

  @override
  Widget build(BuildContext context) {
    return DeviceImageWidget(
      imageUrl: imageUrl,
      deviceType: deviceType,
      width: 80,
      height: 80,
      borderRadius: BorderRadius.circular(12),
    );
  }
}

/// A specialized widget for device detail screens
class DeviceDetailImage extends StatelessWidget {
  final String? imageUrl;
  final String deviceType;

  const DeviceDetailImage({
    super.key,
    this.imageUrl,
    required this.deviceType,
  });

  @override
  Widget build(BuildContext context) {
    return DeviceImageWidget(
      imageUrl: imageUrl,
      deviceType: deviceType,
      width: 120,
      height: 120,
      borderRadius: BorderRadius.circular(16),
    );
  }
}

/// A specialized widget for device configuration screens
class DeviceConfigImage extends StatelessWidget {
  final String? imageUrl;
  final String deviceType;
  final VoidCallback? onTap;

  const DeviceConfigImage({
    super.key,
    this.imageUrl,
    required this.deviceType,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: AppColors.primary.withOpacity(0.3),
            width: 2,
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: DeviceImageWidget(
            imageUrl: imageUrl,
            deviceType: deviceType,
            width: 120,
            height: 120,
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
    );
  }
}
