# Deployment Control Guide

## Option 1: Deploy Maintenance Page (Recommended)

This temporarily replaces your app with a maintenance message:

1. **Create a simple maintenance page** (already created: `maintenance_page.html`)

2. **Deploy the maintenance page:**
   ```bash
   cd biotech-lab-app
   # Copy maintenance page to build/web
   mkdir -p build/web
   cp maintenance_page.html build/web/index.html
   
   # Deploy
   firebase deploy --only hosting
   ```

3. **When ready to restore:**
   ```bash
   # Build your app again
   flutter build web --release
   
   # Deploy
   firebase deploy --only hosting
   ```

---

## Option 2: Delete and Re-add Hosting (Yes, You Can!)

**Yes, you can delete hosting and re-add it!** Here's how:

### To Delete:
1. Go to [Firebase Console](https://console.firebase.google.com)
2. Select your project: `biotech-lab-digital-twin`
3. Go to **Hosting** in the left sidebar
4. Click on your site
5. Go to **Settings** → Scroll down → Click **Delete site**
6. Confirm deletion

**What happens:**
- ✅ Site is removed (URLs will show 404)
- ✅ You can re-add it anytime
- ❌ You'll lose deployment history
- ✅ Same URLs will work after re-adding

### To Re-add:
1. Run: `firebase init hosting`
   - Select "Use an existing project" → `biotech-lab-digital-twin`
   - Public directory: `build/web`
   - Single-page app: `Yes`
   - Set up automatic builds: `No`

2. Your `firebase.json` already has hosting config, so you might just need to deploy:
   ```bash
   flutter build web --release
   firebase deploy --only hosting
   ```

**Note:** Easier alternatives:
- Use Option 1 (maintenance page) - keeps history
- Use Option 3 (just don't deploy) - no changes needed

---

## Option 3: Just Don't Deploy (Easiest)

- **Current version stays live** until you deploy again
- Work on your fixes locally
- Test with `flutter run -d chrome` or `flutter run -d web-server`
- When ready, build and deploy:
  ```bash
  flutter build web --release
  firebase deploy --only hosting
  ```

---

## Option 4: Rollback to Previous Version

If you need to rollback:

1. Go to Firebase Console → Hosting
2. Click on your site
3. Go to **Releases** tab
4. Find the previous version
5. Click **Rollback**

---

## Quick Commands

### Deploy Maintenance Page
```bash
cd biotech-lab-app
mkdir -p build/web
cp maintenance_page.html build/web/index.html
firebase deploy --only hosting
```

### Restore App After Fixes
```bash
cd biotech-lab-app
flutter build web --release
firebase deploy --only hosting
```

### Test Locally (No Deployment)
```bash
cd biotech-lab-app
flutter run -d chrome
# or
flutter run -d web-server
```

