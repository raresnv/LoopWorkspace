# LinX Direct Database CGM Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Make Loop's LinX CGM source read directly from a saved LinX SQLite folder while accepting only the user's selected wearer stream.

**Architecture:** Keep `LinxHealthCGMManager` as the existing Loop CGM integration point, but add a focused direct database reader beside it. The reader owns schema inspection, stream grouping, row filtering, and sample normalization; the manager owns setup UI, persisted state, background refresh, and conversion to `NewGlucoseSample`.

**Tech Stack:** Swift, XCTest, SQLite3, HealthKit, LoopKit `CGMManager`, iOS security-scoped folder bookmarks, `BGTaskScheduler`.

---

## Files

- Create: `Loop/Loop/Managers/LinxDirectDatabaseReader.swift`
- Create: `Loop/LoopTests/Managers/LinxDirectDatabaseReaderTests.swift`
- Modify: `Loop/Loop/Managers/LinxHealthCGMManager.swift`
- Modify: `Loop/Loop/Managers/DeviceDataManager.swift`
- Modify: `Loop/Loop/Managers/LoopAppManager.swift`
- Modify: `Loop/Loop/Info.plist`
- Modify: `Loop/Loop.xcodeproj/project.pbxproj`

The reader file must be added to the Loop app target. The test file must be added to the LoopTests target.

---

### Task 1: Add Pure Parser Types And Red Tests

**Files:**
- Create: `Loop/Loop/Managers/LinxDirectDatabaseReader.swift`
- Create: `Loop/LoopTests/Managers/LinxDirectDatabaseReaderTests.swift`
- Modify: `Loop/Loop.xcodeproj/project.pbxproj`

- [ ] **Step 1: Create an empty production shell**

Add `Loop/Loop/Managers/LinxDirectDatabaseReader.swift`:

```swift
//
//  LinxDirectDatabaseReader.swift
//  Loop
//
//  Copyright © 2026 LoopKit Authors. All rights reserved.
//

import Foundation

struct LinxDirectDatabaseReader {
}
```

- [ ] **Step 2: Add the file to the Xcode project**

Modify `Loop/Loop.xcodeproj/project.pbxproj` by adding these entries:

```text
F00D00022F4E000100000001 /* LinxDirectDatabaseReader.swift in Sources */ = {isa = PBXBuildFile; fileRef = F00D00022F4E000100000002 /* LinxDirectDatabaseReader.swift */; };
F00D00022F4E000100000002 /* LinxDirectDatabaseReader.swift */ = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = LinxDirectDatabaseReader.swift; sourceTree = "<group>"; };
```

Add `F00D00022F4E000100000002 /* LinxDirectDatabaseReader.swift */` under the `43F5C2E41B93C5D4003EB13D /* Managers */` group next to `LinxHealthCGMManager.swift`.

Add `F00D00022F4E000100000001 /* LinxDirectDatabaseReader.swift in Sources */` under the Loop app `PBXSourcesBuildPhase` next to `LinxHealthCGMManager.swift in Sources`.

- [ ] **Step 3: Write failing tests for multi-person stream grouping**

Add `Loop/LoopTests/Managers/LinxDirectDatabaseReaderTests.swift`:

```swift
//
//  LinxDirectDatabaseReaderTests.swift
//  LoopTests
//
//  Copyright © 2026 LoopKit Authors. All rights reserved.
//

import XCTest
@testable import Loop

final class LinxDirectDatabaseReaderTests: XCTestCase {
    func testGroupsRowsByExplicitWearerName() throws {
        let rows = [
            LinxDirectDatabaseRow(databasePath: "data.db", tableName: "glucose", values: [
                "wearerName": "Rares",
                "timestamp": 1_779_612_000_000,
                "glucose": 112
            ]),
            LinxDirectDatabaseRow(databasePath: "data.db", tableName: "glucose", values: [
                "wearerName": "Flavia",
                "timestamp": 1_779_612_000_000,
                "glucose": 95
            ]),
            LinxDirectDatabaseRow(databasePath: "data.db", tableName: "glucose", values: [
                "wearerName": "Cornel",
                "timestamp": 1_779_612_000_000,
                "glucose": 141
            ]),
        ]

        let result = LinxDirectDatabaseReader().inspect(rows: rows)

        XCTAssertEqual(result.streams.map(\.identityValue).sorted(), ["Cornel", "Flavia", "Rares"])
        XCTAssertEqual(result.streams.first(where: { $0.identityValue == "Rares" })?.identityColumn, "wearerName")
    }

    func testRequiresSelectedStreamWhenMultipleStreamsExist() throws {
        let rows = [
            LinxDirectDatabaseRow(databasePath: "data.db", tableName: "glucose", values: [
                "personId": "rares",
                "timestamp": 1_779_612_000_000,
                "sgv": 112
            ]),
            LinxDirectDatabaseRow(databasePath: "data.db", tableName: "glucose", values: [
                "personId": "flavia",
                "timestamp": 1_779_612_000_000,
                "sgv": 95
            ]),
        ]

        let inspected = LinxDirectDatabaseReader().inspect(rows: rows)
        let samples = LinxDirectDatabaseReader().acceptedReadings(from: inspected, selectedStream: nil, now: Date(timeIntervalSince1970: 1_779_612_300))

        XCTAssertEqual(samples.decision, .requiresStreamSelection)
        XCTAssertTrue(samples.readings.isEmpty)
    }

    func testAcceptsOnlySelectedStreamRows() throws {
        let selected = LinxDirectStreamFingerprint(
            databasePath: "data.db",
            tableName: "glucose",
            valueColumn: "sgv",
            timestampColumn: "timestamp",
            identityColumn: "personId",
            identityValue: "rares",
            sensorIdentifierColumn: nil,
            sensorIdentifierValue: nil
        )
        let rows = [
            LinxDirectDatabaseRow(databasePath: "data.db", tableName: "glucose", values: [
                "personId": "rares",
                "timestamp": 1_779_612_000_000,
                "sgv": 112
            ]),
            LinxDirectDatabaseRow(databasePath: "data.db", tableName: "glucose", values: [
                "personId": "flavia",
                "timestamp": 1_779_612_000_000,
                "sgv": 95
            ]),
        ]

        let inspected = LinxDirectDatabaseReader().inspect(rows: rows)
        let samples = LinxDirectDatabaseReader().acceptedReadings(from: inspected, selectedStream: selected, now: Date(timeIntervalSince1970: 1_779_612_300))

        XCTAssertEqual(samples.decision, .accepted)
        XCTAssertEqual(samples.readings.map(\.mgdl), [112])
        XCTAssertEqual(samples.readings.first?.fingerprint.identityValue, "rares")
    }
}
```

- [ ] **Step 4: Add the test file to the Xcode project**

Modify `Loop/Loop.xcodeproj/project.pbxproj`:

```text
F00D00022F4E000100000003 /* LinxDirectDatabaseReaderTests.swift in Sources */ = {isa = PBXBuildFile; fileRef = F00D00022F4E000100000004 /* LinxDirectDatabaseReaderTests.swift */; };
F00D00022F4E000100000004 /* LinxDirectDatabaseReaderTests.swift */ = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = LinxDirectDatabaseReaderTests.swift; sourceTree = "<group>"; };
```

Add `F00D00022F4E000100000004 /* LinxDirectDatabaseReaderTests.swift */` under the test `1DA7A83F24476E8C008257F0 /* Managers */` group next to `LinxHealthSourceTrustTests.swift`.

Add `F00D00022F4E000100000003 /* LinxDirectDatabaseReaderTests.swift in Sources */` under the LoopTests `PBXSourcesBuildPhase` next to `LinxHealthSourceTrustTests.swift in Sources`.

- [ ] **Step 5: Run tests and verify they fail for missing types**

Run:

```bash
xcodebuild test -project Loop/Loop.xcodeproj -scheme Loop -destination 'platform=iOS Simulator,name=iPhone 16' -only-testing:LoopTests/LinxDirectDatabaseReaderTests
```

Expected: FAIL to compile with errors like `cannot find 'LinxDirectDatabaseRow' in scope`.

- [ ] **Step 6: Commit the red tests**

```bash
git add Loop/Loop/Managers/LinxDirectDatabaseReader.swift Loop/LoopTests/Managers/LinxDirectDatabaseReaderTests.swift Loop/Loop.xcodeproj/project.pbxproj
git commit -m "test: specify LinX direct stream selection"
```

---

### Task 2: Implement Pure Parser And Selection Rules

**Files:**
- Modify: `Loop/Loop/Managers/LinxDirectDatabaseReader.swift`
- Test: `Loop/LoopTests/Managers/LinxDirectDatabaseReaderTests.swift`

- [ ] **Step 1: Implement the minimal parser API**

Replace `LinxDirectDatabaseReader.swift` with:

```swift
import Foundation

struct LinxDirectDatabaseRow: Equatable {
    let databasePath: String
    let tableName: String
    let values: [String: AnyHashable]
}

struct LinxDirectStreamFingerprint: Equatable, Codable, Hashable {
    let databasePath: String
    let tableName: String
    let valueColumn: String
    let timestampColumn: String
    let identityColumn: String?
    let identityValue: String?
    let sensorIdentifierColumn: String?
    let sensorIdentifierValue: String?
}

struct LinxDirectReading: Equatable {
    let mgdl: Int
    let date: Date
    let syncIdentifier: String
    let fingerprint: LinxDirectStreamFingerprint
}

struct LinxDirectInspection {
    let streams: [LinxDirectStreamFingerprint]
    let rows: [LinxDirectDatabaseRow]
}

enum LinxDirectReadDecision: Equatable {
    case accepted
    case noData
    case requiresStreamSelection
    case ambiguousSource
}

struct LinxDirectAcceptedReadings: Equatable {
    let decision: LinxDirectReadDecision
    let readings: [LinxDirectReading]
}

struct LinxDirectDatabaseReader {
    func inspect(rows: [LinxDirectDatabaseRow]) -> LinxDirectInspection {
        let streams = rows.compactMap(streamFingerprint)
        let uniqueStreams = Array(Set(streams)).sorted {
            [$0.databasePath, $0.tableName, $0.identityColumn ?? "", $0.identityValue ?? ""] <
            [$1.databasePath, $1.tableName, $1.identityColumn ?? "", $1.identityValue ?? ""]
        }

        return LinxDirectInspection(streams: uniqueStreams, rows: rows)
    }

    func acceptedReadings(
        from inspection: LinxDirectInspection,
        selectedStream: LinxDirectStreamFingerprint?,
        now: Date
    ) -> LinxDirectAcceptedReadings {
        if inspection.streams.count > 1 && selectedStream == nil {
            return LinxDirectAcceptedReadings(decision: .requiresStreamSelection, readings: [])
        }

        guard let stream = selectedStream ?? inspection.streams.first else {
            return LinxDirectAcceptedReadings(decision: .noData, readings: [])
        }

        let readings = inspection.rows.compactMap { reading(from: $0, matching: stream, now: now) }
            .sorted { $0.date < $1.date }

        return LinxDirectAcceptedReadings(decision: readings.isEmpty ? .noData : .accepted, readings: readings)
    }

    private func streamFingerprint(from row: LinxDirectDatabaseRow) -> LinxDirectStreamFingerprint? {
        guard let valueColumn = bestValueColumn(in: row),
              let timestampColumn = bestTimestampColumn(in: row) else {
            return nil
        }

        let identity = bestIdentityColumn(in: row)
        let sensor = bestSensorColumn(in: row)

        return LinxDirectStreamFingerprint(
            databasePath: row.databasePath,
            tableName: row.tableName,
            valueColumn: valueColumn,
            timestampColumn: timestampColumn,
            identityColumn: identity,
            identityValue: identity.flatMap { stringValue(row.values[$0]) },
            sensorIdentifierColumn: sensor,
            sensorIdentifierValue: sensor.flatMap { stringValue(row.values[$0]) }
        )
    }

    private func reading(from row: LinxDirectDatabaseRow, matching stream: LinxDirectStreamFingerprint, now: Date) -> LinxDirectReading? {
        guard row.databasePath == stream.databasePath,
              row.tableName == stream.tableName,
              stream.identityColumn.flatMap({ stringValue(row.values[$0]) }) == stream.identityValue,
              let rawValue = numericValue(row.values[stream.valueColumn]),
              let mgdl = normalizeGlucose(rawValue),
              let date = parseDate(row.values[stream.timestampColumn]),
              mgdl >= 20,
              mgdl <= 600,
              date <= now.addingTimeInterval(10 * 60) else {
            return nil
        }

        return LinxDirectReading(
            mgdl: mgdl,
            date: date,
            syncIdentifier: [
                "linx-db",
                stream.databasePath,
                stream.tableName,
                stream.identityColumn ?? "identity",
                stream.identityValue ?? "single",
                String(Int(date.timeIntervalSince1970))
            ].joined(separator: ":"),
            fingerprint: stream
        )
    }

    private func bestIdentityColumn(in row: LinxDirectDatabaseRow) -> String? {
        let candidates = row.values.keys.filter { key in
            let normalized = normalizeColumnName(key)
            return normalized.contains("wearer") ||
                normalized.contains("person") ||
                normalized.contains("patient") ||
                normalized.contains("profile") ||
                normalized.contains("user")
        }

        return candidates.sorted { identityScore($0) > identityScore($1) }.first
    }

    private func bestSensorColumn(in row: LinxDirectDatabaseRow) -> String? {
        row.values.keys.first { key in
            let normalized = normalizeColumnName(key)
            return normalized.contains("sensor") || normalized.contains("transmitter")
        }
    }

    private func bestValueColumn(in row: LinxDirectDatabaseRow) -> String? {
        row.values.keys
            .filter { numericValue(row.values[$0]).flatMap(normalizeGlucose) != nil }
            .sorted { valueScore($0) > valueScore($1) }
            .first
    }

    private func bestTimestampColumn(in row: LinxDirectDatabaseRow) -> String? {
        row.values.keys
            .filter { parseDate(row.values[$0]) != nil }
            .sorted { timestampScore($0) > timestampScore($1) }
            .first
    }

    private func valueScore(_ column: String) -> Int {
        let normalized = normalizeColumnName(column)
        if normalized == "sgv" || normalized == "bg" { return 100 }
        if normalized.contains("glucose") { return 90 }
        if normalized.contains("value") { return 40 }
        return 1
    }

    private func timestampScore(_ column: String) -> Int {
        let normalized = normalizeColumnName(column)
        if normalized == "timestamp" || normalized == "time" { return 100 }
        if normalized.contains("date") || normalized.contains("record") { return 70 }
        return 1
    }

    private func identityScore(_ column: String) -> Int {
        let normalized = normalizeColumnName(column)
        if normalized.contains("wearer") { return 100 }
        if normalized.contains("person") { return 90 }
        if normalized.contains("patient") { return 80 }
        if normalized.contains("profile") { return 70 }
        if normalized.contains("user") { return 60 }
        return 1
    }

    private func normalizeColumnName(_ column: String) -> String {
        column.lowercased().filter { $0.isLetter || $0.isNumber }
    }

    private func numericValue(_ value: AnyHashable?) -> Double? {
        switch value?.base {
        case let value as Double:
            return value
        case let value as Int:
            return Double(value)
        case let value as Int64:
            return Double(value)
        case let value as String:
            return Double(value.trimmingCharacters(in: .whitespacesAndNewlines))
        default:
            return nil
        }
    }

    private func stringValue(_ value: AnyHashable?) -> String? {
        switch value?.base {
        case let value as String:
            return value
        case let value as Int:
            return String(value)
        case let value as Int64:
            return String(value)
        case let value as Double:
            return String(value)
        default:
            return nil
        }
    }

    private func normalizeGlucose(_ value: Double) -> Int? {
        if (20...600).contains(value) {
            return Int(value.rounded())
        }
        if (1.1...33.3).contains(value) {
            return Int((value * 18.0182).rounded())
        }
        return nil
    }

    private func parseDate(_ value: AnyHashable?) -> Date? {
        guard let numeric = numericValue(value) else {
            return nil
        }

        switch numeric {
        case 100_000_000_000...:
            return Date(timeIntervalSince1970: numeric / 1000)
        case 1_000_000_000...:
            return Date(timeIntervalSince1970: numeric)
        default:
            return nil
        }
    }
}
```

- [ ] **Step 2: Run tests and verify they pass**

Run:

```bash
xcodebuild test -project Loop/Loop.xcodeproj -scheme Loop -destination 'platform=iOS Simulator,name=iPhone 16' -only-testing:LoopTests/LinxDirectDatabaseReaderTests
```

Expected: PASS for the three parser tests.

- [ ] **Step 3: Commit parser implementation**

```bash
git add Loop/Loop/Managers/LinxDirectDatabaseReader.swift Loop/Loop.xcodeproj/project.pbxproj
git commit -m "feat: parse LinX direct database streams"
```

---

### Task 3: Add Rejection Tests For Unsafe Rows

**Files:**
- Modify: `Loop/LoopTests/Managers/LinxDirectDatabaseReaderTests.swift`
- Modify: `Loop/Loop/Managers/LinxDirectDatabaseReader.swift`

- [ ] **Step 1: Add failing rejection tests**

Append to `LinxDirectDatabaseReaderTests`:

```swift
func testRejectsFutureOutOfRangeAndMissingTimestampRows() throws {
    let selected = LinxDirectStreamFingerprint(
        databasePath: "data.db",
        tableName: "glucose",
        valueColumn: "sgv",
        timestampColumn: "timestamp",
        identityColumn: "personId",
        identityValue: "rares",
        sensorIdentifierColumn: nil,
        sensorIdentifierValue: nil
    )
    let now = Date(timeIntervalSince1970: 1_779_612_300)
    let rows = [
        LinxDirectDatabaseRow(databasePath: "data.db", tableName: "glucose", values: ["personId": "rares", "timestamp": 1_779_612_000_000, "sgv": 110]),
        LinxDirectDatabaseRow(databasePath: "data.db", tableName: "glucose", values: ["personId": "rares", "timestamp": 1_779_620_000_000, "sgv": 111]),
        LinxDirectDatabaseRow(databasePath: "data.db", tableName: "glucose", values: ["personId": "rares", "timestamp": 1_779_612_000_000, "sgv": 900]),
        LinxDirectDatabaseRow(databasePath: "data.db", tableName: "glucose", values: ["personId": "rares", "sgv": 112]),
    ]

    let inspected = LinxDirectDatabaseReader().inspect(rows: rows)
    let samples = LinxDirectDatabaseReader().acceptedReadings(from: inspected, selectedStream: selected, now: now)

    XCTAssertEqual(samples.readings.map(\.mgdl), [110])
}

func testConvertsMmolToMgdl() throws {
    let rows = [
        LinxDirectDatabaseRow(databasePath: "data.db", tableName: "glucose", values: [
            "personId": "rares",
            "timestamp": 1_779_612_000_000,
            "glucose": 8.0
        ])
    ]

    let inspected = LinxDirectDatabaseReader().inspect(rows: rows)
    let samples = LinxDirectDatabaseReader().acceptedReadings(from: inspected, selectedStream: inspected.streams.first, now: Date(timeIntervalSince1970: 1_779_612_300))

    XCTAssertEqual(samples.readings.first?.mgdl, 144)
}
```

- [ ] **Step 2: Run tests and verify the new tests fail if behavior is missing**

Run:

```bash
xcodebuild test -project Loop/Loop.xcodeproj -scheme Loop -destination 'platform=iOS Simulator,name=iPhone 16' -only-testing:LoopTests/LinxDirectDatabaseReaderTests
```

Expected: FAIL if future/out-of-range/mmol behavior is not already covered.

- [ ] **Step 3: Implement missing rejection behavior**

Update `reading(from:matching:now:)` so it also rejects rows where a selected sensor id does not match:

```swift
guard stream.sensorIdentifierColumn.flatMap({ stringValue(row.values[$0]) }) == stream.sensorIdentifierValue else {
    return nil
}
```

Insert this guard after the identity check.

- [ ] **Step 4: Run tests and verify they pass**

Run:

```bash
xcodebuild test -project Loop/Loop.xcodeproj -scheme Loop -destination 'platform=iOS Simulator,name=iPhone 16' -only-testing:LoopTests/LinxDirectDatabaseReaderTests
```

Expected: PASS.

- [ ] **Step 5: Commit rejection behavior**

```bash
git add Loop/Loop/Managers/LinxDirectDatabaseReader.swift Loop/LoopTests/Managers/LinxDirectDatabaseReaderTests.swift
git commit -m "test: reject unsafe LinX direct rows"
```

---

### Task 4: Add SQLite Folder Snapshot Reader

**Files:**
- Modify: `Loop/Loop/Managers/LinxDirectDatabaseReader.swift`
- Modify: `Loop/LoopTests/Managers/LinxDirectDatabaseReaderTests.swift`

- [ ] **Step 1: Add failing SQLite fixture test**

Add `import SQLite3` at the top of `LinxDirectDatabaseReaderTests.swift`.

Append:

```swift
func testReadsSQLiteRowsFromFolderSnapshot() throws {
    let folder = URL(fileURLWithPath: NSTemporaryDirectory())
        .appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let database = folder.appendingPathComponent("data.db")
    var db: OpaquePointer?
    XCTAssertEqual(sqlite3_open(database.path, &db), SQLITE_OK)
    defer { sqlite3_close(db) }

    XCTAssertEqual(sqlite3_exec(db, "CREATE TABLE glucose (personId TEXT, timestamp INTEGER, sgv INTEGER)", nil, nil, nil), SQLITE_OK)
    XCTAssertEqual(sqlite3_exec(db, "INSERT INTO glucose VALUES ('rares', 1779612000000, 112)", nil, nil, nil), SQLITE_OK)
    XCTAssertEqual(sqlite3_exec(db, "INSERT INTO glucose VALUES ('flavia', 1779612000000, 95)", nil, nil, nil), SQLITE_OK)

    let rows = try LinxDirectDatabaseReader().rows(inFolder: folder)

    XCTAssertEqual(rows.count, 2)
    XCTAssertEqual(Set(rows.compactMap { $0.values["personId"] as? String }), ["rares", "flavia"])
}
```

- [ ] **Step 2: Run tests and verify compile fails**

Run:

```bash
xcodebuild test -project Loop/Loop.xcodeproj -scheme Loop -destination 'platform=iOS Simulator,name=iPhone 16' -only-testing:LoopTests/LinxDirectDatabaseReaderTests/testReadsSQLiteRowsFromFolderSnapshot
```

Expected: FAIL to compile with `value of type 'LinxDirectDatabaseReader' has no member 'rows'`.

- [ ] **Step 3: Implement read-only SQLite folder scanning**

Add `import SQLite3` to `LinxDirectDatabaseReader.swift`.

Add:

```swift
func rows(inFolder folderURL: URL) throws -> [LinxDirectDatabaseRow] {
    let files = try FileManager.default.contentsOfDirectory(
        at: folderURL,
        includingPropertiesForKeys: [.isRegularFileKey],
        options: [.skipsHiddenFiles]
    ).filter { isDatabaseFile($0) }

    return try files.flatMap { databaseURL in
        try rows(inDatabase: databaseURL, relativePath: databaseURL.lastPathComponent)
    }
}

private func isDatabaseFile(_ url: URL) -> Bool {
    let lowercased = url.lastPathComponent.lowercased()
    return lowercased.hasSuffix(".db") || lowercased.hasSuffix(".sqlite")
}

private func rows(inDatabase databaseURL: URL, relativePath: String) throws -> [LinxDirectDatabaseRow] {
    var database: OpaquePointer?
    guard sqlite3_open_v2(databaseURL.path, &database, SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX, nil) == SQLITE_OK, let database else {
        throw LinxDirectDatabaseError.openFailed(databaseURL.lastPathComponent)
    }
    defer { sqlite3_close(database) }

    let tableRows = try queryRows(database, sql: "SELECT name FROM sqlite_master WHERE type = 'table' AND name NOT LIKE 'sqlite_%'")
    let tableNames = tableRows.compactMap { $0["name"] as? String }

    return try tableNames.flatMap { tableName in
        let quoted = quoteIdentifier(tableName)
        let rows = try queryRows(database, sql: "SELECT * FROM \(quoted) ORDER BY rowid DESC LIMIT 1200")
        return rows.map { LinxDirectDatabaseRow(databasePath: relativePath, tableName: tableName, values: $0) }
    }
}

private func queryRows(_ database: OpaquePointer, sql: String) throws -> [[String: AnyHashable]] {
    var statement: OpaquePointer?
    guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
        throw LinxDirectDatabaseError.queryFailed(String(cString: sqlite3_errmsg(database)))
    }
    defer { sqlite3_finalize(statement) }

    var rows: [[String: AnyHashable]] = []
    while sqlite3_step(statement) == SQLITE_ROW {
        var row: [String: AnyHashable] = [:]
        for index in 0..<sqlite3_column_count(statement) {
            let columnName = String(cString: sqlite3_column_name(statement, index))
            switch sqlite3_column_type(statement, index) {
            case SQLITE_INTEGER:
                row[columnName] = Int64(sqlite3_column_int64(statement, index))
            case SQLITE_FLOAT:
                row[columnName] = sqlite3_column_double(statement, index)
            case SQLITE_TEXT:
                row[columnName] = String(cString: sqlite3_column_text(statement, index))
            default:
                break
            }
        }
        rows.append(row)
    }
    return rows
}

private func quoteIdentifier(_ identifier: String) -> String {
    "\"\(identifier.replacingOccurrences(of: "\"", with: "\"\""))\""
}

enum LinxDirectDatabaseError: Error, Equatable {
    case openFailed(String)
    case queryFailed(String)
}
```

- [ ] **Step 4: Run parser tests**

Run:

```bash
xcodebuild test -project Loop/Loop.xcodeproj -scheme Loop -destination 'platform=iOS Simulator,name=iPhone 16' -only-testing:LoopTests/LinxDirectDatabaseReaderTests
```

Expected: PASS.

- [ ] **Step 5: Commit SQLite reader**

```bash
git add Loop/Loop/Managers/LinxDirectDatabaseReader.swift Loop/LoopTests/Managers/LinxDirectDatabaseReaderTests.swift
git commit -m "feat: read LinX SQLite folder snapshots"
```

---

### Task 5: Persist Direct Database Configuration In The CGM Manager

**Files:**
- Modify: `Loop/Loop/Managers/LinxHealthCGMManager.swift`
- Test: `Loop/LoopTests/Managers/LinxDirectDatabaseReaderTests.swift`

- [ ] **Step 1: Add failing raw-state persistence test**

Append to `LinxDirectDatabaseReaderTests`:

```swift
func testDirectDatabaseConfigurationRoundTripsThroughRawState() throws {
    let selected = LinxDirectStreamFingerprint(
        databasePath: "data.db",
        tableName: "glucose",
        valueColumn: "sgv",
        timestampColumn: "timestamp",
        identityColumn: "personId",
        identityValue: "rares",
        sensorIdentifierColumn: nil,
        sensorIdentifierValue: nil
    )

    let manager = LinxHealthCGMManager()
    manager.configureDirectDatabaseForTesting(
        folderBookmark: Data([1, 2, 3]),
        folderName: "LinX",
        selectedStream: selected
    )

    let restored = try XCTUnwrap(LinxHealthCGMManager(rawState: manager.rawState))

    XCTAssertEqual(restored.directDatabaseConfigurationForTesting?.folderBookmark, Data([1, 2, 3]))
    XCTAssertEqual(restored.directDatabaseConfigurationForTesting?.folderName, "LinX")
    XCTAssertEqual(restored.directDatabaseConfigurationForTesting?.selectedStream, selected)
}
```

- [ ] **Step 2: Run test and verify it fails**

Run:

```bash
xcodebuild test -project Loop/Loop.xcodeproj -scheme Loop -destination 'platform=iOS Simulator,name=iPhone 16' -only-testing:LoopTests/LinxDirectDatabaseReaderTests/testDirectDatabaseConfigurationRoundTripsThroughRawState
```

Expected: FAIL to compile because the manager has no direct database configuration API.

- [ ] **Step 3: Add configuration state**

In `LinxHealthCGMManager.swift`, add keys near the existing raw-state keys:

```swift
private static let directDatabaseFolderBookmarkKey = "directDatabaseFolderBookmark"
private static let directDatabaseFolderNameKey = "directDatabaseFolderName"
private static let directDatabaseSelectedStreamKey = "directDatabaseSelectedStream"
```

Add stored properties:

```swift
private var directDatabaseFolderBookmark: Data?
private var directDatabaseFolderName: String?
private var directDatabaseSelectedStream: LinxDirectStreamFingerprint?
```

Add to `rawState`:

```swift
if let directDatabaseFolderBookmark {
    state[Self.directDatabaseFolderBookmarkKey] = directDatabaseFolderBookmark
}
if let directDatabaseFolderName {
    state[Self.directDatabaseFolderNameKey] = directDatabaseFolderName
}
if let directDatabaseSelectedStream,
   let encoded = try? JSONEncoder().encode(directDatabaseSelectedStream) {
    state[Self.directDatabaseSelectedStreamKey] = encoded
}
```

Initialize these fields in `init()`:

```swift
self.directDatabaseFolderBookmark = nil
self.directDatabaseFolderName = nil
self.directDatabaseSelectedStream = nil
```

Restore them in `init?(rawState:)`:

```swift
self.directDatabaseFolderBookmark = rawState[Self.directDatabaseFolderBookmarkKey] as? Data
self.directDatabaseFolderName = rawState[Self.directDatabaseFolderNameKey] as? String
if let streamData = rawState[Self.directDatabaseSelectedStreamKey] as? Data {
    self.directDatabaseSelectedStream = try? JSONDecoder().decode(LinxDirectStreamFingerprint.self, from: streamData)
} else {
    self.directDatabaseSelectedStream = nil
}
```

Add testing helpers:

```swift
#if DEBUG
struct LinxDirectDatabaseConfigurationForTesting: Equatable {
    let folderBookmark: Data?
    let folderName: String?
    let selectedStream: LinxDirectStreamFingerprint?
}

var directDatabaseConfigurationForTesting: LinxDirectDatabaseConfigurationForTesting? {
    LinxDirectDatabaseConfigurationForTesting(
        folderBookmark: directDatabaseFolderBookmark,
        folderName: directDatabaseFolderName,
        selectedStream: directDatabaseSelectedStream
    )
}

func configureDirectDatabaseForTesting(
    folderBookmark: Data,
    folderName: String,
    selectedStream: LinxDirectStreamFingerprint
) {
    directDatabaseFolderBookmark = folderBookmark
    directDatabaseFolderName = folderName
    directDatabaseSelectedStream = selectedStream
}
#endif
```

- [ ] **Step 4: Run the persistence test**

Run:

```bash
xcodebuild test -project Loop/Loop.xcodeproj -scheme Loop -destination 'platform=iOS Simulator,name=iPhone 16' -only-testing:LoopTests/LinxDirectDatabaseReaderTests/testDirectDatabaseConfigurationRoundTripsThroughRawState
```

Expected: PASS.

- [ ] **Step 5: Commit state persistence**

```bash
git add Loop/Loop/Managers/LinxHealthCGMManager.swift Loop/LoopTests/Managers/LinxDirectDatabaseReaderTests.swift
git commit -m "feat: persist LinX direct database configuration"
```

---

### Task 6: Wire Direct Database Fetch Into CGM Runtime

**Files:**
- Modify: `Loop/Loop/Managers/LinxHealthCGMManager.swift`

- [ ] **Step 1: Add direct fetch branch**

In `fetchNewDataIfNeeded(_:)`, before `fetchHealthKitSamples`, add:

```swift
if self.directDatabaseFolderBookmark != nil {
    self.fetchDirectDatabaseSamples { result in
        self.processQueue.async {
            self.isFetching = false

            if case .success(let samples) = result, let latest = samples.last {
                self.latestQuantity = latest.quantity
                self.latestDate = latest.date
                self.latestTrend = latest.trend
                self.latestTrendRate = latest.trendRate
                self.latestDevice = latest.device
                self.notifyStatusUpdated()
            }

            self.delegateQueue.async {
                switch result {
                case .success(let samples):
                    completion(samples.isEmpty ? .noData : .newData(samples))
                case .failure(let error):
                    completion(.error(error))
                }
            }
        }
    }
    return
}
```

- [ ] **Step 2: Add bookmark resolution and sample conversion**

Add methods to `LinxHealthCGMManager`:

```swift
private func fetchDirectDatabaseSamples(completion: @escaping (Result<[NewGlucoseSample], Error>) -> Void) {
    guard let bookmark = directDatabaseFolderBookmark,
          let selectedStream = directDatabaseSelectedStream else {
        completion(.success([]))
        return
    }

    var isStale = false
    do {
        let folderURL = try URL(
            resolvingBookmarkData: bookmark,
            options: [.withoutUI],
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        )
        guard !isStale else {
            completion(.failure(LinxHealthCGMError.directDatabaseBookmarkStale))
            return
        }

        let didAccess = folderURL.startAccessingSecurityScopedResource()
        defer {
            if didAccess {
                folderURL.stopAccessingSecurityScopedResource()
            }
        }

        let reader = LinxDirectDatabaseReader()
        let rows = try reader.rows(inFolder: folderURL)
        let inspection = reader.inspect(rows: rows)
        let accepted = reader.acceptedReadings(from: inspection, selectedStream: selectedStream, now: Date())

        switch accepted.decision {
        case .accepted, .noData:
            completion(.success(Self.newGlucoseSamples(fromDirectReadings: accepted.readings)))
        case .requiresStreamSelection, .ambiguousSource:
            completion(.success([]))
        }
    } catch {
        completion(.failure(error))
    }
}

private static func newGlucoseSamples(fromDirectReadings readings: [LinxDirectReading]) -> [NewGlucoseSample] {
    readings.enumerated().map { index, reading in
        let previous = index > 0 ? readings[index - 1] : nil
        let trendRate: Double?
        if let previous {
            let minutes = reading.date.timeIntervalSince(previous.date) / 60
            trendRate = minutes >= 1 ? Double(reading.mgdl - previous.mgdl) / minutes : nil
        } else {
            trendRate = nil
        }

        return NewGlucoseSample(
            date: reading.date,
            quantity: HKQuantity(unit: .milligramsPerDeciliter, doubleValue: Double(reading.mgdl)),
            condition: nil,
            trend: trend(for: trendRate),
            trendRate: trendRate.map { HKQuantity(unit: .milligramsPerDeciliterPerMinute, doubleValue: $0) },
            isDisplayOnly: false,
            wasUserEntered: false,
            syncIdentifier: reading.syncIdentifier,
            device: defaultDevice
        )
    }
}
```

Add `case directDatabaseBookmarkStale` to `LinxHealthCGMError`:

```swift
case directDatabaseBookmarkStale
```

Add error text:

```swift
case .directDatabaseBookmarkStale:
    return "The saved LinX folder permission expired. Re-select the LinX folder."
```

- [ ] **Step 3: Build Loop to catch compile issues**

Run:

```bash
xcodebuild build -project Loop/Loop.xcodeproj -scheme Loop -destination 'generic/platform=iOS'
```

Expected: BUILD SUCCEEDED.

- [ ] **Step 4: Commit runtime fetch branch**

```bash
git add Loop/Loop/Managers/LinxHealthCGMManager.swift
git commit -m "feat: fetch LinX direct database samples"
```

---

### Task 7: Add Setup UI For Folder Selection And Stream Selection

**Files:**
- Modify: `Loop/Loop/Managers/LinxHealthCGMManager.swift`

- [ ] **Step 1: Add document picker support**

Change the view controller declaration:

```swift
private final class LinxHealthCGMInfoViewController: UIViewController, UIDocumentPickerDelegate
```

Add a button property:

```swift
private let chooseDirectDatabaseFolderButton = UIButton(type: .system)
```

In `viewDidLoad`, configure and add it before diagnostics:

```swift
chooseDirectDatabaseFolderButton.setTitle("Choose LinX Folder", for: .normal)
chooseDirectDatabaseFolderButton.titleLabel?.font = .preferredFont(forTextStyle: .headline)
chooseDirectDatabaseFolderButton.addTarget(self, action: #selector(chooseDirectDatabaseFolderTapped), for: .touchUpInside)
stackView.addArrangedSubview(chooseDirectDatabaseFolderButton)
```

Add:

```swift
@objc private func chooseDirectDatabaseFolderTapped() {
    let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.folder], asCopy: false)
    picker.delegate = self
    picker.allowsMultipleSelection = false
    present(picker, animated: true)
}

func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
    guard let folderURL = urls.first else {
        return
    }

    do {
        let bookmark = try folderURL.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
        cgmManager.setDirectDatabaseFolder(bookmark: bookmark, folderName: folderURL.lastPathComponent)
        refreshDiagnostics()
    } catch {
        presentHealthKitError(error)
    }
}
```

Add manager method:

```swift
fileprivate func setDirectDatabaseFolder(bookmark: Data, folderName: String) {
    directDatabaseFolderBookmark = bookmark
    directDatabaseFolderName = folderName
    directDatabaseSelectedStream = nil
    notifyStatusUpdated()
}
```

- [ ] **Step 2: Add stream diagnostics in the existing diagnostics text**

In `refreshDiagnosticSnapshot`, include direct database diagnostics when `directDatabaseFolderBookmark` is set by calling a new method:

```swift
fileprivate func refreshDirectDatabaseDiagnostics(completion: @escaping (String) -> Void) {
    guard let bookmark = directDatabaseFolderBookmark else {
        completion("Direct database: no LinX folder selected")
        return
    }

    var isStale = false
    do {
        let folderURL = try URL(resolvingBookmarkData: bookmark, options: [.withoutUI], relativeTo: nil, bookmarkDataIsStale: &isStale)
        guard !isStale else {
            completion("Direct database: saved folder permission expired")
            return
        }
        let didAccess = folderURL.startAccessingSecurityScopedResource()
        defer {
            if didAccess {
                folderURL.stopAccessingSecurityScopedResource()
            }
        }
        let reader = LinxDirectDatabaseReader()
        let inspection = reader.inspect(rows: try reader.rows(inFolder: folderURL))
        let streamLines = inspection.streams.map { stream in
            [
                stream.identityValue ?? "single stream",
                stream.databasePath,
                stream.tableName,
                stream.identityColumn ?? "no identity column"
            ].joined(separator: " | ")
        }
        completion((["Direct database streams: \(inspection.streams.count)"] + streamLines).joined(separator: "\n"))
    } catch {
        completion("Direct database error: \(error.localizedDescription)")
    }
}
```

In `refreshDiagnostics()`, after the HealthKit snapshot returns, append the direct diagnostics:

```swift
self.cgmManager.refreshDirectDatabaseDiagnostics { directText in
    DispatchQueue.main.async {
        self.diagnosticsLabel.text = [snapshot.formattedDescription, directText].joined(separator: "\n\n")
    }
}
```

- [ ] **Step 3: Add stream selection action**

Add a property:

```swift
private var latestDirectStreams: [LinxDirectStreamFingerprint] = []
```

When direct diagnostics loads, store `inspection.streams`.

Add button:

```swift
private let selectDirectStreamButton = UIButton(type: .system)
```

Configure:

```swift
selectDirectStreamButton.setTitle("Select LinX Stream", for: .normal)
selectDirectStreamButton.titleLabel?.font = .preferredFont(forTextStyle: .headline)
selectDirectStreamButton.addTarget(self, action: #selector(selectDirectStreamTapped), for: .touchUpInside)
stackView.addArrangedSubview(selectDirectStreamButton)
```

Add:

```swift
@objc private func selectDirectStreamTapped() {
    let alert = UIAlertController(title: "Select LinX Stream", message: "Choose your own LinX stream only.", preferredStyle: .actionSheet)
    latestDirectStreams.forEach { stream in
        let title = stream.identityValue ?? "\(stream.databasePath) / \(stream.tableName)"
        alert.addAction(UIAlertAction(title: title, style: .default) { [weak self] _ in
            self?.cgmManager.setSelectedDirectDatabaseStream(stream)
            self?.refreshDiagnostics()
        })
    }
    alert.addAction(UIAlertAction(title: "Cancel", style: .cancel))
    present(alert, animated: true)
}
```

Add manager method:

```swift
fileprivate func setSelectedDirectDatabaseStream(_ stream: LinxDirectStreamFingerprint) {
    directDatabaseSelectedStream = stream
    notifyStatusUpdated()
}
```

- [ ] **Step 4: Build Loop**

Run:

```bash
xcodebuild build -project Loop/Loop.xcodeproj -scheme Loop -destination 'generic/platform=iOS'
```

Expected: BUILD SUCCEEDED.

- [ ] **Step 5: Commit setup UI**

```bash
git add Loop/Loop/Managers/LinxHealthCGMManager.swift
git commit -m "feat: configure LinX direct database source"
```

---

### Task 8: Rename And Enable LinX Background Refresh

**Files:**
- Modify: `Loop/Loop/Managers/DeviceDataManager.swift`
- Modify: `Loop/Loop/Managers/LoopAppManager.swift`
- Modify: `Loop/Loop/Info.plist`

- [ ] **Step 1: Replace simulator identifiers**

In `DeviceDataManager.swift`, replace:

```swift
linxSimulatorAppRefreshBackgroundTaskIdentifier
linxSimulatorBackgroundTaskIdentifier
linxSimulatorBackgroundRefreshInterval
```

with:

```swift
linxDirectAppRefreshBackgroundTaskIdentifier
linxDirectBackgroundTaskIdentifier
linxDirectBackgroundRefreshInterval
```

Use identifiers:

```swift
"com.loopkit.background-task.linx-direct.app-refresh"
"com.loopkit.background-task.linx-direct.refresh"
```

- [ ] **Step 2: Gate background refresh on direct database configuration**

Add to `LinxHealthCGMManager`:

```swift
var directDatabaseBackgroundRefreshEnabled: Bool {
    directDatabaseFolderBookmark != nil && directDatabaseSelectedStream != nil
}
```

Update `scheduleLinxSimulatorBackgroundTask` into `scheduleLinxDirectBackgroundTask`:

```swift
guard let linxManager = cgmManager as? LinxHealthCGMManager, linxManager.directDatabaseBackgroundRefreshEnabled else {
    return
}
```

Update `refreshLinxSimulatorData` into `refreshLinxDirectData`, removing simulator-only debug guards.

- [ ] **Step 3: Register renamed handlers**

In `LoopAppManager.swift`, replace simulator registration calls with:

```swift
if DeviceDataManager.registerLinxDirectAppRefreshBackgroundTask({ self.deviceDataManager?.handleLinxDirectAppRefreshBackgroundTask($0) }) {
    log.debug("LinX direct app refresh background task registered")
} else {
    log.error("LinX direct app refresh background task not registered")
}

if DeviceDataManager.registerLinxDirectBackgroundTask({ self.deviceDataManager?.handleLinxDirectBackgroundTask($0) }) {
    log.debug("LinX direct refresh background task registered")
} else {
    log.error("LinX direct refresh background task not registered")
}
```

Update scheduling:

```swift
deviceDataManager?.scheduleLinxDirectBackgroundTask()
```

- [ ] **Step 4: Update Info.plist permitted identifiers**

Replace the simulator task identifiers in `Loop/Loop/Info.plist`:

```xml
<string>com.loopkit.background-task.linx-direct.app-refresh</string>
<string>com.loopkit.background-task.linx-direct.refresh</string>
```

- [ ] **Step 5: Build Loop**

Run:

```bash
xcodebuild build -project Loop/Loop.xcodeproj -scheme Loop -destination 'generic/platform=iOS'
```

Expected: BUILD SUCCEEDED.

- [ ] **Step 6: Commit background refresh**

```bash
git add Loop/Loop/Managers/DeviceDataManager.swift Loop/Loop/Managers/LoopAppManager.swift Loop/Loop/Info.plist
git commit -m "feat: refresh LinX direct database in background"
```

---

### Task 9: Validate With Real LinX Database Snapshot

**Files:**
- User-provided: copied LinX folder snapshot containing `data.db`, `data.db-wal`, `data.db-shm`
- Modify only if the current parser misses the inspected schema: `Loop/Loop/Managers/LinxDirectDatabaseReader.swift`
- Modify only if the current parser misses the inspected schema: `Loop/LoopTests/Managers/LinxDirectDatabaseReaderTests.swift`

- [ ] **Step 1: Copy a fresh LinX folder from the phone to local Mac**

Expected local folder example:

```text
/Users/raresn/Downloads/LinX-current/
  data.db
  data.db-wal
  data.db-shm
```

- [ ] **Step 2: Inspect schema using sqlite3**

Run:

```bash
sqlite3 /Users/raresn/Downloads/LinX-current/data.db ".tables"
sqlite3 /Users/raresn/Downloads/LinX-current/data.db "SELECT name, sql FROM sqlite_master WHERE type='table' ORDER BY name;"
```

Expected: output identifies tables with glucose rows and identity fields. If no wearer, person, patient, profile, user, sensor, or transmitter field is visible, stop here and do not enable direct database mode for Loop dosing-facing use.

- [ ] **Step 3: Record the real schema decision**

Create `/private/tmp/linx-current-schema-notes.txt` with the inspected values:

```text
database: data.db
glucose table: <write exact table name found by sqlite3>
glucose value column: <write exact value column found by sqlite3>
timestamp column: <write exact timestamp column found by sqlite3>
identity column: <write exact wearer/person/patient/profile/user/sensor/transmitter column found by sqlite3>
identity values observed: <write exact values seen for Rares, Flavia, Cornel>
```

This notes file is a local validation artifact and should not be committed if it includes personal names or medical data.

- [ ] **Step 4: Add a real-shape unit test only if parser heuristics need tightening**

If the existing parser does not detect the exact schema recorded in `/private/tmp/linx-current-schema-notes.txt`, add one red test to `Loop/LoopTests/Managers/LinxDirectDatabaseReaderTests.swift` using those exact names. The test must assert that the inspected streams include exactly the three observed identities and that the user's chosen identity can be selected.

If the existing parser already detects the schema correctly, skip this step and do not add a test containing personal values.

- [ ] **Step 5: Run parser tests**

Run:

```bash
xcodebuild test -project Loop/Loop.xcodeproj -scheme Loop -destination 'platform=iOS Simulator,name=iPhone 16' -only-testing:LoopTests/LinxDirectDatabaseReaderTests
```

Expected: PASS.

- [ ] **Step 6: Commit real-schema parser adjustment if code changed**

```bash
git add Loop/Loop/Managers/LinxDirectDatabaseReader.swift Loop/LoopTests/Managers/LinxDirectDatabaseReaderTests.swift
git commit -m "test: validate LinX direct reader against current schema"
```

If no code changed, do not create a commit.

---

### Task 10: Device Build And Manual Safety Verification

**Files:**
- No source changes unless verification finds defects.

- [ ] **Step 1: Build for the connected iPhone**

Run:

```bash
xcodebuild build -project Loop/Loop.xcodeproj -scheme Loop -destination 'generic/platform=iOS'
```

Expected: BUILD SUCCEEDED.

- [ ] **Step 2: Install with existing device workflow**

Use the same `xcrun devicectl` install flow already used for the Loop app in this workspace.

Expected: app launches and existing Loop state is preserved.

- [ ] **Step 3: Manual setup verification**

On iPhone:

1. Open Loop.
2. Open CGM settings.
3. Select LinX.
4. Choose the LinX folder in Files.
5. Confirm diagnostics show three streams.
6. Select the stream that corresponds to the user's own LinX sensor.
7. Confirm diagnostics show the selected stream.

- [ ] **Step 4: Manual data safety verification**

On iPhone:

1. Compare latest Loop LinX reading with the user's own value in LinX.
2. Confirm Loop does not show Flavia's value.
3. Confirm Loop does not show Cornel's value.
4. Wait for the next LinX value.
5. Confirm Loop updates only to the user's own stream.

- [ ] **Step 5: Keep Loop conservative during validation**

Before relying on readings for automated dosing, run the direct database source in a validation period and compare readings against the LinX app. Do not remove HealthKit fallback in this task.

- [ ] **Step 6: Commit verification fixes if needed**

If any defect is found, write a failing test first, fix it, then:

```bash
git add Loop/Loop/Managers/LinxDirectDatabaseReader.swift Loop/Loop/Managers/LinxHealthCGMManager.swift Loop/LoopTests/Managers/LinxDirectDatabaseReaderTests.swift
git commit -m "fix: harden LinX direct database selection"
```

---

## Self-Review

- Spec coverage: The plan covers parser isolation, stream identity, runtime rejection rules, direct folder configuration, background refresh, UI selection, and real-schema validation.
- Specificity scan: The implementation tasks have concrete files, commands, and code. Task 9 is intentionally a validation dependency on a real LinX database snapshot, because the actual identity column cannot be invented safely.
- Type consistency: `LinxDirectDatabaseReader`, `LinxDirectDatabaseRow`, `LinxDirectStreamFingerprint`, and `LinxDirectReading` are introduced before use by manager and tests.
- Safety check: No task accepts glucose into Loop without a selected stream when multiple streams are present.
