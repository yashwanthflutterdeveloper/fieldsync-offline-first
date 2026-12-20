# Engineering decisions

| Context | Choice | Trade-off |
| --- | --- | --- |
| Shops have intermittent service | Confirm the local commit first | Server visibility is eventual |
| Lists change while uploads finish | Drift over SQLite with watched queries | Generated files and a build step for schema changes |
| Several widgets consume one queue | Riverpod owns one coordinator and injectable services | Scope and disposal must be tested |
| A response can disappear after commit | Generate a UUID before insert and reuse it for each PUT | The backend must enforce uniqueness |
| Visits are immutable in this release | Keep delivery state on the visit | Multiple pending edits would justify a versioned outbox |
| Restart interrupts timers | Persist retry metadata and restore stale claims | The scheduler needs a foreground event after termination |
| Persistent outage | Six attempts, then manual retry | An agent may need to intervene |
| Reproducible evaluation | Local second database with a unique key and actual photo bytes | No transport, server security or real network latency testing |
| Battery and platform constraints | Foreground worker with a single deadline timer | No delivery guarantee while suspended |
| Field agents make repeated entries | Two routes, modal details and appearance controls | History and editing would need more navigation |
| Photos can be large | Relative private files with startup cleanup | File and row changes are separate operations |
| Reviewers need quick setup | Commit Drift output and pubspec.lock, regenerate in CI | Changes to generated code must be reviewed |
| Offline typography | Platform fonts and a bundled icon | Text metrics vary across operating systems |
