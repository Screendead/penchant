---
name: release
description: Version numbers, build numbers and cutting a release of the tracker app (CHANGELOG, version bump, Release workflow). Use when building an IPA, bumping the version, or releasing.
---

`MARKETING_VERSION` in `project.yml` is the user-facing semantic version (0.x until the first App Store release; above
the Flutter app's 0.2.0); `CURRENT_PROJECT_VERSION` there is a placeholder. The build number of any installed build is
the commit count on HEAD, which on this branch is above every Flutter build's (the Flutter app counted master's commits
the same way). Installed builds take both from `tools/build-version.sh`, never by hand; a setting on xcodebuild's command
line reaches the app, the extensions and the Watch app alike:

```bash
tools/archive-device.sh                    # archive for a generic iPhone, export for development, check it; installs nothing
tools/build-version.sh xcodebuild archive ...  # appends MARKETING_VERSION=0.3.0 CURRENT_PROJECT_VERSION=4078 (needs full history)
tools/build-version.sh                     # no arguments: prints the two settings
```

To release: add the PR lines under `## [Unreleased]` in `CHANGELOG.md` as you go; in a release PR bump `version:`,
rename that section to `## [X.Y.Z] - <date>`, and merge. Then run the Release workflow
(`gh workflow run release.yml --repo Screendead/penchant`) on `master`: it re-runs the checks, tags `vX.Y.Z` and
publishes that changelog section as the release notes (`tools/changelog-section.sh X.Y.Z` prints it). It refuses a
version that already has a release. The app shows `version (build)` under Settings > About.
