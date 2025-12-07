#!/usr/bin/env python3
"""
Alert Sound Tester
Tests the three alert sound types used in the Biotech Lab app.
"""

import os
import sys
import time
from pathlib import Path

try:
    from playsound import playsound
except ImportError:
    print("❌ Error: 'playsound' package not installed.")
    print("📦 Install it with: pip install playsound")
    sys.exit(1)


class AlertSoundTester:
    """Test alert sounds for the Biotech Lab app"""
    
    def __init__(self):
        self.base_path = Path(__file__).parent
        self.sounds_dir = self.base_path / "assets" / "sounds"
        
        # Define the three alert sound types
        self.sound_files = {
            "critical": "alert_critical.mp3",
            "warning": "alert_warning.mp3",
            "default": "alert_sound.mp3"
        }
    
    def check_files(self):
        """Check if all sound files exist"""
        print("🔍 Checking for sound files...\n")
        
        missing_files = []
        existing_files = []
        
        for alert_type, filename in self.sound_files.items():
            file_path = self.sounds_dir / filename
            if file_path.exists():
                file_size = file_path.stat().st_size / 1024  # Size in KB
                print(f"✅ {alert_type.upper():8} - {filename} ({file_size:.1f} KB)")
                existing_files.append((alert_type, file_path))
            else:
                print(f"❌ {alert_type.upper():8} - {filename} (NOT FOUND)")
                missing_files.append((alert_type, filename))
        
        print()
        return existing_files, missing_files
    
    def play_sound(self, file_path, alert_type):
        """Play a sound file"""
        try:
            print(f"🔊 Playing {alert_type.upper()} alert sound...")
            print(f"   File: {file_path.name}")
            print("   (Press Ctrl+C to stop early)\n")
            
            playsound(str(file_path), block=True)
            
            print(f"✅ {alert_type.upper()} sound completed\n")
            return True
            
        except KeyboardInterrupt:
            print(f"\n⏹️  {alert_type.upper()} sound stopped by user\n")
            return False
        except Exception as e:
            print(f"❌ Error playing {alert_type.upper()} sound: {e}\n")
            return False
    
    def test_all_sounds(self):
        """Test all available sound files"""
        existing_files, missing_files = self.check_files()
        
        if not existing_files:
            print("❌ No sound files found! Please add sound files to assets/sounds/")
            return
        
        if missing_files:
            print("⚠️  Warning: Some sound files are missing:")
            for alert_type, filename in missing_files:
                print(f"   - {alert_type}: {filename}")
            print()
        
        print("=" * 60)
        print("🎵 ALERT SOUND TESTER")
        print("=" * 60)
        print()
        
        # Test each sound
        for alert_type, file_path in existing_files:
            print(f"[{alert_type.upper()} ALERT TEST]")
            print("-" * 60)
            
            if not self.play_sound(file_path, alert_type):
                break
            
            # Wait between sounds (except for the last one)
            if alert_type != existing_files[-1][0]:
                print("⏳ Waiting 2 seconds before next sound...\n")
                time.sleep(2)
        
        print("=" * 60)
        print("✅ Testing complete!")
        print("=" * 60)
    
    def test_single_sound(self, alert_type):
        """Test a single alert type"""
        if alert_type not in self.sound_files:
            print(f"❌ Invalid alert type: {alert_type}")
            print(f"   Valid types: {', '.join(self.sound_files.keys())}")
            return
        
        filename = self.sound_files[alert_type]
        file_path = self.sounds_dir / filename
        
        if not file_path.exists():
            print(f"❌ Sound file not found: {file_path}")
            return
        
        print(f"[{alert_type.upper()} ALERT TEST]")
        print("-" * 60)
        self.play_sound(file_path, alert_type)
    
    def interactive_menu(self):
        """Interactive menu to select which sound to test"""
        existing_files, missing_files = self.check_files()
        
        if not existing_files:
            print("❌ No sound files found! Please add sound files to assets/sounds/")
            return
        
        while True:
            print("\n" + "=" * 60)
            print("🎵 ALERT SOUND TESTER - INTERACTIVE MENU")
            print("=" * 60)
            print()
            print("Available sounds:")
            for i, (alert_type, file_path) in enumerate(existing_files, 1):
                status = "✅" if file_path.exists() else "❌"
                print(f"  {i}. {status} {alert_type.upper()} - {file_path.name}")
            
            if missing_files:
                print("\nMissing sounds:")
                for alert_type, filename in missing_files:
                    print(f"  - {alert_type.upper()} - {filename}")
            
            print("\nOptions:")
            print("  a. Test ALL sounds")
            print("  q. Quit")
            print()
            
            choice = input("Select an option (1-3, a, or q): ").strip().lower()
            
            if choice == 'q':
                print("\n👋 Goodbye!")
                break
            elif choice == 'a':
                print()
                self.test_all_sounds()
            elif choice.isdigit():
                index = int(choice) - 1
                if 0 <= index < len(existing_files):
                    alert_type, file_path = existing_files[index]
                    print()
                    self.test_single_sound(alert_type)
                else:
                    print("❌ Invalid selection")
            else:
                print("❌ Invalid option")
            
            input("\nPress Enter to continue...")


def main():
    """Main function"""
    tester = AlertSoundTester()
    
    # Check command line arguments
    if len(sys.argv) > 1:
        alert_type = sys.argv[1].lower()
        if alert_type in ['critical', 'warning', 'default']:
            tester.test_single_sound(alert_type)
        elif alert_type == 'all':
            tester.test_all_sounds()
        else:
            print(f"❌ Invalid alert type: {alert_type}")
            print("   Usage: python test_alert_sounds.py [critical|warning|default|all]")
            print("   Or run without arguments for interactive menu")
    else:
        # Run interactive menu
        tester.interactive_menu()


if __name__ == "__main__":
    main()

