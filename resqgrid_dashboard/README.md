# ResQGrid dashboard

React + Vite + Leaflet dashboard for incident coordination.

## API configuration

Default API base URL:

`https://resqgrid-api.bibekgorai2002.workers.dev/api`

Set `VITE_API_BASE_URL` in Cloudflare Pages project settings for production or
preview deployments. Copy `.env.example` to `.env.local` for a local Vite
preview. The API must support the routes in the root README, allow the Pages
origin through CORS, and provide the dashboard's realtime update mechanism.
The provided Worker URL is currently the Hello World placeholder, so dashboard
sign-in will fail until the API implementation is deployed there.

## Local preview

```powershell
npm install
npm run dev
```

## Cloudflare Pages

Connect the repository in **Workers & Pages > Pages > Connect to Git**. Set
root directory to `resqgrid_dashboard`, build command to `npm run build`, output
directory to `dist`, and set `VITE_API_BASE_URL` to the hosted `/api` URL.
