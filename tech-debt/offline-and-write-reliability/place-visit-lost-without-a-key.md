# A place visit reported while no journal key is loaded is lost if the process ends

**Severity:** low

Visits are sealed with the journal key. A visit the system reports while no key is loaded waits in memory, and is lost if the process ends first.

## Evidence

- `docs/architecture/insights.md:193`
