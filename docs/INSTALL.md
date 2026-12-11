# Installing Aurora Play

Aurora Play runs on Macs with **Apple Silicon** (M1, M2, M3, M4 and newer) and a recent version of macOS. Intel Macs are not supported.

## 1. Download

Go to the [latest release](https://github.com/T3Z3N/Aurora-Play/releases/latest) and download `AuroraPlay-<version>-arm64.dmg` under **Assets**.

Optional: check the download. Each DMG has a matching `.sha256` file.

```sh
shasum -a 256 ~/Downloads/AuroraPlay-*-arm64.dmg
```

The printed value should match the contents of the `.sha256` file.

## 2. Install

1. Double-click the DMG to open it.
2. Drag **Aurora Play** onto the **Applications** folder shortcut.
3. Eject the DMG (right-click it on the desktop or in Finder's sidebar → **Eject**).

## 3. First launch (one time only)

Aurora Play is free and isn't signed with a paid Apple Developer certificate, so macOS asks you to confirm the first time you open it.

**Option A: System Settings**

1. Open **Aurora Play** from Applications. macOS shows a warning. Click **Done** (or **OK**).
2. Open **System Settings → Privacy & Security**.
3. Scroll down to the message about "Aurora Play" and click **Open Anyway**.
4. Confirm with your password or Touch ID, then click **Open**.

**Option B: Terminal**

```sh
xattr -dr com.apple.quarantine "/Applications/Aurora Play.app"
```

Then open the app normally. You only need to do this once per version.

## 4. Make Aurora Play your default player (optional)

1. In Finder, right-click a video file (for example an `.mkv` or `.mp4`) → **Get Info**.
2. Under **Open with**, choose **Aurora Play**.
3. Click **Change All…** and confirm.

Repeat for other file types you want it to open (e.g. `.avi`, `.mp3`, `.flac`).

## 5. Optional extras

- **YouTube:** nothing to install. Press **⌘Y** (File → Search YouTube…) to search, or **⇧⌘Y** to paste a link. If videos stop playing after a YouTube change, open **Settings → Update YouTube Support**.
- **YouTube sign-in (optional):** in **Settings → YouTube & Web Video**, choose the browser where you're logged in to YouTube. Aurora Play reuses that login and never sees your password. For Safari, give Aurora Play Full Disk Access in System Settings → Privacy & Security. For Chrome-based browsers, macOS asks once to allow access to the browser's keychain item.

## Updating

Download the new DMG and drag the app onto Applications again, choosing **Replace**. Your settings and resume positions are kept. **Aurora Play → Check for Updates…** opens the releases page.

## Uninstalling

1. Quit Aurora Play and drag it from Applications to the Trash.
2. Optionally remove its settings and saved positions:
   ```sh
   rm -rf ~/Library/Application\ Support/Aurora\ Play
   defaults delete io.github.auroraplay.AuroraPlay
   ```

## Troubleshooting

| Problem | Fix |
|---|---|
| "Aurora Play is damaged and can't be opened" | Run the `xattr` command from step 3, Option B. |
| "Apple could not verify…" / "developer cannot be verified" | Follow step 3. |
| "You can't open the application because it is not supported on this type of Mac" | Your Mac has an Intel processor. Aurora Play needs Apple Silicon. |
| A video plays with no picture or stutters | Turn off **Video → Hardware Decoding** and try again. |
| Network stream won't open | Check the URL in a browser first. |
| A YouTube video won't play ("Sign in to confirm you're not a bot", "format not available") | Open **Settings → Update YouTube Support**, then try again. If it still fails, set **Sign in with browser** to the browser where you're logged in to YouTube. |
| Something else | [Open an issue](https://github.com/T3Z3N/Aurora-Play/issues/new/choose) with your macOS version, Mac model and the file type. |
