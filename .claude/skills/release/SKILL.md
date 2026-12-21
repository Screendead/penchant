---
name: release
description: Version and build numbers of the Swift app, and archiving a device build. Use when building for a device, bumping the version, or asked about a release.
---

`MARKETING_VERSION` in `project.yml` is the user-facing semantic version (0.x until the first App Store release; above
the Flutter app's 0.2.0); `CURRENT_PROJECT_VERSION` there is a placeholder. Installed builds take both from
`tools/build-version.sh`, never by hand: the build number is the commit count on HEAD, above every Flutter build's, and
a setting on xcodebuild's command line reaches the app, the extensions and the Watch app alike.

```bash
tools/archive-device.sh                    # archive for a generic iPhone, export for development, check it; installs nothing
tools/build-version.sh xcodebuild archive ...  # appends MARKETING_VERSION and CURRENT_PROJECT_VERSION (needs full history)
tools/build-version.sh                     # no arguments: prints the two settings
```

To bump the version, change `MARKETING_VERSION` in `project.yml` in a PR. `rebuild` has no release workflow yet:
`master`'s `release.yml` reads the Flutter app's `pubspec.yaml`, so nothing tags a Swift release or publishes its
notes. Add lines under `## [Unreleased]` in `CHANGELOG.md` as you go. The app shows `version (build)` under
Settings > About.
