# Sonora

A modern, minimal offline music player for **Android** and **iOS** built with Flutter, featuring real-time beat-reactive visuals, song-matched dynamic theming, and beat-synced rear camera flash.

---

## Direct Android APK Download

[![Download Sonora APK](https://img.shields.io/badge/Download-APK%20v1.0.0-brightgreen?style=for-the-badge&logo=android)](https://github.com/sangamesh-k-dev/sonora/releases/latest/download/sonora-v1.0.0.apk)

- **Direct APK link:** [`sonora-v1.0.0.apk`](https://github.com/sangamesh-k-dev/sonora/releases/latest/download/sonora-v1.0.0.apk)
- **All releases:** [`github.com/sangamesh-k-dev/sonora/releases`](https://github.com/sangamesh-k-dev/sonora/releases)

> **Android install note:** After downloading the APK on your phone, tap it and allow **Install unknown apps** for your browser or file manager if prompted.

---

## Features

- **Offline Audio Engine:** Built with `just_audio`, `audio_service`, and `audio_session` for background playback, headset/media button handling, and lock-screen controls.
- **Library & Metadata:** Scans device audio via `on_audio_query` and supports importing local files via `file_picker` with embedded artwork/tag parsing (`audio_metadata_reader`) stored in SQLite (`sqflite`).
- **Playlists, Favorites & History:** Create, rename, reorder, and delete playlists, track favorites and play history, and batch-select tracks for playlist management or removal.
- **Minimal Dynamic UI:** Clean single-color dark interface with scroll-to-hide navigation bar, docked mini player, horizontal swipe track switching in Now Playing, custom accent colors, and album-art-matched dynamic playback theming.
- **Music-Reactive Visuals:** Custom Fragment Shader (`shaders/liquid_rave.frag`) and multi-band screen-edge ambient lighting driven by `PredictiveBeatEngine` and Android native FFT (`Visualizer` + `AudioRecord`).
- **Beat-Synced Back Camera Flash & Haptics:** Native Android torch control (`TorchService` + `CameraManager`) with variable strength support on Android 13+ and standard toggle fallback.

---

## Tech Stack

- **Framework:** Flutter (Dart SDK `^3.11.4`)
- **State Management:** `flutter_riverpod`
- **Audio & Storage:** `just_audio`, `audio_service`, `audio_session`, `sqflite`, `shared_preferences`
- **Media & Permissions:** `on_audio_query`, `audio_metadata_reader`, `file_picker`, `permission_handler`

---

## Build From Source

```bash
git clone https://github.com/sangamesh-k-dev/sonora.git
cd sonora
flutter pub get
flutter test
flutter build apk --release
```

To run directly on a connected Android device:

```bash
flutter run
```
