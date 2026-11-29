# Test results

## 29 November 2026

Godot 4.7.2 on Linux. The editor import and standalone startup passed. The default fixed-step smoke suite passed 57 checks.

| Suite | Passed | Coverage |
| --- | ---: | --- |
| Vehicle | 4 | Four loaded wheels at rest, rear-drive launch, steering and service brakes |
| Powertrain | 22 | Ratios, limiter, shift interruption and buffering, auto reverse, axle split, engine drag, handbrake, nitrous, grip, recovery, airborne state and banked bump lane |
| Controls | 6 | Keyboard transmission, neutral, throttle and nitrous, recovery, and navigation both ways between scenes |
| Race | 25 | Directional finite gates, wrong order, countdown, false start, laps, finish interpolation, timeout, recovery, course limits, retry, full circuit and personal-best persistence |

The powertrain test measured a 0.48 m/s gain in third gear during the test interval with base torque, and a 1.08 m/s gain with nitrous. The chassis cleared the bump and bank lane at a measured peak roll of 6.7°.

The runtime race check completed all 16 gates through actual chassis steering, throttle and braking. It also ran in separate processes with the optional profiles. Each profile's 25 race assertions and record reload passed. The lap times below describe the automated test driver on the development circuit.

| Profile | Lap time |
| --- | ---: |
| RWD | 60.436 s |
| FWD | 85.709 s |
| AWD | 59.538 s |

Linux software rendering was exercised separately from the headless checks. Interactive handling evaluation, physical gamepad input, performance targets and native Windows and Android builds remain open.
