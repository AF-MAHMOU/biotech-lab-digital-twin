#!/usr/bin/env python3
"""
Build and Upload APK to Google Drive

This script:
1. Builds the Flutter app APK
2. Uploads it to a specified Google Drive folder

Requirements:
- pip install google-api-python-client google-auth-httplib2 google-auth-oauthlib
- Set up Google Drive API credentials (see setup instructions below)
"""

import os
import sys
import subprocess
import json
from datetime import datetime
from pathlib import Path

try:
    from google.oauth2.credentials import Credentials
    from google_auth_oauthlib.flow import InstalledAppFlow
    from google.auth.transport.requests import Request
    from googleapiclient.discovery import build
    from googleapiclient.http import MediaFileUpload
    from googleapiclient.errors import HttpError
except ImportError:
    print("❌ Missing required packages. Install with:")
    print("   pip install google-api-python-client google-auth-httplib2 google-auth-oauthlib")
    sys.exit(1)

# Google Drive API scopes
SCOPES = ['https://www.googleapis.com/auth/drive.file']

# Configuration
DRIVE_FOLDER_ID = '1JSYnL-1m2HcHkI2EJpsUfRLT_zKvz1NS'  # Target folder ID
CREDENTIALS_FILE = 'credentials.json'  # OAuth credentials file
TOKEN_FILE = 'token.json'  # Saved token file
APK_OUTPUT_PATH = 'build/app/outputs/flutter-apk/app-release.apk'


def get_credentials():
    """Get valid user credentials from storage or OAuth flow."""
    creds = None
    
    # Load existing token
    if os.path.exists(TOKEN_FILE):
        with open(TOKEN_FILE, 'r') as token:
            creds = Credentials.from_authorized_user_info(json.load(token), SCOPES)
    
    # If there are no (valid) credentials available, let the user log in
    if not creds or not creds.valid:
        if creds and creds.expired and creds.refresh_token:
            creds.refresh(Request())
        else:
            if not os.path.exists(CREDENTIALS_FILE):
                print(f"❌ {CREDENTIALS_FILE} not found!")
                print("\n📋 Setup Instructions:")
                print("1. Go to https://console.cloud.google.com/")
                print("2. Create a new project or select existing one")
                print("3. Enable Google Drive API")
                print("4. Create OAuth 2.0 credentials (Desktop app)")
                print("5. Download credentials and save as 'credentials.json' in this directory")
                sys.exit(1)
            
            flow = InstalledAppFlow.from_client_secrets_file(CREDENTIALS_FILE, SCOPES)
            creds = flow.run_local_server(port=0)
        
        # Save credentials for next run
        with open(TOKEN_FILE, 'w') as token:
            token.write(creds.to_json())
    
    return creds


def build_apk():
    """Build the Flutter APK."""
    print("🔨 Building Flutter APK...")
    print("-" * 50)
    
    try:
        # Run flutter build
        result = subprocess.run(
            ['flutter', 'build', 'apk', '--release'],
            cwd=os.getcwd(),
            check=True,
            capture_output=True,
            text=True
        )
        
        print(result.stdout)
        
        # Check if APK exists
        if os.path.exists(APK_OUTPUT_PATH):
            apk_size = os.path.getsize(APK_OUTPUT_PATH) / (1024 * 1024)  # MB
            print(f"\n✅ APK built successfully!")
            print(f"   Location: {APK_OUTPUT_PATH}")
            print(f"   Size: {apk_size:.2f} MB")
            return True
        else:
            print(f"❌ APK not found at {APK_OUTPUT_PATH}")
            return False
            
    except subprocess.CalledProcessError as e:
        print(f"❌ Build failed!")
        print(e.stderr)
        return False
    except FileNotFoundError:
        print("❌ Flutter not found. Make sure Flutter is installed and in PATH.")
        return False


def upload_to_drive(creds, file_path, folder_id):
    """Upload file to Google Drive folder."""
    print("\n📤 Uploading to Google Drive...")
    print("-" * 50)
    
    try:
        service = build('drive', 'v3', credentials=creds)
        
        # Get file info
        file_name = os.path.basename(file_path)
        file_size = os.path.getsize(file_path)
        
        # Create timestamped filename
        timestamp = datetime.now().strftime("%Y%m%d_%H%M%S")
        name_without_ext = os.path.splitext(file_name)[0]
        ext = os.path.splitext(file_name)[1]
        new_file_name = f"{name_without_ext}_{timestamp}{ext}"
        
        print(f"   File: {new_file_name}")
        print(f"   Size: {file_size / (1024 * 1024):.2f} MB")
        print(f"   Folder ID: {folder_id}")
        
        # File metadata
        file_metadata = {
            'name': new_file_name,
            'parents': [folder_id]
        }
        
        # Upload file
        media = MediaFileUpload(file_path, mimetype='application/vnd.android.package-archive', resumable=True)
        
        print("   Uploading...", end='', flush=True)
        file = service.files().create(
            body=file_metadata,
            media_body=media,
            fields='id, name, webViewLink, size'
        ).execute()
        
        print(" ✅")
        print(f"\n✅ Upload successful!")
        print(f"   File ID: {file.get('id')}")
        print(f"   Name: {file.get('name')}")
        print(f"   Link: {file.get('webViewLink')}")
        
        return file
        
    except HttpError as error:
        print(f"❌ Upload failed: {error}")
        return None
    except Exception as e:
        print(f"❌ Error: {e}")
        return None


def main():
    """Main function."""
    print("=" * 50)
    print("🚀 Flutter APK Builder & Google Drive Uploader")
    print("=" * 50)
    print()
    
    # Change to script directory
    script_dir = Path(__file__).parent.absolute()
    os.chdir(script_dir)
    
    # Step 1: Build APK
    if not build_apk():
        print("\n❌ Build failed. Aborting upload.")
        sys.exit(1)
    
    apk_path = os.path.join(os.getcwd(), APK_OUTPUT_PATH)
    
    # Step 2: Get credentials
    print("\n🔐 Authenticating with Google Drive...")
    try:
        creds = get_credentials()
    except Exception as e:
        print(f"❌ Authentication failed: {e}")
        sys.exit(1)
    
    # Step 3: Upload to Drive
    result = upload_to_drive(creds, apk_path, DRIVE_FOLDER_ID)
    
    if result:
        print("\n" + "=" * 50)
        print("✅ All done! APK uploaded successfully.")
        print("=" * 50)
    else:
        print("\n❌ Upload failed.")
        sys.exit(1)


if __name__ == '__main__':
    main()

