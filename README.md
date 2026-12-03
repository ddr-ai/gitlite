# gitlite

An iOS app (SwiftUI) that manages your GitHub repositories from your iPhone:

- **Repository list** — every repo on your account, auto-refreshing every 30 s so new repos appear automatically (plus pull-to-refresh and search).
- **Create / delete** — create a new repository from the `+` button, delete any repo from its detail screen (with confirmation).
- **Artifacts** — per-repo screen listing workflow artifacts and release assets; tap the download button to store them directly in the iPhone Files app (e.g. the `gitlite.ipa` produced by CI). Downloads are written to the app's Documents folder, which is exposed to Files via `UIFileSharingEnabled`/`LSSupportsOpeningDocumentsInPlace` in `Info.plist` — required because sideloaded apps (e-sign etc.) are otherwise not allowed to save to Files; a share sheet ("Save to Files") is also offered.
- **GitHub Actions** — per-repo view of all workflow runs (auto-refreshing while a run is in progress), drill into jobs and read full logs with error lines highlighted and searchable.
- **Self-hosting build** — a GitHub Actions workflow (`build-ipa.yml`) builds an IPA of this app on a macOS runner and uploads it as the `gitlite-ipa` artifact, ready to sideload with a signing app such as e-sign.

## Setup

1. Open `gitlite.xcodeproj` in Xcode 15+ and run on a device or simulator (iOS 16+).
2. Create a GitHub Personal Access Token (classic) with scopes `repo`, `workflow`, `actions:read` at https://github.com/settings/tokens.
3. In the app, open **Settings** and paste the token. It is stored only in the device Keychain.

## Building the IPA with GitHub Actions

The workflow `.github/workflows/build-ipa.yml` runs on every push to `main` and can also be triggered manually (**Actions → Build IPA → Run workflow**). It archives the app on a `macos-14` runner with manual signing and uploads `gitlite.ipa` as an artifact.

Required repository secrets (**Settings → Secrets and variables → Actions**):

| Secret | Description |
| --- | --- |
| `SIGNING_CERT_P12_BASE64` | Base64 of your Apple Development signing certificate exported as `.p12` (`base64 -i cert.p12`) |
| `SIGNING_CERT_PASSWORD` | Password of that `.p12` |
| `PROVISIONING_PROFILE_BASE64` | Base64 of the development `.mobileprovision` for bundle id `com.gitlite.app` |
| `PROVISIONING_PROFILE_NAME` | Name of that provisioning profile |
| `APPLE_TEAM_ID` | Your Apple Developer team ID |

Then download the `gitlite-ipa` artifact from the workflow run and sideload `gitlite.ipa` on your iPhone with e-sign (or Scarlet/AltStore).

## Project layout

```
gitlite.xcodeproj/     Xcode project (app + unit-test targets)
gitlite/               SwiftUI sources (API client, view models, views)
gitliteTests/          Model decoding tests
.github/workflows/    IPA build workflow
```
