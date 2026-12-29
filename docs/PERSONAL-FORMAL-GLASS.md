# Personal formal installation: three material entrances (local opt-in)

This project retains separate native kinds because a material descriptor is kind-level, not a per-instance picker. The **ordinary** kind remains exactly the installed formal kind; new native kinds are that same string plus `.clear` (Style 1) or `.refractive` (Style 2). They select from the same component library. App-side ordinary colors remain editable. Do not add the old isolated laboratory application to a user's phone to implement this feature.

## Supported and unsupported build paths
- Normal public Debug, simulator, and Release contain no private descriptor call or three-kind registration. The old specifically authorized laboratory remains unchanged in its required identity. Do not export an IPA or archive containing the personal bridge.
- The new opt-in is an owner-local **signed Debug** build using the original formal host, extension, ordinary kind, package UTI and deep links; it is not an App Store distribution build.
- On-device native glass attempts require exactly iOS 27.3.0 and valid ABI signatures. The wrapper requires **iPhoneOS 27.3** SDK, not the simulator or 27.2. A future OS is never automatically authorized.
- Runtime readback of native descriptor style is required before any view claims it. Readback files are not shared across old lab/formal builds or versions; when ABI is incompatible, both receipts are revoked. If the setter attempt fails, the original caller's style is restored. Unrecognized classes, other kinds, and nondefault requested styles are passed through. This does not guarantee actual compositor appearance. Without verification a neutral “玻璃材质待确认” card is shown; ordinary rendering remains independent.

## Next local upgrade, do not uninstall
1. Verify the attached owner's phone's **installed formal identity and build** match the retained signed .app from its last successful deployment. If that artifact is missing or identities differ, stop, recover the exact previous build/settings before continuing. Never guess an ID, UTI, signing team or ordinary kind. The owner's actual values belong only in ignored `Config/Local.xcconfig`.
2. On the owner's Mac with Xcode 27.3 and the same signing team, run the one supported entry point below. Supply the retained signed .app and a new numeric build greater than the prior build. Do not pass the experimental candidate app as the prior artifact.
3. Review the new signed artifact. The wrapper checks host and single WidgetKit extension signatures, declared identity and live build settings. It checks app/extension application-identifier prefix, signing team, URL identity through the host ID, and snapshot bridge entitlements against the prior signed product. It saves explicit build authorization under ignored `Private/FormalGlassBuilds/` and rejects missing or altered proof. It verifies the resulting signed artifact and entitlement continuity before reporting a candidate. This is local build-only: no upload, signing credential export, or phone installation.
```sh
python3 Scripts/personal-formal-glass.py build --previous-app '/path/to/retained/formal.app' --build-number NEW_HIGHER_NUMBER
```
4. Back up the current formal component data using its existing backup workflow. For the approved physical deployment use an **in-place update**, preserving the installed host ID and development team. Never uninstall it, never migrate its data to the lab or a new scheme. Do not change old ordinary widget kind or configuration intent names.
5. After the install: verify ordinary widget remains configured, component library and parameters intact, selected custom background unchanged; add transparent and refractive from the SunWidget gallery; compare their real wallpaper compositor behavior, content alignment, timer and dynamic animal figures. Test lock/unlock and refresh. No success claim from old lab evidence or simulator alone.

The private proof is an operational safeguard against accidental deployment, not a security boundary against someone changing their own source files or configuration. Do not publish it or the signed artifact. For rollback, prepare a higher-version signed Debug with **identical formal identity and original ordinary kind**, without the opt-in flags. Do not uninstall the existing app; leave its data intact.

## Reproducible non-device checks
`sh Scripts/check-personal-glass.sh` and `python3 Tests/PreflightIndependentChecks.py` regression-check the old candidate gate.
`python3 -B Tests/FormalGlassIndependentChecks.py` verifies signed identity/entitlement comparison logic on synthetic data and the real shell entrypoint rejects unapproved flags, SDKs, archive actions and absent evidence. No actual signing or private descriptor calls occur in these tests.
`sh Scripts/check.sh` also exercises the actual portable Swift policy checks on macOS. Xcode 27.2 may compile the public build and test policy, but cannot authorize or build the 27.3 personal route. Build and real-device acceptance remain outstanding until the owner Mac and phone are available.
