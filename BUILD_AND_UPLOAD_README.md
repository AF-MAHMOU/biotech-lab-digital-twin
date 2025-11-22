# Build and Upload APK to Google Drive

This script automatically builds your Flutter app and uploads the APK to Google Drive.

## Setup Instructions

### 1. Install Python Dependencies

```bash
pip install -r build_and_upload_requirements.txt
```

Or install individually:
```bash
pip install google-api-python-client google-auth-httplib2 google-auth-oauthlib
```

### 2. Set Up Google Drive API Credentials

1. **Go to Google Cloud Console**
   - Visit: https://console.cloud.google.com/

2. **Create or Select a Project**
   - Create a new project or select an existing one

3. **Enable Google Drive API**
   - Go to "APIs & Services" > "Library"
   - Search for "Google Drive API"
   - Click "Enable"

4. **Create OAuth 2.0 Credentials**
   - Go to "APIs & Services" > "Credentials"
   - Click "Create Credentials" > "OAuth client ID"
   - If prompted, configure the OAuth consent screen first:
     - User Type: External (or Internal if using Google Workspace)
     - App name: "Biotech Lab APK Builder"
     - Add your email as a test user
   - Application type: **Desktop app**
   - Name: "APK Builder Client"
   - Click "Create"

5. **Download Credentials**
   - Click the download icon next to your newly created OAuth client
   - Save the JSON file as `credentials.json` in the `biotech-lab-app` directory

### 3. Run the Script

```bash
cd biotech-lab-app
python build_and_upload.py
```

**First Run:**
- A browser window will open asking you to sign in with Google
- Grant permissions to access Google Drive
- The script will save your credentials to `token.json` for future runs

**Subsequent Runs:**
- The script will use saved credentials (no browser needed)

## What the Script Does

1. ✅ Builds the Flutter APK (`flutter build apk --release`)
2. ✅ Creates a timestamped filename (e.g., `app-release_20250116_143022.apk`)
3. ✅ Uploads to the specified Google Drive folder
4. ✅ Provides a shareable link to the uploaded file

## Configuration

You can modify these variables in `build_and_upload.py`:

- `DRIVE_FOLDER_ID`: The Google Drive folder ID (default: `1JSYnL-1m2HcHkI2EJpsUfRLT_zKvz1NS`)
- `APK_OUTPUT_PATH`: Path to the built APK (default: `build/app/outputs/flutter-apk/app-release.apk`)

## Troubleshooting

### "credentials.json not found"
- Make sure you downloaded the OAuth credentials from Google Cloud Console
- Save it as `credentials.json` in the same directory as the script

### "Flutter not found"
- Make sure Flutter is installed and added to your PATH
- Verify with: `flutter --version`

### "Permission denied" errors
- Make sure the OAuth client has access to Google Drive API
- Check that you granted the necessary permissions during first run

### Upload fails
- Verify the folder ID is correct and you have write access
- Check your internet connection
- Ensure the APK file exists after build

## Security Note

- `credentials.json` contains sensitive OAuth client secrets
- `token.json` contains your access tokens
- **DO NOT commit these files to Git!**
- Add them to `.gitignore`:
  ```
  credentials.json
  token.json
  ```

