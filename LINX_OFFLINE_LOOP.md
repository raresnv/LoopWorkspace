# LinX Offline Loop Integration

This checkout adds an experimental Loop CGM option named `LinX via Apple Health`.

## Data Path

```text
LinX sensor -> LinX iPhone app -> Apple Health Blood Glucose -> Loop CGMManager
```

This avoids Nightscout for glucose ingestion, so the phone does not need internet
for Loop to see new LinX readings. The LinX app must write Blood Glucose samples
to Apple Health on the same phone.

## Safety Filters

The manager only imports HealthKit glucose samples when all of these are true:

- the HealthKit source name or bundle identifier looks like LinX
- the sample is not marked as user-entered
- the glucose value is in a broad physiological range

Loop's existing glucose staleness checks and dosing code are left unchanged.

## Current Limits

- This is not a direct BLE LinX sensor driver.
- Trend arrows are estimated from consecutive HealthKit samples when possible.
- Loop stores a HealthKit query anchor after successful fetches to avoid
  reprocessing the same local samples. Trusting a new HealthKit source resets the
  anchor so recent LinX readings can be backfilled once after source selection.
- A full Xcode build still needs the matching watchOS SDK installed because the
  standard Loop app target embeds Watch targets.
- Real-device validation is required before relying on this data path.

## Debug Simulation

Debug builds with Loop debug features enabled show a `Debug simulator` section on
the LinX CGM settings page.

- `Seed 1 Hour of LinX Data` writes 60 fake Blood Glucose samples into Apple
  Health at 1-minute intervals.
- `Start LinX Simulator` writes one fake Blood Glucose sample every minute while
  the Loop app process remains running.
- `Delete Simulated LinX Data` removes samples written by this simulator during
  the last 7 days.

The fake samples use a smooth day-pattern trace with meal, dawn, activity, and
small sensor-noise components. They are marked with Loop debug simulator metadata
and are accepted only in debug builds. They are intended for offline app testing
without Nightscout or a physical LinX sensor.

For pump-side testing, pair Loop with the existing Pump Simulator. This is useful
for exercising Loop's workflow without an Omnipod DASH pod, but it is not a full
virtual DASH BLE pod or a substitute for real-device validation.

## Apple Watch Install Troubleshooting

Development-signed Watch apps require Developer Mode on the Apple Watch. If the
Watch app shows `This app could not be installed at this time`, check the watch:

1. On Apple Watch, open Settings.
2. Go to Privacy & Security.
3. Enable Developer Mode.
4. Restart the watch if prompted.
5. Keep the watch unlocked and near the iPhone, then retry installing Loop.

## Setup On Phone

1. Enable Apple Health sync in the LinX app.
2. Build and install this Loop checkout.
3. In Loop, choose `LinX via Apple Health` as the CGM.
4. When Loop prompts, allow Blood Glucose read access.
5. Open the LinX CGM settings page in Loop and refresh `HealthKit diagnostics`.
6. Confirm `Health authorization` does not say permission is still needed.
7. Confirm recent readings appear with timestamps matching the LinX app.
8. Tap `Copy Diagnostics` and keep the pasted output with the test notes; it
   includes the HealthKit source name, bundle identifier, and accept/reject
   decision for the latest samples.
9. If the latest Health sample is definitely from LinX, tap `Trust Latest Health
   Source`. Loop will then store that HealthKit source name and bundle identifier
   and prefer exact source matching over the temporary fuzzy LinX text match.
