# Mehr project memory

## Design standards

- Follow ordinary desktop software conventions. A control that performs an action must look like a control, not like plain text.
- Every action control is a real button: rounded fill, clear hit area, pointer cursor, and a visible hover color change.
- This applies to sidebar menu items, settings tabs, Start Over, Back, Scan, Review, Clean Up, and other clickable rows.
- The sidebar stays fully expanded in every module, including Khorshid after a scan finishes. Do not collapse it to icons only.
- Hover and pressed states must change color or fill so the user can see the control is interactive.
- The circular Scan button sits in the same place on every module landing screen: bottom center of the content area, 28 points above the bottom edge. Use `ApolloLandingScreen` so Khorshid, Anahita, Jamshid, Zamyad, and Vayu share that anchor. Do not place Scan inside the hero text stack or under module-specific controls.
- Right-clicking a file or folder in any module opens a menu with Copy Path and Reveal in Finder.
- Report screens that list files or apps should offer Export CSV in the header.
- Keep the current light palette unless the user asks for a new look.
- Prefer CleanMyMac-like clarity: readable contrast, calm surfaces, and obvious primary actions.
- Module landing screens use the original simple hero graphics: rounded color tiles and system symbols. Do not replace them with myth portraits or generated myth scenes.
- The About screen must say that each module name is taken from Iranian mythology.
- Do not add Email Cleanup or Cloud Cleanup unless the user asks.
- Tir (Cloud Cleanup) is omitted from the sidebar and About list.
- Bahram (Protection) is implemented. It covers privacy, permissions, system security, sharing, and quarantined downloads. It does not include malware scanning.
- The sidebar subtitle under the Mehr logo is `MacBook Care v.` plus the current short version.
- Soroush is a live status dashboard. It does not chain-scan the other modules. Zurvan remains the history dashboard.
- During testing, never delete or trash the user's personal data. Use fixture folders only.

## Product constraints

- App name: Mehr. Modules use Iranian myth and yazata names.
- Soroush is Smart Care. Anahita is Cleanup. Bahram is Protection. Vayu is Performance.
- Jamshid is Applications. Zamyad is My Clutter. Khorshid is Space Lens. Vayu is Performance. Tir is Cloud Cleanup and is hidden from the menu.
- Kaveh is My Tools. Zurvan is My Activity.
- Scans never delete files. Trash requires explicit confirmation.
- Keep app versioning in `Info.plist`. The About section must show the version and developer name Alireza Ghaffari.
- Bump `CFBundleShortVersionString` for user-facing releases and `CFBundleVersion` for every installed build.
