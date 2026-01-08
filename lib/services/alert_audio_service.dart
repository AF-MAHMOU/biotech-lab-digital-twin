import 'package:audioplayers/audioplayers.dart';

/// Service to play alert sounds when app is open
/// This provides in-app audio alerts instead of relying on notification sounds
class AlertAudioService {
  static final AlertAudioService _instance = AlertAudioService._internal();
  factory AlertAudioService() => _instance;
  AlertAudioService._internal();

  final AudioPlayer _audioPlayer = AudioPlayer();
  bool _isInitialized = false;
  bool _isPlaying = false;
  double _volume = 0.5; // Default volume (50% - lowered from 100%)

  /// Initialize the audio service
  Future<void> initialize() async {
    if (_isInitialized) return;
    
    try {
      // Set audio mode for playback
      await _audioPlayer.setReleaseMode(ReleaseMode.stop);
      // Set default volume to 50% (lowered from 100%)
      await _audioPlayer.setVolume(_volume);
      _isInitialized = true;
      print('✅ AlertAudioService initialized');
    } catch (e) {
      print('❌ Error initializing AlertAudioService: $e');
    }
  }

  /// Play alert sound based on severity
  /// [severity] should be 'critical' or 'warning'
  Future<void> playAlertSound(String severity) async {
    if (!_isInitialized) {
      await initialize();
    }

    // Don't play if already playing (prevent overlapping sounds)
    if (_isPlaying) {
      print('⏭️ Alert sound already playing, skipping');
      return;
    }

    try {
      _isPlaying = true;
      
      // Determine sound file based on severity
      // Try severity-specific sound first, fallback to default
      String soundFile;
      if (severity == 'critical') {
        soundFile = 'sounds/alert_critical.mp3';
      } else {
        soundFile = 'sounds/alert_warning.mp3';
      }

      print('🔊 Playing alert sound: $soundFile (severity: $severity)');

      // Ensure volume is set before playing
      await _audioPlayer.setVolume(_volume);
      
      // Play the sound - try specific sound first, then fallback to default
      try {
        await _audioPlayer.play(AssetSource(soundFile));
      } catch (e) {
        // Fallback to default alert sound if specific sound doesn't exist
        print('⚠️ Specific sound not found, using default: $e');
        soundFile = 'sounds/alert_sound.mp3';
        await _audioPlayer.play(AssetSource(soundFile));
      }
      
      // Listen for playback completion
      _audioPlayer.onPlayerComplete.listen((_) {
        _isPlaying = false;
        print('✅ Alert sound playback completed');
      });
      
      // Fallback: reset playing flag after 5 seconds if not already reset
      // This handles cases where the completion event doesn't fire
      Future.delayed(const Duration(seconds: 5), () {
        if (_isPlaying) {
          _isPlaying = false;
          print('⏱️ Alert sound timeout - resetting playing flag');
        }
      });
      
    } catch (e) {
      print('❌ Error playing alert sound: $e');
      print('⚠️ Make sure sound files exist in assets/sounds/ directory');
      _isPlaying = false;
      
      // Fallback: try with default sound if custom sound fails
      try {
        print('🔄 Trying fallback sound...');
        await _audioPlayer.play(AssetSource('sounds/alert_default.mp3'));
        _audioPlayer.onPlayerComplete.listen((_) {
          _isPlaying = false;
        });
      } catch (e2) {
        print('❌ Error playing fallback sound: $e2');
        print('⚠️ No alert sound files found. Please add sound files to assets/sounds/');
        _isPlaying = false;
      }
    }
  }

  /// Play critical alert sound
  Future<void> playCriticalAlert() async {
    await playAlertSound('critical');
  }

  /// Play warning alert sound
  Future<void> playWarningAlert() async {
    await playAlertSound('warning');
  }

  /// Stop any currently playing sound
  Future<void> stop() async {
    try {
      await _audioPlayer.stop();
      _isPlaying = false;
    } catch (e) {
      print('❌ Error stopping alert sound: $e');
    }
  }

  /// Dispose resources
  void dispose() {
    _audioPlayer.dispose();
    _isInitialized = false;
  }
}

