# FieldSync architecture

## Boundaries

| Location | Responsibility |
| --- | --- |
| `lib/main.dart` and `app/theme.dart` | Bootstrap, two go_router routes, theme and system appearance |
| `features/visits/presentation` | Dashboard, editor, sheets and accessible state labels |
| `features/visits/application/providers.dart` | Riverpod wiring, lifecycle, draft ownership, filters and appearance |
| `features/visits/application/sync.dart` | Serialized delivery, scheduling and error classification |
| `features/visits/domain/visit.dart` | Immutable Visit and Draft, stable outcome codes, VisitRepository and Remote contracts |
| `features/visits/data` | DriftVisits implements the queue and day query. DemoRemote implements PUT semantics |
| `core/database.dart` and `core/photos.dart` | SQLite tables, file validation and housekeeping |

Paths in the table are relative to lib unless already qualified. Services.open constructs two Drift connections using background isolates. Riverpod owns the shared services and coordinator. The editor owns the text controllers and the auto-disposed form model owns the draft photo. The UI submits through the model. It never executes SQL.

## Authoritative data

Database files live in application support. The schema starts at version 1. LocalDb contains visits and a theme preference. The remote demo file contains only receipts. The dashboard watches a half-open interval between consecutive local midnights expressed in epoch milliseconds. A timer refreshes the date at midnight. Resume recalculates it for clock and zone changes. The queue spans all dates.

A save validates the draft, checks any photo, generates a UUID and inserts one row. SQLite commits before the editor reports success. Drift updates the current day stream and Riverpod derives counters independently of the active filter. A stalled API cannot hold the form open.

### Schema evolution

Update table declarations and bump schemaVersion together. Add explicit version steps to onUpgrade, export schema snapshots and test a populated prior file before distributing an upgrade. Version 1 has no previous FieldSync version. Unsupported upgrades fail closed. Never delete the database to recover from a migration error. FieldVisit uses another application ID and storage sandbox.

## Queue and scheduling

The worker receives save, manual action, reconnect, resume and timer signals. A shared future and a rerun flag serialize bursts. Claiming the oldest eligible row and marking it syncing happen inside a single transaction. A timestamp tie uses SQLite row ID. Upload I/O follows the commit. Completion is conditional on the syncing state. Startup resets interrupted claims. On local worker errors a recovery attempt is scheduled after ten seconds.

A timeout or temporary error increments retryCount and persists the next eligible instant. One timer follows the earliest deadline. Failed rows wait for manual retry. When the coordinator is offline it makes no new claims. A request already started can finish. Pausing stops new work, and there is no terminated-app worker. The 12-second timeout cannot cancel an already accepted write, so idempotency remains essential.

## Attachments

ImagePicker requests an image bounded to 1600 pixels per axis with quality 80 where supported. The app decodes a thumbnail to check readability, rejects empty or oversized files above 12 MiB, and writes a unique relative .img file under photos/. The original gallery item remains user-owned. Replacement and draft disposal remove uncommitted copies. On startup only unreferenced managed files are removed. Android lost-data retrieval can reopen a recovered photo. Unsaved text is not crash-persistent.

SQLite and the filesystem cannot commit atomically. A crash before insertion may leave an orphan for the next startup. A missing or corrupt committed photo prevents a fresh acknowledgment and leaves the visit available locally. Repairing a saved attachment is a future workflow.

## Remote boundary and privacy

DemoRemote inserts payload and optional image bytes together under the immutable UUID. An existing UUID returns success. Lost-ack simulation throws after persistence. The demonstration keeps a second photo copy on this device. No HTTP, external storage service or credentials are involved. The private sandbox is not application-level encryption. Structured logs contain outcome, attempt or exception category only.

To deploy a real backend, implement Remote.put over authenticated HTTPS, persist an idempotent UUID and attachment manifest atomically, and acknowledge only durable acceptance. Map rate limits and Retry-After to DeliveryError, transient transport errors to retry and invalid data to permanent rejection. Add retention, authentication, encryption and consent requirements before collecting real shop data.
