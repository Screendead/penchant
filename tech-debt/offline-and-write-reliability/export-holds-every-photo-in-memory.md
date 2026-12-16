# Export holds every coach photo in memory at once

**Severity:** medium

The export builds the whole file in memory, photos included. A very large photo collection could make the export fail on the device, and the person then has no export at all.

## Evidence

- `lib/account/export.dart:123` — every `coachPhotos` document's JPEG joins the export in one pass
