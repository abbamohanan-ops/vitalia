# Vitalia — Your Personal Health Companion

A responsive, static-first personal health planner for GitHub Pages. It uses plain HTML, CSS and JavaScript: no build step, server, or external database is required.

## Included
- Dashboard and daily habit checklist
- December 12–31, 2026 Kerala-inspired meal planner with meal check-offs and print view
- Glucose, weight, activity and sleep logs
- Health records timeline
- JSON backup and restore
- Responsive mobile layout

## Publish with GitHub Pages
1. Open **Settings → Pages** in this repository.
2. Under **Build and deployment**, choose **Deploy from a branch**.
3. Select branch **main** and folder **/(root)**, then Save.
4. Wait for GitHub to show the published URL on that page.

The app is served from the repository root and supports the project URL format `https://abbamohanan-ops.github.io/vitalia/`.

## Data and privacy
- The app stores entries in the browser's localStorage on this device. Entries do not sync between devices.
- Use **Backup** regularly and keep the downloaded JSON somewhere private.
- Browser localStorage is not encrypted by this app and can be cleared by browser settings.
- Do not enter sensitive information on a shared device.
- GitHub Pages websites are publicly reachable by default, even if the source repository is private. Keep personal health data out of the repository and source code.
- This is an organisation and tracking tool, not a medical device or a substitute for clinical advice.

## Local preview
Open `index.html` in a modern browser. For a local web server, run `python3 -m http.server 8000` from the repository folder and visit `http://localhost:8000`.
