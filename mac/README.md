# PortKnocker for macOS

The macOS version of PortKnocker. It is a separate app from the Windows version (which uses WPF and lives in the repository root). It is built with [Avalonia UI](https://avaloniaui.net/) and has the same features and layout. The app follows the macOS light / dark appearance.

## Download and first launch

Pick the zip for your Mac:

- **Apple Silicon** (M1, M2, M3, M4 and later): `PortKnocker-<version>-macOS-AppleSilicon.zip`
- **Intel**: `PortKnocker-<version>-macOS-Intel.zip`

If you're not sure which Mac you have, open  → About This Mac. "Chip: Apple M…" means Apple Silicon; "Processor: Intel" means Intel.

1. Unzip it and drag **PortKnocker.app** into **Applications**.
2. The app is not signed with an Apple Developer ID, so macOS blocks it the first time. Open **Terminal** and run:
   ```sh
   xattr -cr /Applications/PortKnocker.app
   ```
   This only needs to be done once per download.
3. Open PortKnocker from Applications or Launchpad.

If macOS still says the app "is damaged" or "can't be opened", also run:
```sh
codesign --force --deep -s - /Applications/PortKnocker.app
```

## Where settings are stored

- Destinations, rules and watch ports: `~/Library/Application Support/PortKnocker/profiles.json`
- Log: `~/Library/Application Support/PortKnocker/app.log` (also opened by **Open log file**)

`profiles.json` uses the same format as the Windows version, so you can copy a Windows `profiles.json` into this folder (with the app closed) to bring your destinations over.

## Building

You need the .NET 8 SDK or later. The build works from Windows, macOS or Linux:

```powershell
powershell -ExecutionPolicy Bypass -File mac\build-mac.ps1
```

On a Mac, use `pwsh mac/build-mac.ps1` (install PowerShell with `brew install powershell`).

The zips are written to `mac/dist/`. To run the app straight from source while developing:

```sh
dotnet run --project mac/PortKnocker.Mac
```

This also runs on Windows, which is handy for checking layout changes.
