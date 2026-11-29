# Architecture

Godot 4.7.2 and GDScript provide the scene editor, rigid-body integration, renderer, input, and native export pipeline. Godot was selected for the available Linux tooling and maintainable scene workflow. The Compatibility renderer provides a common desktop and Android baseline. Compare it with Mobile on-device once representative content exists. Its suitability for the target performance budget remains unmeasured.

The proving ground composes the road surface, handling fixtures, chassis, chase camera, and telemetry HUD. Each wheel has suspension travel and rotational inertia. Contact rays resolve longitudinal and lateral slip, with both tyre forces sharing the available load-limited grip. Contact forces are applied to the rigid body at each wheel. Recovery resets the rigid body, wheel state and powertrain together.

DrivetrainSpec resources hold engine torque curves, gearing, axle split, torque bias, and nitrous settings. Powertrain converts signed wheel speed and pedal commands to axle torque and engine braking. Car distributes torque, resolves wheel rotation and exposes wheel poses to visual consumers. Both player and automated drivers use the same chassis force integration.

RaceSession owns countdown, elapsed time, laps, failure and next gate. RaceGate sweeps between physics samples through the finite, forward-facing checkpoint rectangle. The development circuit builds a road ribbon, markers and distance queries from an authored curve. The time-trial controller coordinates the scene, countdown lock, route bounds, recovery, and HUD. Only a FINISHED session can submit to Records, which compares times per course and drivetrain and replaces the local records file after a successful write.

The shared driving view supplies the car, camera and telemetry. The trial view adds checkpoint visuals, timing and a route minimap. Harbor composes these views with a street grid, scenery, and a point-to-point route. Its scene controller gates entry by distance and speed, switches between the district map and route map, and restores driving after the event. Both events share one record store with separate keys.

Future race rules can share ordered route data with traffic and GPS. Keep road topology, streaming, save serialization and device input separate from event and chassis logic. Progression should commit results and rewards through the economy layer.

Use Blender-authored glTF assets, budget material variations and mesh LODs per district, and profile representative scenes before increasing density. Keep device-specific input, rendering presets, and lifecycle behavior outside event and vehicle logic. Windows and Android exports require matching Godot templates. Android also requires a supported SDK and physical device or emulator validation.
