# AI Photo Ultra — Phase 1

Flutter Android app scaffold with:
- Premium dark UI
- Gallery image picker
- Offline resize + sharpening
- 2x / 4x / 8x output selection (output dimensions capped at 4096px per side)
- JPG export and Android share sheet
- GitHub Actions release APK build

## Important limitation
Phase 1 offline enhancement is conventional image processing, not generative AI. Upscaling interpolates pixels and sharpening increases edge contrast; it cannot reliably reconstruct missing facial or texture details. The Cloud AI card is a placeholder for Phase 2.

## Build on GitHub (no Android Studio required)
1. Create a new GitHub repository named `ai-photo-ultra`.
2. Upload all files and folders from this project, including hidden `.github`.
3. Open the repository's **Actions** tab.
4. Select **Build AI Photo Ultra APK**.
5. Press **Run workflow** (or push to `main`).
6. Open the completed workflow run and download `ai-photo-ultra-release-apk` under **Artifacts**.
7. Extract the ZIP to get `app-release.apk`.

## Local build
Install Flutter SDK and Android SDK, then run:
```bash
flutter pub get
flutter create --platforms=android --org com.aiphotoultra --project-name ai_photo_ultra /tmp/ai_photo_ultra_bootstrap
cp -R /tmp/ai_photo_ultra_bootstrap/android ./android
flutter build apk --release
```

## Next phase
Add a secure FastAPI backend and connect Real-ESRGAN / face restoration. Do not put provider API keys inside the Android APK.
