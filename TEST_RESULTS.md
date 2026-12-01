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

### Harbor district

Linux software rendering displayed the district in free roam and during the active sprint, including the street lighting, route markings, checkpoint and minimap.

The default suite now passes 71 checks, including 12 district checks and eight control and scene navigation checks. Headless editor import and startup directly into Harbor passed. The district street probe checked 3,144 road samples, three curb heights and all four boundaries with scenery loaded.

The Harbor runtime test drove toward the beacon, checked rejection outside range and at excessive speed, staged the countdown, verified recovery and retry, then completed the 488.4 m sprint through all gates. It reloaded the saved best, returned to free roam at the end of the route, and physically stopped at the breakwater. All three profiles passed all 12 district checks.

| Profile | Automated Harbor Sprint time |
| --- | ---: |
| RWD | 40.549 s |
| FWD | 54.958 s |
| AWD | 39.658 s |

### Civilian traffic and Harbor Duel

The default Godot 4.7.2 Linux suite passes 94 checks. The solo Sprint regression also passes all 12 district checks with FWD and AWD.

| Suite | Checks passed | Verified behaviour |
| --- | ---: | --- |
| Traffic | 8 | Four physics-driven commuters, lane following, stop and restart at a signal, yielding to a parked player, resuming when clear, and Sprint checkpoint progress while traffic runs |
| Harbor Duel | 10 | Beacon entry, synchronized countdown, every rival checkpoint, both finish orders, retry, free-roam return, and unchanged solo record file |
| Vehicle visuals | 5 | Both models bind their optics, braking increases rear-lamp output, cars use isolated materials, neutral leaves reverse lamps off, and reverse illuminates them |

The traffic follower stopped at a 5.41 m center-to-center clearance from a parked player. The red-light test held for 10.17 seconds before proceeding on green. The traffic scenario registered zero chassis contacts.

The rival took 49.677 seconds to complete the ordered course and won against the automated player's 57.915-second finish. The player then won a separate run in 43.315 seconds without chassis contact. These are scripted driver test times measured from physical gate crossings.

Linux software rendering displayed the new Lantern, the opponent marker and position HUD during the duel. Physical controller input, broader traffic routing, device performance and native platform exports remain open.

### Dockside Customs

Godot 4.7.2 on Linux passed all 116 default checks, including 20 garage checks and 12 duel checks. A separate driving probe reached the real entrance from the Harbor spawn under chassis forces, stopped 6.30 m from the beacon, and opened the garage. The modal pause held both the player and civilian cars in place.

The garage tests verified an unpurchased paint preview, preview rotation, installed vehicle paint, separate ownership and equipment, removal and reinstallation, balance and inventory after reload, failed-write rollback, and recovery from a corrupt primary save. A second Godot process loaded a previously saved $590 balance, Oxide Red paint, and the tuned engine. A live OpenGL Compatibility run also exercised D-pad selection, A to buy and install, and B to close using injected gamepad events.

| Upgrade | Stock | Installed | Test |
| --- | ---: | ---: | --- |
| Stage 1 engine torque | 215.0 Nm | 253.7 Nm | Configured peak torque |
| Stage 1 launch speed | 4.92 m/s | 5.92 m/s | Matched 2.5-second launch |
| Street Sport Tyres | 1.100 | 1.254 | Player grip coefficient, with civilian grip remaining 1.100 |
| Fast Road Brakes | 4.11 m/s | 4.54 m/s | Speed removed over 50 ticks with the same 22% brake input |

Two valid Sprint finishes paid $500 once. Harbor Duel paid $750 for its first win and left the balance unchanged after a loss. The solo personal-best file remained separate from Duel rewards. Physical controller input and native Windows and Android builds remain unverified.

### Vehicle roster and underglow

Godot 4.7.2 on Linux passed all 131 default checks, including the 15 roster checks. An existing v1 save loaded its original cash, paint, engine upgrade and rewards into the starter Vesper, with no write during load. A real solo Sprint finish paid $500, unlocked the Lantern, and saved v2. A repeat purchase left the balance unchanged.

The player Lantern loaded its own body, 1,130 kg mass and 154 Nm front-wheel-drive powertrain. Switching cars restored each car's installed parts on the live chassis, and a fresh Harbor scene restored the selected Lantern. Engine tuning, paint and cyan underglow remained isolated from civilian Lanterns. A manual shift test on the Lantern also checked the HUD.

| Test | Vesper | Lantern |
| --- | ---: | ---: |
| Matched 2.5-second launch with each car's Stage 1 tune | 5.92 m/s | 5.33 m/s |
| Full solo Harbor Sprint in the roster test | 46.252 s | 57.175 s |

Both finish times were written to their own record keys. The second run kept the first record and did not repeat the Sprint payment. Live OpenGL Compatibility rendering verified the changed body and a visible underglow effect in the showroom. Hardware controller, full vehicle roster and native platform testing remain open.

### Harbor career chapter

Godot 4.7.2 on Linux passed 145 checks, including 14 career checks. The career fixture verified existing v2 files load with empty history and no rewrite, a Duel loss keeps Breakwater locked, and a Duel win unlocks it after Sprint. Controller-independent keyboard input opened the journal, paused driving, and returned to free roam.

The runtime driver completed all eight Breakwater gates in 29.450 s. Its personal best, result, and $900 first reward survived a profile reload. A repeat finish added history with no extra payment, and the ledger retained the latest 24 finishes. The existing Sprint and Duel physics smoke tests also verified that their completed results reached the history. A Linux OpenGL Compatibility window rendered the journal and its milestone and history rows with a sample profile.

### Dockside Cup chapter

Godot 4.7.2 on Linux passed 160 default checks, including 15 Yard checks. Locked entry and payout checks preserved the existing profile. Completing Breakwater opened Yard Qualifier, while a Cup award and entry remained locked until the Qualifier's final crossing.

The Vesper completed the 459.412 m circuit twice in 75.243 s. The interpolated 38.063 s and 37.180 s splits summed to the official time. The lap HUD advanced after the first crossing without a reward or personal best. The second crossing awarded $650 once and unlocked the Cup.

| Dockside Cup test | Player | Rival | Saved outcome |
| --- | ---: | ---: | --- |
| Rival finishes before the Vesper | 104.260 s | 91.178 s | Loss with no payout |
| Player takes both laps on retry | 77.114 s | Still running at player finish | Win with $1,200 first payout |

The winning run had zero chassis contacts. Both outcomes survived profile reload, and the Qualifier record stayed separate. A later valid Cup win preserved the balance. Real OpenGL Compatibility rendering showed the lap counter and position during an active Cup. The chapter journal layout and scrolling were also exercised in a rendered window. Native Windows and Android validation remains open.

### Neon Drift

Godot 4.7.2 on Linux passed 179 default checks, including 19 Drift checks. The baked route measured 384.694 m, with all 1,158 centre and offset road samples clear. The scorer tests exercised ordinary grip, low speed, insufficient wheel contact, brief slip, reverse and repeated distance, banking, spins and discontinuities. The event refused a scoreless reward and a qualifying result below 115 points.

| Physical Vesper run | Finish | Banked score | Result |
| --- | ---: | ---: | --- |
| Grip driving | 31.868 s | 0 | Target missed |
| Three handbrake entries | 31.140 s | 142 | Qualified |

The qualifying run banked 46, 49 and 47 points and preserved a 0.75 m maximum centerline deviation. Its $1,250 reward and best score reloaded, and no timed record was created. A separate barrier contact removed 45.7 pending points before a bank gate and left the saved profile unchanged after exit. Linux OpenGL Compatibility rendered the live slip HUD and rear tyre smoke on a physical slide. Native platform performance and touch input remain open.

### Android test build and touch controls

Godot 4.7.2 on Linux passed 194 checks, including 15 touch checks. The touch suite dispatched screen events to drive with two fingers, slide between steering buttons, use the pedals and nitrous, shift manually, and reset. It also checked that held inputs release on suspension and scene changes, and that the Harbor buttons reach Sprint, Career and Garage. An Android Back notification closed the active menu and returned from a race to free roam. OpenGL Compatibility rendered the regular and compact touch layouts at 1280 × 720 and 928 × 522.

Android Build Tools 36.0.0 verified the APK's v2 and v3 signatures and 16 KiB native library alignment. The archive passed its integrity check. Its manifest declares a landscape launcher activity and Android 7.0 as the minimum version. The package includes ARM64, ARMv7 and x86-64 native libraries.

An x86-64 Android 9 emulator installed the signed APK and started its launcher activity. The APK's SHA-256 inside the emulator matched the delivered file. ANGLE OpenGL ES 3.1 rendered Harbor, the minimap and the touch controls. The emulator's SwiftShader OpenGL ES 3.0 driver reported fragment shader uniform errors and showed a dark viewport. Native touch interaction and physical-device performance remain unverified.

### Windows x64 test build

Godot 4.7.2 exported a Windows x64 GUI executable with the game data embedded. The executable contains the Afterlight Run product name and version metadata. A separate Linux Godot process started Harbor using the embedded data from the executable in a clean working directory. The ZIP passed its integrity check, and the executable inside matched the standalone file byte for byte.

Wine 10.0 ran the standalone executable from a folder containing only the EXE. Harbor rendered, the keyboard hints were legible, holding Up accelerated the car to 31 km/h, and J opened the career journal. Linux also passed all 8 keyboard and HUD checks and all 15 touch checks. Native Windows and audio verification remain open.
