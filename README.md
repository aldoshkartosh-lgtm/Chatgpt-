# WILDLANDS — Infinite Sandbox

A native Android 3D sandbox prototype built with **Godot Engine 4.8**. This replaces the earlier browser/WebView experiment as the main game project.

## What is in the native build

- Endless procedural terrain streamed in chunks as the player explores.
- Deterministic world seed, rolling hills, lowlands, distant water and a fogged horizon.
- Procedural low-poly pine forest and rock outcrops, instanced for mobile performance.
- Third-person explorer character with collision, camera orbit, sprint and jump.
- Touch joystick, right-side camera drag and large action buttons.
- Resource gathering: trees give wood, stone outcrops give stone.
- Buildable campfires with emissive flame and a local point light.
- Landscape mobile layout and Godot Mobile renderer.

## Open in Godot

1. Install Godot **4.8 stable**.
2. Open the repository's project.godot.
3. Press F6/F5 to run the main scene.

## Controls

**Android:** left on-screen joystick to move; drag the right half of the screen to look; use the buttons to gather, jump and place a campfire.

**Desktop:** WASD or arrow keys to move; hold Shift to sprint; Space to jump; right mouse-drag to rotate the camera. The on-screen controls remain visible in the desktop preview.

To build a campfire, gather at least **4 wood + 2 stone**.

## Android APK from GitHub Actions

Every change to the native Godot project starts **Build Godot Android APK**.

1. Open the repository's **Actions** tab.
2. Select the latest **Build Godot Android APK** run.
3. Wait for the run to finish with a green check.
4. Download the Wildlands-Sandbox-Android-APK artifact.
5. Extract the APK and install it on Android.

The workflow uses the official Godot 4.8 stable editor and export templates, OpenJDK 17, and Android SDK. It produces an arm64 debug APK for modern Android phones.

## Important current scope

This is a fresh native-engine foundation, not a finished AAA game. The procedural world is endless by chunk streaming, but player inventory/buildings are currently session-only. The previous Node/Socket.IO room server is still in the repository, but online multiplayer has **not yet been connected to this native Godot project**. The next engineering stage is persistent saves, richer crafting/building, and a native multiplayer transport/server.

## Performance direction

The world uses chunk streaming, MultiMesh instancing, a 20×20 terrain grid per chunk, mobile rendering, 2× 3D MSAA and a limited shadow distance. Visual density and frame rate still need device profiling on the target phones.
