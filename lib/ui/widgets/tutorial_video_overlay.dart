import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:video_player/video_player.dart';
import '../../core/constants/app_colors.dart';

class TutorialVideoOverlay extends StatefulWidget {
  final String videoUrl;
  final VoidCallback? onSkip;
  final VoidCallback? onComplete;
  final bool forceShow; // If true, show video even if user has seen it

  const TutorialVideoOverlay({
    super.key,
    required this.videoUrl,
    this.onSkip,
    this.onComplete,
    this.forceShow = false,
  });

  @override
  State<TutorialVideoOverlay> createState() => _TutorialVideoOverlayState();
}

class _TutorialVideoOverlayState extends State<TutorialVideoOverlay> {
  VideoPlayerController? _controller;
  bool _hasSeenTutorial = false;
  bool _isLoading = true;
  bool _isCompleting = false;

  @override
  void initState() {
    super.initState();
    _checkTutorialStatus();
  }

  Future<void> _checkTutorialStatus() async {
    final prefs = await SharedPreferences.getInstance();
    final hasSeen = prefs.getBool('has_seen_tutorial') ?? false;
    
    if (mounted) {
      setState(() {
        _hasSeenTutorial = hasSeen && !widget.forceShow;
      });
      
      // Initialize video if user hasn't seen it OR if forceShow is true
      if (!_hasSeenTutorial) {
        _initializeVideo();
      } else {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _initializeVideo() async {
    try {
      final source = widget.videoUrl.trim();
      if (source.isEmpty) {
        throw Exception('Video source is empty');
      }

      if (source.startsWith('http://') || source.startsWith('https://')) {
        if (!source.toLowerCase().endsWith('.mp4')) {
          throw Exception('Only direct .mp4 URLs are supported');
        }
        _controller = VideoPlayerController.networkUrl(Uri.parse(source));
      } else if (source.toLowerCase().endsWith('.mp4')) {
        _controller = VideoPlayerController.asset(source);
      } else {
        throw Exception('Unsupported video source: $source');
      }

      await _controller!.initialize();
      await _controller!.setLooping(false);
      _controller!.addListener(_videoListener);
      await _controller!.play();
      
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    } catch (e) {
      print('❌ Error initializing tutorial video: $e');
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
        // If video fails to load, mark as seen and close
        if (!widget.forceShow) {
          await _markTutorialAsSeen();
        }
        widget.onSkip?.call();
      }
    }
  }

  void _videoListener() {
    final controller = _controller;
    if (controller == null || _isCompleting) return;

    final value = controller.value;
    if (!value.isInitialized || value.duration <= Duration.zero) return;
    if (!value.isPlaying && value.position >= value.duration) {
      _onVideoComplete();
    }
  }

  Future<void> _onVideoComplete() async {
    if (_isCompleting) return;
    _isCompleting = true;
    _controller?.removeListener(_videoListener);
    await _controller?.dispose();
    _controller = null;
    if (!widget.forceShow) {
      await _markTutorialAsSeen();
    }
    if (mounted) {
      setState(() {
        _hasSeenTutorial = true;
      });
      widget.onComplete?.call();
    }
  }

  Future<void> _onSkipPressed() async {
    if (_controller != null) {
      await _controller!.pause();
      _controller!.removeListener(_videoListener);
      await _controller!.dispose();
      _controller = null;
    }
    if (!widget.forceShow) {
      await _markTutorialAsSeen();
    }
    if (mounted) {
      setState(() {
        _hasSeenTutorial = true;
      });
      widget.onSkip?.call();
    }
  }

  Future<void> _markTutorialAsSeen() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('has_seen_tutorial', true);
  }

  @override
  void dispose() {
    _controller?.removeListener(_videoListener);
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Don't show overlay if user has already seen tutorial
    if (_hasSeenTutorial) {
      return const SizedBox.shrink();
    }

    // Show loading indicator while initializing
    if (_isLoading) {
      return Container(
        color: Colors.black87,
        child: const Center(
          child: CircularProgressIndicator(
            valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
          ),
        ),
      );
    }

    // Show video overlay
    if (_controller == null || !_controller!.value.isInitialized) {
      return const SizedBox.shrink();
    }

    return Stack(
      children: [
        // Black background - leave top-right corner (100x100) free for dark mode button
        // This allows touches to pass through to the button behind
        Stack(
          children: [
            // Cover left side
            Positioned(
              left: 0,
              top: 0,
              right: 100,
              bottom: 0,
              child: Container(color: Colors.black.withOpacity(0.95)),
            ),
            // Cover bottom part
            Positioned(
              left: 0,
              top: 100,
              right: 0,
              bottom: 0,
              child: Container(color: Colors.black.withOpacity(0.95)),
            ),
          ],
        ),
        // Video player
        Center(
          child: LayoutBuilder(
            builder: (context, constraints) {
              // Use full width, maintain aspect ratio
              final screenWidth = constraints.maxWidth;
              final screenHeight = constraints.maxHeight;
              
              double aspectRatio = _controller!.value.aspectRatio;
              
              // If screen is portrait, use portrait-friendly aspect ratio
              if (screenHeight > screenWidth) {
                // Portrait mode - use wider aspect ratio to fill more screen
                aspectRatio = screenWidth / (screenHeight * 0.8); // Fill 80% of height
              }
              
              return SizedBox(
                width: screenWidth,
                child: AspectRatio(
                  aspectRatio: aspectRatio,
                  child: VideoPlayer(_controller!),
                ),
              );
            },
          ),
        ),
        
        // Skip button overlay (moved to top-left to avoid conflict with dark mode button)
        Positioned(
          top: MediaQuery.of(context).padding.top + 16,
          left: 16,
          child: SafeArea(
            child: Material(
              color: Colors.black54,
              borderRadius: BorderRadius.circular(20),
              child: InkWell(
                onTap: _onSkipPressed,
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'Skip',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 4),
                      const Icon(
                        Icons.close,
                        color: Colors.white,
                        size: 18,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        
        // Keep controls minimal for tutorial playback
      ],
    );
  }
}

