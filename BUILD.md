# Build and run

Use Godot 4.7.2. The project has no package dependencies. Work from the checkout containing project.godot.

```sh
godot --headless --path . --editor --import --quit &&
godot --headless --path . --quit-after 20 &&
godot --headless --path . --fixed-fps 60 --script res://tests/vehicle_smoke.gd &&
godot --headless --path . --fixed-fps 60 --script res://tests/powertrain_smoke.gd &&
godot --headless --path . --fixed-fps 60 --script res://tests/controls_smoke.gd &&
godot --headless --path . --fixed-fps 60 --script res://tests/race_smoke.gd
```

In a graphical session, start the proving ground with `godot --path .`. Press T or controller Y to open the Development Circuit. Press it again to start the countdown or to retry. Escape or D-pad left returns to the proving ground. Use `godot --path . res://time_trial/time_trial.tscn` to open the event directly.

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

The default profile drives the rear wheels. Append `-- --drive=fwd` or `-- --drive=awd` to select a tuning profile on the same development car. A valid lap has 95 seconds from the end of the countdown. Follow the road and highlighted gates in order. Recovery and extended time outside the course invalidate the run. Personal bests are stored per profile in `user://time_trial_records.cfg`.

## Asset source

The original Vesper body and wheel are included as GLB files. To regenerate them from a clean Blender session, use Blender 4.3 from the checkout:

```sh
blender --background --factory-startup --python vehicle/art/build_vesper_coupe.py
blender --background --factory-startup --python vehicle/art/build_vesper_wheel.py
```

## Windows and Android

Native debug and release export presets and platform testing are outstanding. The [official 4.7.2 release](https://github.com/godotengine/godot-builds/releases/tag/4.7.2-stable) provides matching export templates and a SHA-512 manifest. Use a Windows Desktop x86-64 preset and run the exported build on Windows.

Android uses the matching templates, a Godot-supported JDK, and an Android SDK with platform-tools and build-tools. Godot 4.7.2 defaults to Android SDK 36. Configure `export/android/java_sdk_path` and `export/android/android_sdk_path` in Editor Settings. A custom Gradle build also needs the matching SDK, CMake and NDK. Keep release signing credentials outside the repository. Install and test the APK on an appropriate device or emulator. Record the validated preset, SDK versions, commands and results once these pipelines are exercised.
