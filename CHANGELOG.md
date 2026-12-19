# Changelog

All notable changes to this project are listed here. Versions follow [Semantic Versioning](https://semver.org/).

## [1.0.1] – 2026-12-20
### Fixed
- Sync issues: the "Keep mine" button was not shown on conflicts. The theme's full-width button size has no width limit inside a row, so the button could not be laid out.
- The sync sheet said "Up to date" while a conflict was waiting. It now says "Needs attention".
- Wording: "1 review", "1 mistake" and "View 1 mistake" instead of plural forms.
- Mistake form: the mistake-type tiles in each row now have the same height, so they line up.

## [1.0.0] – 2026-12-15
First release of the Flutter app, with the API deployed on Render and MongoDB Atlas.

### App
- **Accounts:** register, log in and log out. The session is kept in secure storage, and an expired session sends the user back to the login screen.
- **Subjects and topics:** create, edit and delete subjects with a colour, and topics inside each subject.
- **Mistakes:** log a mistake with the question, your answer, the correct answer, a fix note, the source and why it happened (mistake type). The list can be searched and filtered, and a mistake can be marked as mastered.
- **Reviews:** a daily review session with flip cards. Each mistake moves through six Leitner boxes (1, 2, 4, 7, 15 and 30 days) based on Got it / Partly / Missed, and the last rating can be undone. Each mistake shows its review history.
- **Dashboard:** reviews due today, the daily streak, and mastery per subject.
- **Insights:** mistake types (donut chart), weakest topics, and reviews per week (stacked bar chart), for all subjects or one subject.
- **Offline first:** everything is stored in SQLite and works without a connection. Changes are queued and synced when the device is back online, including reviews.
- **Sync issues:** when the same item was changed on another device, the user compares both versions and chooses Keep mine or Use server. Changes the server rejected can be retried or discarded.
- **Hosted API:** longer timeouts, a wake-up request and a "server is waking up" message for the free hosting plan's cold starts.
- Light and dark theme following the system setting.
- App icon and release signing.

### API
- Render Blueprint (`render.yaml`) for deployment, and production request logging.

## [0.1.0] – 2026-12-10
First release of the REST API (Node.js, Express, MongoDB).

- JWT authentication: register, log in and profile.
- Subjects, topics and mistakes with validation and per-user ownership.
- Reviews with the Leitner schedule calculated on the server.
- Sync endpoints: changes since a timestamp, version checks with conflict replies, and soft deletes.
- Integration tests for every route (Node.js test runner).
