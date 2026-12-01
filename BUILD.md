# Build and run

Use Godot 4.7.2. The project has no package dependencies. Work from the checkout containing project.godot.

```sh
godot --headless --path . --editor --import --quit &&
godot --headless --path . --quit-after 20 &&
godot --headless --path . --fixed-fps 60 --script res://tests/vehicle_smoke.gd &&
godot --headless --path . --fixed-fps 60 --script res://tests/powertrain_smoke.gd &&
godot --headless --path . --fixed-fps 60 --script res://tests/controls_smoke.gd &&
godot --headless --path . --fixed-fps 60 --script res://tests/race_smoke.gd &&
godot --headless --path . --fixed-fps 60 --script res://tests/district_smoke.gd &&
godot --headless --path . --fixed-fps 60 --script res://tests/traffic_smoke.gd &&
godot --headless --path . --fixed-fps 60 --script res://tests/duel_smoke.gd &&
godot --headless --path . --fixed-fps 60 --script res://tests/vehicle_visuals_smoke.gd &&
godot --headless --path . --fixed-fps 60 --script res://tests/garage_smoke.gd &&
godot --headless --path . --fixed-fps 60 --script res://tests/roster_smoke.gd &&
godot --headless --path . --fixed-fps 60 --script res://tests/career_smoke.gd &&
godot --headless --path . --fixed-fps 60 --script res://tests/yard_smoke.gd &&
godot --headless --path . --fixed-fps 60 --script res://tests/drift_smoke.gd &&
godot --headless --path . --fixed-fps 60 --script res://tests/mobile_smoke.gd -- --touch
```

In a graphical session, run `godot --path .` to start in Harbor. Follow the teal marker on the map to the Harbor Sprint beacon, slow below 11 km/h within 10 m, and press T or controller Y for the solo sprint. Press G or controller X at the same beacon to race a rival. Use the route paint, next gate and minimap to complete the event. T or Y retries the current event. Escape or D-pad left returns to free roam during or after the event. From free roam, Escape or D-pad left opens the proving ground for handling practice. Press H or D-pad up there to return to Harbor.

To go directly to the original practice areas, start `godot --path . res://proving_ground.tscn` or `godot --path . res://time_trial/time_trial.tscn`.

| Action | Keyboard | Xbox-layout controller |
| --- | --- | --- |
| Throttle | Up arrow | Right trigger |
| Brake and automatic reverse | Down arrow | Left trigger |
| Steer | Left and right arrows | Left stick |
| Handbrake | Space | A |
| Nitrous | F | B |
| Downshift and upshift in manual | Q and E | LB and RB |
| Switch transmission mode | M | View |
| Recover vehicle | R | Start |

The starter Vesper drives the rear wheels. Append `-- --drive=fwd` or `-- --drive=awd` to try alternative drivetrains on the Vesper in development. Harbor Sprint has an 85-second time limit, and the proving-ground circuit has 95 seconds. Both start timing at GO. Recovery and extended time outside the course invalidate the run. Solo personal bests in `user://time_trial_records.cfg` are stored per course and car. The Vesper development drivetrains keep separate records.

## Harbor career

Press J or click the right stick in free roam to open the career journal. Finish the solo Harbor Sprint and win Harbor Duel to unlock Breakwater Run. Follow the violet map marker to the northern quay, slow below 11 km/h within 10 m, and press T or controller Y. Breakwater Run has eight gates and a 70-second time limit. The first finish pays $900. Escape or D-pad left returns to free roam.

Finishing Breakwater opens the gold Yard Circuit beacon near the southern freight streets. Press T or controller Y there for Yard Qualifier. Complete both laps within 115 seconds to earn $650 and unlock Dockside Cup. Press G or controller X at the same beacon for the two-lap race against a Lantern rival. A first Cup win pays $1,200. The HUD shows the current lap, last lap time and race position. Both modes use a 459 m closed circuit.

Win Dockside Cup to unlock Neon Drift at the pink beacon on the western waterfront. Press T or controller Y at the beacon. The course has three bends and an 85-second limit. Turn into each bend, use a brief handbrake input to break rear grip, then countersteer. Cross the next bank gate to keep the slide points. A spin, chassis contact or leaving the course discards the unbanked points. Finish with at least 115 points for the first $1,250 reward. The HUD shows current slip, unbanked points, and the selected car’s best score.

The journal shows the career chapters and six recent results, with times and drift scores, including head-to-head losses. The profile retains up to 24 results. Existing paid milestones carry forward, and history starts with new finishes.

## Dockside Customs

Follow the orange diamond on the Harbor map just south of the starting point. Slow below 11 km/h within 10 m and press B or D-pad right to enter. Select a part to preview it and see its price and effect. Buy a part to add it to your inventory, then install it. Removing a part restores the factory setting and keeps the purchased part available. Rotate the car with the preview buttons or drag it with the mouse. Escape or controller B closes the garage.

Open the Vehicles tab to preview the Vesper Coupe and Lantern Hatchback. The first valid solo Harbor Sprint finish unlocks the $1,400 Lantern. Buy it, then use Select vehicle to drive it. Each car keeps the parts bought and installed for it. The Parts tab includes both paint and underglow previews.

A new profile starts with $1,800 and a Vesper. The first valid solo Harbor Sprint finish pays $500 and the first Harbor Duel win pays $750. Repeat results can improve a solo best time. Each reward pays once per profile.

Cash, purchased cars, the active car and each car’s upgrades are in `user://afterlight_profile.json`. Existing version 1 saves load with their wallet and upgrades assigned to the Vesper. The first successful transaction saves the version 2 format and backs up the previous file. Harbor, the proving ground and the Development Circuit use the active car and its loadout. Isolated smoke tests use their own save paths.

## Asset source

The original Vesper body, shared wheel and Lantern body are included as GLB files. To regenerate them from a clean Blender session, use Blender 4.3 from the checkout:

```sh
blender --background --factory-startup --python vehicle/art/build_vesper_coupe.py
blender --background --factory-startup --python vehicle/art/build_vesper_wheel.py
blender --background --factory-startup --python vehicle/art/build_lantern.py
```

## Android

The `Android` preset exports a signed, landscape test APK with package ID `com.afterlightrun.game`. The APK includes ARM64, ARMv7 and x86-64 native libraries. The manifest requires Android 7.0 or later.

1. Install matching Godot 4.7.2 export templates. The official release includes a SHA-512 manifest for verification.
2. In Godot Editor Settings, set the Java SDK path to a JDK and the Android SDK path to a directory with platform-tools and build-tools. The verified build used Java 21 and Android Build Tools 36.0.0.
3. Set a debug keystore in the editor, or supply `GODOT_ANDROID_KEYSTORE_DEBUG_PATH`, `GODOT_ANDROID_KEYSTORE_DEBUG_USER` and `GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD` for the export process. Keep the signing key outside the repository. Use the same key to replace an installed test build and keep its save.

```sh
mkdir -p builds
godot --headless --path . --editor --import --quit &&
godot --headless --path . --export-debug Android builds/Afterlight-Run.apk
```

Open the APK on an Android device to install. If prompted, allow installs from the app that opened the file. On-screen pedals, steering, handbrake, nitrous, transmission and reset controls appear on Android. Use the contextual buttons beside a beacon for races or the garage. Career and Practice are available in free roam. Android Back closes a menu or returns from an event. In free roam it exits the app.

To exercise the same touch UI on desktop, launch `godot --path . -- --touch`. Production signing and Google Play release testing remain outstanding.

[Godot 4.7.2 export templates](https://github.com/godotengine/godot-builds/releases/tag/4.7.2-stable)

## Windows

The `Windows Desktop` preset produces a portable x64 test build for Windows 10 and 11. It embeds the game data in `Afterlight-Run.exe`. Extract the download and double-click the executable.

Install the matching Godot 4.7.2 export templates, then build from the checkout.

```sh
mkdir -p builds
godot --headless --path . --editor --import --quit &&
godot --headless --path . --export-release "Windows Desktop" builds/Afterlight-Run.exe
```

The download includes the Godot license and third-party notices in `licenses/`. The executable is unsigned.
