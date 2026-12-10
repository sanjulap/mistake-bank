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
