# Mistake Bank

An error-driven revision app for students. Log the mistakes you make, tag **why** you made them, and re-attempt them on a spaced-repetition schedule until they're mastered. Works fully offline and syncs with the backend when you're back online.

CI6330 Mobile Application Development – Coursework 2 (Education & Learning).

## Repository structure
| Folder | Contents |
|---|---|
| `app/` | Flutter mobile app (Dart, Provider, MVVM + Repository, sqflite offline store) |
| `api/` | Node.js + Express REST API with MongoDB (Mongoose) and JWT auth |

## Running locally

### API
```bash
cd api
cp .env.example .env     # then edit values
npm install
npm run dev              # http://localhost:3000/api/v1/health
```
Requires MongoDB running locally (or a MongoDB Atlas URI in `.env`).

### API tests
```bash
cd api
npm test
```
Integration tests (Node.js built-in test runner) covering auth, subjects, topics, mistakes, reviews and sync. They run against a separate database, `mistake_bank_test` by default (override with `MONGODB_TEST_URI`), which is created and dropped on every run. The tests refuse to run if the database name does not end in `_test`.

### App
```bash
cd app
flutter pub get
flutter run
```
On the Android emulator the API is reachable at `http://10.0.2.2:3000`.

The API address is set at build time from a file in `app/config/`:

| File | Used for |
|---|---|
| `emulator.json` | Android emulator, local API (`10.0.2.2`) |
| `phone.json` | Physical phone on the same Wi-Fi, local API. Copy `phone.example.json` and put in your PC's IP; it is not committed |
| `prod.json` | The deployed API on Render |

```bash
flutter run --dart-define-from-file=config/emulator.json
```

## Deployment

### API
The API is hosted on **Render** as a web service and uses **MongoDB Atlas** as its database. The service is defined in [`render.yaml`](render.yaml), which keeps the build settings in the repository with the code. Render redeploys it on every push to `main`, so `main` only receives tested releases. Secrets (the database connection string and the JWT secret) are kept in Render's environment settings, not in the repository.

Health check: `https://mistake-bank-api.onrender.com/api/v1/health`

Render's free plan stops the service when it is idle, so the first request afterwards can take up to a minute. The app allows for this with longer network timeouts, a wake-up request when the login screen opens, and a "server is waking up" message during a slow login. Sync simply retries later.

### Release APK
```bash
cd app
flutter build apk --release --dart-define-from-file=config/prod.json
```
The APK is written to `app/build/app/outputs/flutter-apk/app-release.apk`.
