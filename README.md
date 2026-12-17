# Radiation Analysis System — iPadOS app

A native SwiftUI port of the **current** web app (`ras-web`), so the iPad version has everything the web version gained since the original Swift Playgrounds build:

- separate app / control-panel sign-ins with real accounts
- one shared, admin-chosen "loaded device" (and **⚠ DEVICE NOT FOUND** when none is loaded)
- multi-colour packages with 20 patterns, the full colour picker, and the 1–5 units bar
- per-isotope graphs that settle on a stop value / Y-axis max
- the redesigned phases: globe, radar, hazard burst, α·β·γ scopes, stacked packages, and the wave and network backdrops

Colours, font sizes, spacing and animation timings match the web build, which kept the original `Theme.swift` hex values.

## Opening it

`RAS.swiftpm` is a Swift Playgrounds app package. You can open it two ways:

- **On an iPad:** copy `RAS-iPad.zip` to the iPad, tap it in the Files app to unzip it, then open the `RAS-iPad` folder and tap **RAS** to open it in **Swift Playgrounds** (4.5 or later). Tap ▶︎ to run it.
  - From a Windows PC, the easiest route is iCloud Drive: upload the zip at icloud.com/iclouddrive, signed in with the iPad's Apple ID, then find it in *Files → iCloud Drive*. Emailing the zip to yourself also works: tap the attachment, then *Save to Files*. So does OneDrive or Google Drive.
  - Swift Playgrounds runs the app inside Playgrounds. To get it on the home screen as a normal app, upload it to App Store Connect from Playgrounds and install it with TestFlight. That needs an Apple Developer account.
- **On a Mac:** in **Xcode** (15 or later), use *File → Open…* and pick `RAS.swiftpm`. Choose an iPad simulator or device and run it. See the next section to install it on an iPad.

It targets iPadOS 17 and later. It needs no third-party packages.

## Installing on an iPad from a Mac

This installs RAS as a real app with its own home-screen icon. A connected keyboard works there; it does not inside Swift Playgrounds.

1. Install **Xcode** from the Mac App Store (the latest version, so it supports your iPadOS).
2. Unzip `RAS-iPad.zip`. Right-click `RAS.swiftpm` → **Open With → Xcode**.
3. **Xcode → Settings → Accounts → +** → sign in with your Apple ID. A free one works.
4. Connect the iPad with a cable, unlock it, and tap **Trust This Computer**.
5. On the iPad: **Settings → Privacy & Security → Developer Mode → On**. The iPad restarts; confirm. The switch appears after the iPad has been connected to Xcode once.
6. In Xcode, click **RAS** at the top of the file list → **Signing & Capabilities** → choose your **Team**. If the bundle ID `com.ras.radiationanalysis` is taken, change it to something unique, such as `com.yourname.ras`.
7. Choose the iPad in the device menu at the top of the window and press **▶ Run** (⌘R).
8. The first time, on the iPad: **Settings → General → VPN & Device Management** → your Apple ID → **Trust**. Then open RAS from the home screen.

With a free Apple ID the app stops opening after 7 days; connect the iPad and press Run again to refresh it. With a paid Apple Developer Program membership it lasts a year.

## Building in the cloud with Codemagic (no Mac needed)

[Codemagic](https://codemagic.io) builds the app on its own Macs. Personal accounts get 500 free macOS build minutes a month; one build takes about 5–10 minutes. Team accounts do not get the free minutes.

This folder is ready for it: `codemagic.yaml` holds the build steps, and `project.yml` lets Codemagic turn `RAS.swiftpm` into an Xcode project with XcodeGen. It offers two builds:

| Workflow | Needs | Gives you |
|---|---|---|
| **RAS iPad – unsigned (free)** | nothing paid | `RAS-unsigned.ipa`, which you install with Sideloadly (below) |
| **RAS iPad – TestFlight** | Apple Developer Program, $99/year | a signed build sent straight to TestFlight |

Apple only lets *signed* apps run on an iPad, and Codemagic can only sign with a paid developer account. The free build is therefore unsigned, and Sideloadly signs it on your own computer with your normal Apple ID.

### 1. Put this folder on GitHub
1. Create a free account at github.com, then **New repository**. Name it, say, `ras-ipad`, and make it **Private**.
2. On the new repository page, click **uploading an existing file**. Drag in **everything inside this folder**: `codemagic.yaml`, `project.yml`, `.gitignore`, `README.md` and the `RAS.swiftpm` folder. Then click **Commit changes**. `codemagic.yaml` must sit at the top level of the repository, not inside a subfolder.

### 2. Build on Codemagic
1. Sign up at codemagic.io with your GitHub account. Use a personal account, not a team.
2. **Add application** → choose your `ras-ipad` repository. Codemagic finds `codemagic.yaml` by itself.
3. **Start new build** → choose **RAS iPad – unsigned (free)** → **Start new build**.
4. When the build turns green, download **RAS-unsigned.ipa** from the build's **Artifacts**.

If the build fails, download `xcodebuild.log` from the Artifacts (or copy the red error lines) and send it over.

### 3. Install it on the iPad with Sideloadly (free)
1. On your Windows PC, install **iTunes** and **iCloud** from apple.com. Use the downloads from Apple's website, not the Microsoft Store versions. Then install **Sideloadly** from sideloadly.io.
2. Connect the iPad with a cable, unlock it, and tap **Trust This Computer**.
3. In Sideloadly, drag in `RAS-unsigned.ipa`, enter your Apple ID, and click **Start**.
4. On the iPad: **Settings → Privacy & Security → Developer Mode → On** (it restarts). Then **Settings → General → VPN & Device Management** → your Apple ID → **Trust**. Open RAS.

With a free Apple ID the app stops opening after **7 days**. Run Sideloadly again to refresh it; you don't need to rebuild. A free Apple ID can keep up to 3 sideloaded apps at once.

Sideloadly is a third-party tool, and it asks for your Apple ID password so it can sign the app with Apple. If you'd rather not use your main account, make a separate free Apple ID for it.

### TestFlight instead (paid account)
1. In App Store Connect, create the app with bundle ID `com.ras.radiationanalysis`. Then create an **App Store Connect API key** (Users and Access → Integrations).
2. In Codemagic, add the key under **Settings → Integrations → Developer Portal**. Give it the name used in `codemagic.yaml` (`RAS App Store Connect`), or change that line to match.
3. In Codemagic's **Code signing identities**, generate an iOS **Distribution certificate** and fetch an **App Store** provisioning profile for `com.ras.radiationanalysis`.
4. Start a build of **RAS iPad – TestFlight**. When it finishes, the build appears in TestFlight for your testers.

## Sharing it with other iPads

An iPad cannot install an app from a file the way an Android phone can. Copying the app to a pendrive or Google Drive and tapping it on the iPad does nothing. These are the ways that work:

| Way | Needs | How |
|---|---|---|
| **Xcode + cable** | free Apple ID | Repeat the steps above for each iPad. Expires after 7 days. |
| **TestFlight** (recommended) | paid Apple Developer Program ($99/year) | In Xcode: **Product → Archive → Distribute App → App Store Connect / TestFlight**. Add testers by email in App Store Connect, or create a public link. Each tester installs the free **TestFlight** app and taps the invite. Builds last 90 days. |
| **Ad Hoc `.ipa`** | paid Apple Developer Program | Register each iPad's UDID in your developer account first. Then **Product → Archive → Distribute App → Release Testing** exports a `.ipa`. You *can* carry that file on a pendrive or Google Drive, but it still has to be installed from a Mac: connect the iPad, open it in Finder (or Apple Configurator), and drag the `.ipa` onto it. It only works on the registered iPads. |

## Where the data lives

The control panel has a **Data source** setting (on the control-panel sign-in screen, and under *Settings → DATA SOURCE*):

| Setting | Behaviour |
|---|---|
| **On this iPad** (default) | Sessions and accounts are stored in a JSON file in the app's Application Support folder. The app works offline straight away. |
| **Server address**, e.g. `https://your-domain.com` | The app uses the same API as the web app (`server/index.js`), so the iPad and the browser share one set of sessions, accounts and the loaded device. |

Changing the data source signs both halves out, because each source has its own accounts.

Use an `https://` address for the server. iOS App Transport Security may block a plain `http://` address.

### Starter accounts (on-device mode)

On first launch the app creates the same starter accounts as the server: `admin` / `radiation` for the control panel and `operator` / `operator` for the app. The control panel marks both **STARTER PASSWORD** until you change them.

In server mode, use the accounts that already exist on the server.

## The two doors

| | How to get there | Who signs in |
|---|---|---|
| **App** | the launch screen | app accounts. They get the main menu and the 8-phase sequence. |
| **Control panel** | **press and hold the ☢ logo on the app sign-in screen for 3 seconds** | admin accounts. They get Settings, Data Input, Accounts and the loaded device. |

The web app hides the control panel behind an unlisted URL (`/#/control-9271`). On the iPad, the hidden long-press does the same job. The app has no visible link to the control panel, and signing into one half does not sign you into the other.

## iPad-specific differences

- **Auto-lock is held off during the sequence**, which runs for up to about 20 minutes. Normal auto-lock returns when you leave the sequence.
- **Heat-signature photo:** you can choose it from *Photo Library* or *Browse Files*. It is downscaled to 2048 px and stored as JPEG to stay well under the server's 15 MB request limit.
- **Impressions → Extract from PDF** uses PDFKit, the same extraction as the original app.
- **Sign-ins last until the app quits.** This matches the web app's per-tab `sessionStorage`.
- **Settings refresh:** pull down on Settings to reload it from the data source.

## Project layout

```
RAS.swiftpm/
  Package.swift            Playgrounds app manifest (iPad only, iOS 17+)
  App/RASApp.swift         @main, router, the guards between the two halves
  Theme/                   colours (Theme.swift) and shared controls (Components.swift)
  Models/                  Session / Package / Isotope / Account, hex helpers, the 20 pattern fills
  Backend/                 API client, RemoteBackend (your server), LocalBackend (on-device)
  State/                   AppState (operator side) and AdminState (control panel)
  Views/                   sign-in, main menu, Shared/Sidebar
  Views/Admin/             Settings, accounts, Data Input, colour & pattern picker, data source
  Simulation/              engine, reveal schedule, every phase and both backdrops
```

## Keeping it in step with the web app

Each Swift file's header names the web file it mirrors. For example, `Simulation/ConnectPhase.swift` mirrors `src/simulation/ConnectPhase.jsx`, and `Models/PatternFill.swift` mirrors `src/utils/patterns.js`. The canvas drawings are line-for-line ports, so a change to the maths in a `.jsx` file maps straight onto its `.swift` counterpart.
