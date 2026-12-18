# ResQGrid ResQ app

Flutter multi-role client for volunteers, hospitals, NGOs, camps, rescue teams,
and administrators.

## API

Default API base URL:

`https://resqgrid-api.bibekgorai2002.workers.dev/api`

Override for another environment with:

```powershell
flutter run --dart-define=API_BASE_URL=https://your-api.example/api
```

The supplied Cloudflare URL currently serves the Hello World placeholder. The
ResQGrid Worker API and persistent database must be deployed before sign-in,
incident, knowledge, or resource requests work. Once live, users can connect
over mobile data or any Wi-Fi without the same-network requirement.

## Run and build

```powershell
flutter pub get
flutter run --dart-define=API_BASE_URL=https://resqgrid-api.bibekgorai2002.workers.dev/api
flutter build apk --dart-define=API_BASE_URL=https://resqgrid-api.bibekgorai2002.workers.dev/api
```

See the root `CLOUDFLARE_SETUP.md` and `files/CLOUDFLARE_ONLINE_SETUP.md` for
deployment details and the current API readiness state.
