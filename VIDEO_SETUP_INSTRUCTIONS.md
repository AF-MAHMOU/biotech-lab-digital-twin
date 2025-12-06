# 📹 Tutorial Video Setup Instructions

## Video File Location

Place your tutorial video file in the following location:

```
biotech-lab-app/assets/videos/tutorial.mp4
```

## Steps to Add Your Video

1. **Create the videos folder** (if it doesn't exist):
   ```bash
   mkdir -p assets/videos
   ```

2. **Copy your video file**:
   - If you have `Biotech Digital Twin.mp4` in the root folder, copy it:
     ```bash
     cp "Biotech Digital Twin.mp4" assets/videos/tutorial.mp4
     ```
   - Or manually copy the file to `assets/videos/tutorial.mp4`

3. **Verify the file exists**:
   - Check that `assets/videos/tutorial.mp4` exists
   - The file should be your tutorial video (MP4 format)

4. **Run the app**:
   ```bash
   flutter pub get
   flutter run
   ```

## Video Requirements

- **Format**: MP4 (H.264 codec recommended)
- **Aspect Ratio**: 9:16 (vertical/portrait) for mobile
- **Resolution**: 1080x1920 or similar
- **File Size**: Keep it reasonable (< 50MB recommended)
- **Duration**: 80-90 seconds (as per your script)

## How It Works

1. **First Launch**: Video overlay appears on login screen
2. **Skip Button**: Top-right corner - user can skip anytime
3. **Auto-Play**: Video starts automatically
4. **Auto-Close**: Video closes when finished
5. **Remember**: Once skipped or completed, won't show again (stored in SharedPreferences)

## Testing

To test the video overlay again after seeing it once:

1. **Clear app data** (Android):
   ```bash
   adb shell pm clear com.example.biotech_lab_app
   ```

2. **Or reset SharedPreferences**:
   - Uninstall and reinstall the app
   - Or clear app data from device settings

## Troubleshooting

### Video Not Showing
- Check file path: `assets/videos/tutorial.mp4`
- Verify file exists in the correct location
- Run `flutter clean` and `flutter pub get`
- Check console for error messages

### Video Not Playing
- Ensure video format is MP4 (H.264)
- Check video file isn't corrupted
- Try a different video file to test

### Skip Button Not Working
- Check console for errors
- Verify SharedPreferences is working
- Check if video overlay widget is properly initialized

## Customization

To change the video path, edit:
- `lib/ui/screens/auth/login_screen.dart` - line with `videoPath: 'assets/videos/tutorial.mp4'`

To change skip button style, edit:
- `lib/ui/widgets/tutorial_video_overlay.dart` - `_onSkipPressed` method and button styling

