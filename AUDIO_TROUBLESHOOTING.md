# 🔊 Audio Troubleshooting Guide

## Issue: No Audio in Tutorial Video

### Quick Checks

1. **Device Volume**
   - Check your device's volume buttons
   - Make sure device is NOT in silent/Do Not Disturb mode
   - Try increasing volume while video is playing

2. **Video File**
   - Verify the video file has an audio track
   - Check file size - videos with audio are usually larger
   - Try playing the video in another player (VLC, Windows Media Player) to confirm it has audio

3. **App Permissions**
   - Check if app has audio permissions (should be automatic on Android)

### Debug Information

When you run the app, check the console/logs for these messages:

```
🎬 Video initialized:
   Duration: [should show duration]
   Volume: [should show 1.0]
🔊 Volume set to: 1.0
▶️ Video playing - Is playing: true
🔊 Current volume after play: 1.0
```

If you see:
- `Volume: 0.0` → Volume is muted
- `Duration: 0:00:00.000000` → Video file might be corrupted
- No audio messages → Video might not have audio track

### Solutions

#### Solution 1: Check Video File Has Audio
1. Open `assets/videos/tutorial.mp4` in VLC or another video player
2. Check if audio plays
3. If no audio, the video file doesn't have an audio track - you'll need to re-export with audio

#### Solution 2: Device Settings
1. Check device is NOT in silent mode
2. Check Do Not Disturb is OFF
3. Increase device volume to maximum
4. Try playing another video/audio on device to confirm speakers work

#### Solution 3: Re-export Video with Audio
If the video file doesn't have audio:
1. Open your video in a video editor
2. Ensure audio track is included
3. Export as MP4 with audio codec (AAC recommended)
4. Replace `assets/videos/tutorial.mp4`

#### Solution 4: Test with Sample Video
1. Download a sample video with audio (e.g., from internet)
2. Replace `tutorial.mp4` temporarily
3. If audio works, the issue is with your video file
4. If still no audio, it's a device/app issue

### Volume Indicator

The video player now shows a volume indicator at the bottom:
- Shows "Volume: 100%" when volume is set correctly
- If it shows "Volume: 0%", the video player volume is muted

### Console Debugging

Run the app and watch the console. You should see:
```
🎬 Video initialized:
   Duration: 0:01:30.000000  ← Should show video length
   Volume: 1.0                ← Should be 1.0 (100%)
🔊 Volume set to: 1.0
▶️ Video playing - Is playing: true
```

If duration is `0:00:00.000000`, the video file might be corrupted or not loading properly.

### Common Issues

1. **Video has no audio track**
   - Solution: Re-export video with audio included

2. **Device in silent mode**
   - Solution: Turn off silent/Do Not Disturb mode

3. **Video file corrupted**
   - Solution: Re-export or re-download video file

4. **Android audio focus issue**
   - Solution: Close other apps playing audio, restart app

### Testing Steps

1. **Hot restart** the app (press `R` in terminal)
2. **Watch console** for audio debug messages
3. **Check volume indicator** on video player (should show 100%)
4. **Try increasing device volume** while video plays
5. **Test with another video** to isolate the issue

### Next Steps

If audio still doesn't work after checking all above:
1. Share the console output (the debug messages)
2. Confirm if video plays in other players with audio
3. Check device volume settings
4. Try on a different device if possible

