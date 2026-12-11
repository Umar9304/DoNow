<div align="center">

<img src="assets/splash.png" alt="DoNow logo" width="120" />

# DoNow

**AI-powered anti-procrastination app**

Turn a goal and a deadline into a day-by-day plan, then actually follow it, with focus sessions that notice when you drift off to other apps.

![Flutter](https://img.shields.io/badge/Flutter-3.x-02569B?logo=flutter)
![Dart](https://img.shields.io/badge/Dart-3.8-0175C2?logo=dart)
![Firebase](https://img.shields.io/badge/Firebase-Auth%20%7C%20Firestore%20%7C%20FCM-FFCA28?logo=firebase)
![Gemini](https://img.shields.io/badge/AI-Google%20Gemini-8E75B2?logo=googlegemini)
![Platform](https://img.shields.io/badge/platform-Android-3DDC84?logo=android)

</div>

---

## Why DoNow?

Procrastination is rarely about not knowing *what* to do. Usually you don't know *where to start*, and the phone is always there. DoNow works on both:

1. **Plan:** describe a task and a deadline, and Gemini breaks it into scheduled, bite-sized sessions.
2. **Focus:** start a session. DoNow watches for distracting apps and pulls you back.
3. **Reflect:** every session gets a focus score. The dashboard shows streaks, weekly totals and the hours of the day you focus best.

## Features

| | Feature | Description |
|---|---|---|
| 🤖 | **AI Mode** | Enter a task, deadline, daily hours and a start time. Google Gemini generates a day-by-day study/work plan that is saved to Firestore. |
| ✍️ | **Custom Mode** | Create your own tasks. DoNow suggests the best start time from your past sessions (the hour with the highest average focus score and least distraction). |
| ⏱️ | **Focus Timer** | Distraction-aware sessions. If the app is killed, the session is persisted and restored where it left off. |
| 🚫 | **Distraction detection** | An Android Accessibility Service notices when you switch to another app mid-session and shows a full-screen "Get back to work" overlay. |
| 🔔 | **Smart reminders** | Scheduled local notifications plus Firebase Cloud Messaging. Tapping a notification opens the right task. |
| 📊 | **Dashboard** | Focus score, weekly minutes, current and best streaks, and a focus-by-hour breakdown. |
| 🏁 | **Completion screen** | Per-session stats: actual time, focused time, distracted time and score. |
| 🔐 | **Auth** | Email/password sign-up and login with Firebase Authentication. |

## Tech stack

- **Framework:** Flutter (Dart 3.8)
- **AI:** [`google_generative_ai`](https://pub.dev/packages/google_generative_ai) (Gemini)
- **Backend:** Firebase Auth, Cloud Firestore, Firebase Cloud Messaging
- **Notifications:** `flutter_local_notifications`, `timezone`
- **Native (Android/Kotlin):** `DoNowAccessibilityService` (foreground-app detection), `OverlayService` (full-screen block overlay)
- **Other:** `flutter_dotenv`, `shared_preferences`, `permission_handler`, `video_player`

## Project structure

```
lib/
├── main.dart                  # App entry: Firebase, .env, notifications
├── splash.dart                # Intro video / splash
├── login.dart, signup.dart    # Authentication screens
├── home.dart                  # Home and mode selection
├── dashboard.dart             # Stats, streaks, focus-by-hour
├── focus_timer_page.dart      # Focus session timer
├── completion.dart            # Session results screen
├── permission_setup_page.dart # Guides the user through Android permissions
├── gemini_service.dart        # Gemini prompt + plan parsing
├── app_theme.dart
├── modes/                     # ai_mode, custom_mode, task, ai_task, focus_session
├── services/                  # firestore, notification, distraction, session_persistence
└── utils/
android/app/src/main/kotlin/com/donow/app/
├── MainActivity.kt
├── DoNowAccessibilityService.kt
└── OverlayService.kt
```

## Getting started

### Prerequisites

- [Flutter SDK](https://docs.flutter.dev/get-started/install) (Dart ≥ 3.8.1)
- Android Studio / an Android device or emulator
- A [Firebase](https://console.firebase.google.com/) project
- A [Gemini API key](https://aistudio.google.com/app/apikey)

### 1. Clone

```bash
git clone https://github.com/Umar9304/DoNow.git
cd DoNow
flutter pub get
```

### 2. Add your Gemini key

```bash
cp .env.example .env
```

Then edit `.env`:

```
GEMINI_API_KEY=your_gemini_api_key_here
```

### 3. Connect Firebase

1. Create a Firebase project and add an **Android app** with package name `com.donow.app`.
2. Download `google-services.json` and place it at `android/app/google-services.json`.
3. Enable **Authentication → Email/Password** and **Cloud Firestore**.

### 4. Run

```bash
flutter run
```

On first launch, grant the permissions DoNow asks for. Distraction detection needs **Notifications**, **Display over other apps** and the **DoNow Accessibility Service**.

### Release build (optional)

Create `android/key.properties` pointing to your own keystore:

```properties
storePassword=...
keyPassword=...
keyAlias=...
storeFile=/absolute/path/to/your-keystore.jks
```

```bash
flutter build apk --release
```

## 🔒 Secrets

These files are git-ignored and must **never** be committed:

| File | Purpose |
|---|---|
| `.env` | Gemini API key |
| `android/app/google-services.json` | Firebase Android config |
| `ios/Runner/GoogleService-Info.plist` | Firebase iOS config |
| `android/key.properties`, `*.jks` | Release signing |

## Privacy

DoNow's accessibility service only listens for **window-state changes** to learn which app is in the foreground during an active focus session. It does **not** read screen content (`canRetrieveWindowContent="false"`).

## Roadmap

- [ ] iOS support for distraction detection (Screen Time API)
- [ ] App allow-list / block-list per session
- [ ] Pomodoro presets
- [ ] Home-screen widgets

## Contributing

Issues and pull requests are welcome. For larger changes, please open an issue first to discuss what you'd like to change.

## Author

**Umar Rehan Khan** · [@Umar9304](https://github.com/Umar9304)

If DoNow helps you stop procrastinating, consider giving it a ⭐
