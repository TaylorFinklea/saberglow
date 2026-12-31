# SaberGlow and SaberKeys

SaberGlow marks the active vertical tab in Safari with a bright outline, a left accent strip, or both. SaberKeys includes the same highlighter and two optional shortcuts for Safari and the Slack desktop app, ⇧⌘P → ⌘K and ⌘K → ⌃⌥⇧⌘K (Hyper K). The highlighter and shortcuts have independent switches.

Both apps now default to a 2 pt outline with 18 pt corners and no padding. If you never changed the style, you’ll see the new look on upgrade. Saved styles stay the same.

| App | Homebrew cask | Bundle ID |
| --- | --- | --- |
| SaberGlow | `taylorfinklea/tap/saberglow` | `io.taylorfinklea.SaberGlow` |
| SaberKeys | `taylorfinklea/tap/saberkeys` | `io.taylorfinklea.SaberKeys` |

Choose one app. Running both draws two overlays.

## Compatibility

Both apps require Apple Silicon and **macOS 27.3 or newer**. This minimum applies to both direct downloads and Homebrew installations. Support and testing for macOS 26.5.2 are deferred.

Local builds and automated checks have run on macOS 27.3 with Xcode 27.3. Safari 27.3 is the version used for tab detection checks. Newer macOS versions meet the installation requirement but have not been tested.

## Install

Use one of these commands.

```sh
brew install --cask taylorfinklea/tap/saberglow
# Or, for the shortcut option
brew install --cask taylorfinklea/tap/saberkeys
```

Alternatively, download the matching ZIP from [Releases](https://github.com/TaylorFinklea/saberglow/releases), unzip it and move the app into Applications. Open the app from there.

## Build locally

Use an Apple Silicon Mac with full Xcode selected. Local builds use ad hoc signing. No Developer ID certificate or XcodeGen installation is required to build the included project.

```sh
./script/test.sh
./script/build_and_run.sh SaberGlow
# Or quit SaberGlow and run ./script/build_and_run.sh SaberKeys
```

The test script builds both apps under `build/Build/Products/Release/`, runs Swift checks and inspects both products. To build without running the tests, use `./script/build.sh`. In Xcode, open `SaberGlow.xcodeproj` and select the matching shared scheme. If you edit `project.yml`, regenerate the project with `xcodegen generate` using XcodeGen 2.47.

These local builds are for testing on the Mac that built them. They are not notarized for distribution.

## Setup

1. Click the stacked tabs for SaberGlow or the boxed ⌘ for SaberKeys in the menu bar. Neither app has a Dock icon.
2. Choose **Open Accessibility Settings** and enable your app under **Privacy & Security → Accessibility**. Add the app with **+** if necessary. Each app has separate preferences and permissions. A rebuilt local app may require approval again.
3. In Safari, switch to vertical tabs. The highlighter starts on. Choose an outline, a strip or both and adjust the color, widths, radius, padding and optional 10% tint. **Restore Style Defaults** resets appearance only.
4. In SaberKeys, enable **⇧⌘P → ⌘K** separately for Safari and Slack. You can also enable **⌘K → Hyper K** separately for each app and bind ⌃⌥⇧⌘K to navigation inside the app or website. With both enabled, ⇧⌘P still sends plain ⌘K. All switches for shortcuts start off on a fresh install. Upgrading preserves saved choices. Only exact combinations on the physical ANSI P and K positions match.
5. For daily use, put the app in Applications before enabling **Launch at login**. Approve the login item in System Settings if requested.

To remove the utility, disable launch at login, quit from the menu, remove its Accessibility grant and remove the app. For Homebrew installations, run `brew uninstall --cask saberglow` or `brew uninstall --cask saberkeys`.

## Privacy and limitations

Both apps use macOS Accessibility to locate the focused Safari window and selected tab. They inspect roles, numeric selection state, geometry and hit targets. Neither requests tab titles, page text, URLs or Screen Recording. There is no network client or telemetry. Only preferences persist.

SaberGlow contains no keyboard tap. While an enabled app is frontmost, SaberKeys receives all its key-down and key-up events (including Slack message typing), checks the shortcut in memory and never logs keys. Switching apps mid-chord can interrupt a matching key release. Secure input and device restrictions may prevent remapping. A system pause affects all shortcuts. Check permissions and click **Resume Shortcuts**.

The transparent overlay ignores clicks and hides when Safari loses focus. Detection depends on the structure Safari exposes through Accessibility, including the observed `AXOpaqueProviderGroup` role. Changes to that structure can prevent detection. The app checks the center, top and bottom of the tab. A popover covering only a side edge can overlap the outline. Slow Accessibility responses can briefly hide it.

## License

The [MIT License](LICENSE) covers both apps and their original icon artwork.
