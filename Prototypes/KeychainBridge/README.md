# SunWidget independent Keychain bridge lab, build 31

This independent synthetic research target contains no customer components, credentials, private software API, location data, salaries, or source recordings. It uses Apple's public Security/Keychain Sharing APIs and WidgetKit reload requests, not App Groups or a network server. The app and widget are signed together with the same narrowly scoped access-group suffix, device-only accessibility, non-synchronizable items and a fixed experiment-specific service.

## Reproduce

Use Xcode 27.3 / iOS 27.3 and your own signing team. The demo bundle identifier is independent of any production SunWidget installation. Change the demo identifier and the matching group suffix in both Info.plists and the entitlements file consistently if needed. The included xcconfig has no signing team value. No certificates or provisioning profiles are stored here.

```
xcodebuild -project DescriptorLab.xcodeproj -scheme DescriptorLab \\
  -configuration Debug -destination 'generic/platform=iOS' \\
  -allowProvisioningUpdates CODE_SIGN_STYLE=Automatic \\
  DEVELOPMENT_TEAM='<YOUR TEAM>' -derivedDataPath ./build build
```

Install only as a separately authorized development app, then add the synthetic widget once. Pick a byte length and (for capacity checks) random noncompressible bytes. Write a new nonce/revision/digest and request a timeline reload, go to Home Screen, verify the displayed result and read the extension-generated acknowledgment when returning to the app. Repeat without replacing the widget. A tombstone is an incremented revision with no data; it must visibly replace the displayed old payload. Clean up only the test's two named keychain items using the in-app cleanup action.

The lab intentionally exposes 16 B, 1 KiB, 16 KiB, 64 KiB, 256 KiB, 1 MiB, 2 MiB, 4 MiB, 8 MiB test tiers. The JSON envelope contains base64 encoded bytes plus a SHA-256 digest, revision and random nonce. Do not assume the keychain is a general-purpose asset store or that all capacities work indefinitely.

## Verified on one independent iPhone (2026-12-26)

- Existing Apple Personal Team provisioning profiles permitted wildcard team keychain access groups (no App Group). The signed lab app and widget had the same exact dedicated keychain group, verified with strict code signature checks.
- Build 30: 1 KiB and 1 MiB synthetic payloads independently displayed PASS on the same already-placed widget. The displayed revision/digest/nonce matched the app; the extension wrote the acknowledgment back and the app reported current consistency. The owner confirmed the newer tombstone appeared without a desktop button or replacing the widget.
- Build 31: the owner additionally reported successful 4 MiB and 8 MiB random payload tests. No screenshot or independent hash transcript was supplied for these two larger tiers, so treat these as owner observations. Strict signed build 31 passed.
- No test used real private data. No fixed latency, all-device support, background guarantee, App Store acceptance, multicomponent memory limit or long-duration capacity claim. WidgetKit ultimately schedules the actual refresh. This is an isolated feasibility proof, not a complete host implementation or a license to publish arbitrary keychain data.

The production host can consider a conservative transient, validated <=4 MiB plan queue, receipt-based cleanup and per-component revision protection. This demonstration source alone does not implement that production queue.
