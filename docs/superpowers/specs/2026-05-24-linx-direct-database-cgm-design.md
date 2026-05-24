# LinX Direct Database CGM Design

## Goal

Refactor the custom Loop LinX CGM source so Loop can read current glucose values directly from the LinX database folder on the same iPhone, while only accepting the user's own stream when the LinX app stores multiple people's values.

## Context

The current Loop workspace already includes `LinxHealthCGMManager` as a static CGM manager in `Loop/Loop/Managers/CGMManager.swift`. That manager reads Blood Glucose samples from Apple Health, filters by LinX-like HealthKit source, and uses `HKObserverQuery` background delivery.

The user now has their own LinX sensor. The LinX app also shows three people or streams: the user, Flavia, and Cornel. A direct database reader must therefore treat identity selection as a required safety boundary, not as a display preference.

Loop's dosing pipeline treats accepted CGM samples as therapy inputs. The direct database reader must fail closed whenever the source is ambiguous, stale, malformed, or mixed.

## Recommended Approach

Extend `LinxHealthCGMManager` into a LinX direct database CGM manager instead of creating a separate plugin first. This keeps the existing Loop integration point, settings screen, status reporting, and background hooks in one place.

The manager should support two ingestion modes during transition:

- `appleHealth`: existing HealthKit-backed behavior, kept as a fallback.
- `directDatabase`: new LinX SQLite folder-backed behavior, used only after setup captures a readable folder bookmark and a selected wearer stream.

The direct database mode should be the default target for this refactor, but it must not activate until the setup screen has persisted the folder bookmark and selected stream identity.

## Data Flow

1. User opens Loop settings for "LinX".
2. User chooses the LinX folder from iOS Files.
3. Loop stores a security-scoped bookmark in the CGM manager raw state.
4. Loop copies or coordinates the database files into a temporary read snapshot before querying them.
5. Loop inspects SQLite tables and identifies candidate glucose rows.
6. Loop groups candidate rows by detected wearer identity.
7. User selects one wearer stream, expected to be the user's own stream.
8. Loop stores the selected stream fingerprint.
9. Background refresh reads only rows matching that fingerprint.
10. Accepted rows become `NewGlucoseSample` values.
11. Ambiguous or unsafe rows produce `.unreliableData` or `.error`, not glucose samples.

## Stream Identity

The implementation must not guess between multiple people based only on latest timestamp or glucose value.

The parser should detect stream identity from the database schema in this order:

1. Explicit wearer/person/patient/profile/user name column.
2. Explicit wearer/person/patient/profile/user id column.
3. Sensor id or transmitter id when it is stable and unique per wearer.
4. Source table plus source database path only when exactly one stream exists.

If more than one stream is visible and no stable identity column can be found, direct database mode must remain blocked and the settings screen must ask for a fresh LinX folder export or diagnostics.

The persisted stream fingerprint should include:

- database relative path
- table name
- value column
- timestamp column
- identity column, when present
- identity value
- sensor/transmitter id, when present

## SQLite Reader

Create a focused reader layer for LinX SQLite inspection and parsing. It should be independent of Loop UI and easy to unit test.

Responsibilities:

- open SQLite databases read-only
- use WAL and SHM snapshots safely
- enumerate tables and columns
- detect candidate glucose value and timestamp columns
- detect wearer identity columns
- normalize mg/dL and mmol/L
- produce diagnostics for setup
- produce recent glucose rows for runtime

The reader should avoid string-concatenated values in SQL. Table and column identifiers still need quoting, because SQLite does not parameterize identifiers.

## Runtime Safety Rules

The direct database reader must reject the whole fetch or individual rows using these rules:

- no selected stream fingerprint: no data
- selected folder bookmark cannot be resolved: error
- database cannot be copied or opened: error
- multiple active streams match the selected table but no selected identity: unreliable data
- row identity does not match selected stream: reject row
- glucose value outside 20-600 mg/dL after normalization: reject row
- timestamp missing or unparseable: reject row
- timestamp more than 10 minutes in the future: reject row
- latest accepted timestamp older than 20 minutes: no current glucose display and status warning
- duplicate sync identifier: do not create a second sample
- less than two points for trend: report glucose with nil trend

## Background Behavior

Use the existing Loop background integration pattern, but rename the LinX simulator-specific background task identifiers into LinX refresh identifiers. Background work should:

- resolve the saved folder bookmark
- snapshot only database-like files
- fetch new rows after the delegate's `startDateToFilterNewData`
- report `.newData` only if accepted samples exist
- reschedule refresh only when direct database mode is configured

iOS may not always run background refresh on an exact five-minute cadence. The manager should rely on HealthKit fallback or foreground refresh if the Files provider cannot provide the database while locked.

## UI Changes

Update the LinX CGM settings screen:

- title: "LinX Direct Database"
- show current ingestion mode
- show selected folder name/path
- button: "Choose LinX Folder"
- diagnostics block listing detected streams
- action: "Use This Stream" for a selected candidate
- show selected stream details
- keep "Copy Diagnostics"
- keep HealthKit fallback controls during transition

The UI must clearly report when three streams are detected and which one is selected. It should not use names like "me" internally unless that exact name exists in the database; the persisted key should be the stable identifier.

## Testing

Add tests before implementation code.

Unit tests should cover:

- identity column detection for wearer/person/patient/profile/user columns
- grouping rows into three streams
- blocking direct mode when three streams exist and no identity is selected
- accepting only selected stream rows
- rejecting stale, future, out-of-range, missing timestamp, and missing value rows
- stable sync identifiers for the same database row
- raw state persistence of folder bookmark metadata and selected fingerprint

Integration-level verification should cover:

- Loop shows LinX as a CGM option
- settings screen can show diagnostics without crashing
- direct database mode returns `.noData` until a stream is selected
- direct database mode returns `.newData` only for selected stream rows

## Implementation Notes

Likely files:

- `Loop/Loop/Managers/LinxHealthCGMManager.swift`: manager state, setup UI, runtime fetch path
- `Loop/Loop/Managers/CGMManager.swift`: already registers LinX statically
- `Loop/Loop/Managers/DeviceDataManager.swift`: background task naming and scheduling
- `Loop/Loop/Managers/LoopAppManager.swift`: background task registration
- `Loop/Loop/Info.plist`: permitted background task identifiers
- `Loop/LoopTests/Managers/LinxHealthSourceTrustTests.swift`: extend or add direct database parser tests

The first implementation task should extract the current LinX parsing heuristics from the Flutter bridge into a Swift testable reader shape, then tighten identity detection with real LinX database diagnostics once the user's current `data.db`, `data.db-wal`, and `data.db-shm` snapshot is available.

## Non-Goals

- Do not send Omnipod DASH commands from LinX code.
- Do not calculate insulin doses in the LinX reader.
- Do not accept mixed-person glucose data.
- Do not silently select the latest or highest-confidence person.
- Do not remove the existing HealthKit path until direct database mode is proven on device.

## Open Validation Need

Before enabling the direct database mode for dosing-facing use, inspect a fresh LinX folder snapshot from the user's phone and identify the actual table and column names for:

- glucose value
- timestamp
- wearer/person identity
- sensor/transmitter identity

Without that schema, the implementation can build diagnostics and the selection workflow, but it must not claim the correct personal stream is being selected.
