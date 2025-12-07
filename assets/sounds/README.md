# Alert Sound Files

This directory should contain alert sound files for in-app audio alerts.

## Required File

**alert_sound.mp3** - Sound played for all alerts (critical and warning)
- This file should be copied from `android/app/src/main/res/raw/alert_sound.mp3`
- The existing alert sound from Android Studio should be copied here
- Duration: 1-3 seconds
- Format: MP3

## Optional Files (for different sounds per severity)

1. **alert_critical.mp3** - Sound played for critical alerts (if different from default)
   - Recommended: Urgent, attention-grabbing sound (e.g., alarm, beep)
   - Duration: 1-3 seconds
   - Format: MP3

2. **alert_warning.mp3** - Sound played for warning alerts (if different from default)
   - Recommended: Less urgent sound (e.g., gentle beep, chime)
   - Duration: 1-2 seconds
   - Format: MP3

## Quick Setup

Copy your existing alert sound:
```powershell
Copy-Item "android\app\src\main\res\raw\alert_sound.mp3" "assets\sounds\alert_sound.mp3"
```

## Where to Get Sound Files

- **Free sound libraries:**
  - [Freesound.org](https://freesound.org) - Search for "alert", "beep", "alarm"
  - [Zapsplat](https://www.zapsplat.com) - Free sound effects
  - [Mixkit](https://mixkit.co/free-sound-effects/) - Free sound effects

- **Create your own:**
  - Use audio editing software (Audacity, GarageBand, etc.)
  - Record or generate alert sounds
  - Export as MP3

## File Requirements

- **Format:** MP3
- **Bitrate:** 128-192 kbps (good quality, reasonable file size)
- **Sample Rate:** 44.1 kHz
- **File Size:** Keep under 500 KB each for fast loading

## Testing

After adding sound files, test them by:
1. Running the app
2. Triggering an alert (create a test alert or wait for a real one)
3. Verify the sound plays correctly

## Notes

- If sound files are missing, the app will log an error but continue working
- The audio service will gracefully handle missing files
- Sounds only play when the app is open (in-app audio, not notifications)

