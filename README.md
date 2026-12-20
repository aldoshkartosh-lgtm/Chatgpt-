# ChatGPT Survival

Mobile-first third-person 3D survival game prototype with online room-code multiplayer and Android packaging.

## Included in this build

- Three.js 3D forest scene with adaptive rendering for Vivo V40 / POCO X7 Pro-class Android phones.
- Third-person character, touch joystick, swipe camera, mobile action buttons and keyboard controls.
- Survival loop: health, hunger, thirst, berries, wood, stone, resource gathering and campfire crafting.
- Six-character room codes and real-time player movement relay through Socket.IO (up to 4 players).
- Express + Socket.IO server, configured for Render deployment.
- GitHub Actions workflow that builds an installable Android debug APK artifact.

## Run locally

Requires Node.js 20.19+.

\`\`\`bash
npm install
npm run build
npm run start
\`\`\`

For Vite development, run \`npm run dev\` and \`npm run server\` in separate terminals.

## Publish online multiplayer

The room-code service must be publicly reachable for players on different internet connections.

1. Open [Render](https://render.com/) and choose **New → Blueprint**.
2. Connect this GitHub repository: \`aldoshkartosh-lgtm/Chatgpt-\`.
3. Render reads \`render.yaml\` and creates \`chatgpt-survival-aldoshkartosh\`.
4. Wait until the service is deployed. Its public website URL is also the multiplayer server URL.
5. The Android build currently points to \`https://chatgpt-survival-aldoshkartosh.onrender.com\`. If Render assigns a different URL, change \`DEFAULT_SERVER_URL\` in \`src/main.js\` and push the change.

The Render free plan may sleep while idle. The first connection after inactivity may take a little longer.

## Build the Android APK

Every push to \`main\` starts **Build Android APK**. You can also open GitHub → Actions → Build Android APK → Run workflow.

When it finishes successfully:
1. Open the workflow run.
2. Scroll to **Artifacts**.
3. Download \`ChatGPT-Survival-debug-APK\`.
4. Extract the ZIP and install \`app-debug.apk\` on Android. Allow installation from your file manager when Android asks.

This is an installable debug APK for testing, not a Play Store signed release.

## Device tuning

The renderer caps pixel ratio and adjusts shadow quality and scene density based on device capability. Vivo V40 and POCO X7 Pro are treated as high-performance Android targets. A stable 60 FPS depends on thermals, WebView version and device settings.

## Multiplayer scope of this prototype

The server relays room membership and player movement. This is a playable multiplayer foundation, not yet an authoritative anti-cheat simulation. Rooms live in server memory and are lost if the service restarts.