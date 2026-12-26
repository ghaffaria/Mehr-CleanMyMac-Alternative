# Mehr

Mehr is a local macOS care utility inspired by CleanMyMac. It reviews storage, cleanup candidates, applications, privacy settings, and live system status, then waits for an explicit confirmation before anything moves to the Trash.

The app is named after Mehr, the Iranian yazata of light and covenant. Each module uses an Iranian myth or yazata name, and the subtitle under that name says what the module does.

| Module | Name | Role |
| --- | --- | --- |
| Smart Care | Soroush | Live status of this Mac |
| Cleanup | Anahita | Caches, logs, and developer junk |
| Protection | Bahram | Privacy and local security review |
| Performance | Vayu | Login items, processes, and maintenance |
| Applications | Jamshid | Uninstall apps and review leftovers |
| My Clutter | Zamyad | Large, old, duplicate, and leftover files |
| Space Lens | Khorshid | Visual storage map |
| My Tools | Kaveh | Network checks and small utilities |
| My Activity | Zurvan | History of scans and cleanups |

Developer: [Alireza Ghaffari](https://github.com/ghaffaria)

Current version: 0.17.5

## Screenshots

File lists in these screenshots come from a sample folder created for documentation. They do not show a personal home folder. Live gauges, disk capacity, and Full Disk Access status reflect the Mac used to capture the window. Network addresses in the Kaveh screenshot are documentation placeholders.

| Soroush | Anahita |
| --- | --- |
| ![Soroush live dashboard](docs/screenshots/soroush.png) | ![Anahita landing screen](docs/screenshots/anahita-landing.png) |

![Anahita scan summary from a sample folder](docs/screenshots/anahita-scan.png)

| Khorshid | Jamshid |
| --- | --- |
| ![Khorshid storage map of a sample folder](docs/screenshots/khorshid.png) | ![Jamshid application summary from a sample folder](docs/screenshots/jamshid-scan.png) |

| Zamyad | Vayu |
| --- | --- |
| ![Zamyad clutter summary from a sample folder](docs/screenshots/zamyad-scan.png) | ![Vayu performance summary from a sample folder](docs/screenshots/vayu-scan.png) |

| Bahram | Zurvan |
| --- | --- |
| ![Bahram protection summary](docs/screenshots/bahram-scan.png) | ![Zurvan activity history from sample events](docs/screenshots/zurvan.png) |

| Kaveh | Settings |
| --- | --- |
| ![Kaveh tools with placeholder network addresses](docs/screenshots/kaveh.png) | ![Mehr settings](docs/screenshots/settings.png) |

![About screen](docs/screenshots/about.png)

## Install

Download `Mehr.dmg` from the [latest release](https://github.com/ghaffaria/Mehr-CleanMyMac-Alternative/releases/latest), open it, and drag **Mehr** onto **Applications**.

Mehr requires an Apple silicon Mac running macOS 14 or later. The download is signed ad hoc and has not been notarized by Apple.

### Update Mehr

In **Settings → General**, click **Update** to check GitHub for a newer stable release. If one is available, Mehr downloads the disk image, verifies its SHA-256 checksum and the app signature, then replaces and reopens the running copy. If macOS blocks the restart, Mehr restores the previous copy. You can also download the release manually.

### First launch

Open **Mehr** from **Applications**. If macOS says it can’t verify the developer or check the app for malicious software, you may be able to approve this copy. First make sure you downloaded it from the official GitHub release and that the file is intact.

1. Dismiss the alert and open **System Settings → Privacy & Security**.
2. Scroll down to **Security**. If **Open Anyway** appears for Mehr, click it. The button is available for about an hour after you try to open the app.
3. Authenticate if prompted, then confirm that you want to open Mehr.

If macOS says **“Mehr” is damaged and can’t be opened**, stop and download a fresh copy from the [latest release](https://github.com/ghaffaria/Mehr-CleanMyMac-Alternative/releases/latest). If the warning persists, [open an issue](https://github.com/ghaffaria/Mehr-CleanMyMac-Alternative/issues) with your macOS version, the Mehr release number, and the exact message.

See [Apple’s guide to opening apps safely](https://support.apple.com/en-us/102445) for details on each warning.

### Build from source

```bash
git clone https://github.com/ghaffaria/Mehr-CleanMyMac-Alternative.git
cd Mehr-CleanMyMac-Alternative
chmod +x build.sh
./build.sh
open dist/Mehr.dmg
```

The build script creates `dist/Mehr.app` and `dist/Mehr.dmg`. It also copies the app to `~/Applications/Mehr.app` for local testing.

You can scan one folder directly:

```bash
"/Applications/Mehr.app/Contents/MacOS/Mehr" "/path/to/folder"
```

## How it compares

This comparison uses publicly described product behavior. CleanMyMac, PureMac, and Pearcleaner change over time. Corrections are welcome.

| | **Mehr** | CleanMyMac | PureMac | Pearcleaner |
| --- | :---: | :---: | :---: | :---: |
| Price | Free | Paid subscription | Free | Free |
| Source available | Yes, on GitHub | No | Yes, MIT | Source-available |
| Native Mac interface | Yes | Yes | Yes | Yes |
| Account required | No | Yes, for the subscription | No | No |
| Review before removal | Yes | Yes | Yes | Yes |
| Moves reviewed items to Trash | Yes | Often yes, with module differences | Mixed: some actions use Trash, some delete permanently | Yes, for uninstall |
| Malware scanner | No | Yes, in paid editions | No | No |
| App uninstaller with related files | Yes | Yes | Yes | Yes |
| Visual storage map | Yes | Yes | Folder explorer | No |
| Live CPU, memory, disk, and network | Yes | Yes | Yes | No |
| Cleanup receipts and Put Back | Yes | Limited | Yes | No |
| Notarized download | No | Yes | Yes | Yes |
| Telemetry | Off by default; the current build does not send analytics | Present in the commercial product | None | None |

Mehr is not a replacement for every commercial cleaner. It does not sell a malware engine, a VPN, or a subscription dashboard. It concentrates on local review: show the path, show the size, and wait.

## Safety

A cleaner can see a large part of the disk. Mehr treats that as a reason to slow down, not to automate deletion.

- Scans never delete files.
- Trash requires an explicit confirmation.
- Items marked for review are not removed until you select them.
- Emptying Trash asks again, because that step is permanent.
- Protected system locations and the home folder root cannot be trashed.
- Put Back restores a supported item only while it is still in Trash and the original location is empty. Mehr does not overwrite a file that is already there.
- If Trash is emptied, Zurvan marks those receipt items as no longer in Trash and removes Put Back.
- Bahram stays offline and does not scan for malware.
- Activity history and receipts stay in `~/Library/Application Support/Mehr` on the Mac that ran the scan.

## What each module does

### Soroush · Smart Care

Soroush is a live dashboard. It does not start a chained scan of the other modules, and it does not delete anything.

- CPU, memory, disk, and network gauges, with recent history for CPU and network
- CPU temperature when the Mac exposes it, plus thermal state, fans, power, uptime, and swap
- Optional menu bar readout for CPU, memory, disk, and network after the window is closed
- Cards for the latest scan from the other modules in the current session
- A button that opens the matching module for review

### Anahita · Cleanup

Anahita finds reclaimable files and keeps them in a review list.

- User caches and user logs
- AI junk caches and local models
- Xcode junk, Homebrew cache, Node cache, other developer tool caches, and Docker data
- Trash bins, downloaded Mail attachments, `node_modules`, and Rust `target` folders
- Category review, search, and sort by size or name
- CSV export of every category, including review status
- Confirmation before Trash, and a second confirmation before emptying Trash

Caches can be rebuilt. Removing a cache can make the next launch of that app slower. Local models are listed separately because removing one means the related app must download it again.

### Jamshid · Applications

Jamshid reviews installed apps and the files they leave behind.

- Installed applications, unused apps, suspicious apps, App Store apps, and other apps
- Related files in Containers, Group Containers, HTTPStorages, LaunchAgents, caches, and receipts
- Leftovers from apps that are no longer installed
- Installation packages in Downloads and Desktop
- A review of every related path before uninstall, so any file can be kept
- Sort by name, size, or last opened
- Trash only after confirmation
- A shortcut to App Store updates for your other apps

### Zamyad · My Clutter

Zamyad looks through Downloads, Desktop, Documents, Pictures, and local device backups.

- Large files and old files
- Duplicate files, with hard-link and cloud indicators
- A recommended copy to keep
- Leftover downloads, including installers and incomplete files
- Similar images, grouped for review
- iPhone and iPad backups, listed for manual review
- CSV export
- Trash only after confirmation

Similar-image grouping is an estimate. Mehr does not remove photos automatically.

### Khorshid · Space Lens

Khorshid shows what occupies a volume or a chosen folder.

- Visual storage map with drill-down
- Hidden files and large folders
- Purgeable space, shown for information only
- Real disk size that counts hard links and APFS clones once
- Local Time Machine snapshots, deleted only after confirmation
- Apple Intelligence, screen saver, GarageBand, and Apple Loops sizes, shown without removing them
- Reveal in Finder
- Trash only after confirmation

Purgeable space is managed by macOS. Mehr reports it and does not present it as junk that a cleaner can reliably reclaim.

### Vayu · Performance

Vayu reviews what starts with the Mac and what is busy now.

- Login items and background items
- Shared background items, kept read-only
- Missing programs
- Running processes with CPU and memory
- Browser resource use and tab counts when macOS allows it
- A warning when CPU or memory stays high during the scan
- Maintenance tasks such as flushing the DNS cache
- Smart Insights for a selected item, using Apple Intelligence when it is available
- Removal of selected login items or user background plists only after confirmation

### Bahram · Protection

Bahram is a local review of privacy and security settings. It is not an antivirus product.

- Recent privacy traces, including recent items and local browser history when readable
- Application permissions when macOS allows Mehr to read them
- FileVault, firewall, Gatekeeper, automatic login, and guest access
- Sharing services, listening ports, and SSH keys
- Quarantined downloads
- XProtect definition version and update date, without a malware scan
- Removal of selected privacy traces only after confirmation

### Zurvan · My Activity

Zurvan records what Mehr actually did on this Mac.

- Mac health estimated from free disk space
- Storage cleaned and estimated time saved
- History of scans, cleanups, and maintenance
- Recommendations that open the next module
- Cleanup receipts that separate items moved to Trash from permanent removals
- Put Back for a supported Trash item
- CSV export of history and receipts

Time saved is an estimate of manual work avoided. It is not a measurement of Mac speed.

### Kaveh · My Tools

Kaveh holds utilities that do not belong in the other modules.

- Ping for an internet address and a local address, both editable in Settings → Network
- This Mac's interface, local IP, and gateway
- DNS lookup
- Full Disk Access status, with a shortcut to System Settings
- Screen cleaning overlay; press Escape or click to leave
- Keep Awake while Kaveh is open
- Right-click **Always Ignore**, which adds a path to the Ignore List

## Permissions

Full Disk Access lets Mehr read folders that macOS otherwise hides, including some Mail, Safari, and application-support locations.

System Settings → Privacy & Security → Full Disk Access → enable Mehr.

Without that permission, scans still run, but some categories and the Khorshid map stay incomplete. Mehr reports skipped locations instead of inventing sizes.

Mehr may also ask to control login items through System Events, so Vayu can list what opens at login.

## Privacy

- Scans, history, and receipts stay on the Mac.
- The Analytics setting is off by default. The current build stores that preference and does not send analytics.
- Kaveh ping and DNS lookup contact only the addresses you ask them to check.
- Mehr checks GitHub for updates only when you click **Update**.
- Mehr does not upload file names, paths, or cleanup results.

## Design

- Action controls look like buttons, with a visible hover state.
- The circular Scan button sits in the same bottom-center position on every module landing screen.
- Module landing screens use simple hero graphics and system symbols.
- About explains that the module names come from Iranian mythology.

## Project layout

```text
Sources/MacCare/       SwiftUI app, modules, settings
Sources/MacCareCore/   Scanners, Trash rules, metrics, receipts
Tests/                 Fixture tests; they do not use a personal home folder
Resources/             App icon and module artwork
docs/screenshots/      Documentation screenshots from sample data
build.sh               Release build, app bundle, and drag-and-drop DMG
```

## License

Copyright © 2026 Alireza Ghaffari.

Mehr is licensed under the [Apache License 2.0](LICENSE).
