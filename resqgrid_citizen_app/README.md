# ResQGrid Citizen app

Flutter app for citizen sign-in, SOS reporting, report status, local knowledge,
facilities, offline queueing, and peer relay.

## API

Default API base URL:

`https://resqgrid-api.bibekgorai2002.workers.dev/api`

Use an alternate environment with:

```powershell
flutter run --dart-define=API_BASE_URL=https://your-api.example/api
```

The Cloudflare URL currently points to the Hello World placeholder. API-driven
features require the ResQGrid Worker API and its persistent database to be
deployed first. The app can use mobile data; it does not need to share Wi-Fi
with a development computer once the API is live.

## Run locally

```powershell
flutter pub get
flutter run --dart-define=API_BASE_URL=https://resqgrid-api.bibekgorai2002.workers.dev/api
```

## Android release

```powershell
flutter build apk --dart-define=API_BASE_URL=https://resqgrid-api.bibekgorai2002.workers.dev/api
```

See the root `CLOUDFLARE_SETUP.md` for deployment status and the `files/`
Cloudflare setup note for the dashboard workflow.
