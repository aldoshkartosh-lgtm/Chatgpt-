# ChatGPT Survival

A mobile-first 3D survival game prototype with room-code multiplayer, packaged for Android with Capacitor and built by GitHub Actions.

## Project status
This is the first playable foundation. The game uses Three.js for a lightweight 3D scene, Socket.IO for internet room matchmaking, and Capacitor for Android packaging.

## Run locally
1. Install Node.js 20+.
2. Run `npm install`.
3. Run `npm run server` in one terminal.
4. Run `npm run dev -- --host 0.0.0.0` in another terminal.
5. Open the Vite URL on your phone or computer.

Set `VITE_SERVER_URL` to the public URL of the deployed Socket.IO server for internet multiplayer. Deploy the included `server/` service (for example, on Render) and set `CLIENT_ORIGIN` to the game URL.

## Android APK
The `Build Android APK` workflow builds a debug APK on pushes to `main` and can also be started manually. Download the APK from the workflow run's Artifacts section.

## Device targets
Adaptive quality presets target Vivo V40 and POCO X7 Pro. Performance depends on thermals, browser/WebView version, and device settings.
