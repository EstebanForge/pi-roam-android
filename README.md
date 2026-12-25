# Pi Roam Android

Android shell for [Pi Roam](https://github.com/earendil-works/pi). It replaces the PWA install: a launcher icon that opens your Pi Roam server full screen, with an embedded Tailscale node so the phone needs no VPN app.

<img width="1080" height="2340" alt="Pi Roam Android" src="https://github.com/user-attachments/assets/fee574bd-0733-469f-80ee-b85293cf1113" />

Built for my own use first, configurable for anyone. The app is a thin WebView: all UI and logic stay in Pi Roam on the server.

## Why this app exists

The official Pi Roam desktop apps use Radius (Earendil's service) for remote access. Radius is encrypted in transit only, not end to end: TLS terminates at Radius's servers on both sides, and the relay reads, frames and forwards your Pi Roam pages, requests and session content in plaintext inside those TLS connections. Radius also sees model prompts and responses when its inference gateway is used.

That is visible in the source and in Earendil's own policy:

- Radius Privacy Policy, section 2.2 (Radius Roaming): "Roaming Content ... passes through our servers to reach your devices and Guests ... It is encrypted in transit to and from our servers using HTTPS/TLS." [radius.earendil.com/privacy](https://radius.earendil.com/privacy)
- Radius docs (Radius Roaming): [radius.earendil.com/docs](https://radius.earendil.com/docs)
- Pi Roam Radius plugin: [apps/roam/plugins/radius](https://github.com/earendil-works/pi/tree/main/apps/roam/plugins/radius)
  - [remote-link.ts](https://github.com/earendil-works/pi/blob/main/apps/roam/plugins/radius/remote-link.ts): the Pi keeps one outbound WebSocket to Radius's relay and receives all browser traffic through it.
  - [remote-protocol.ts](https://github.com/earendil-works/pi/blob/main/apps/roam/plugins/radius/remote-protocol.ts): relay frames carry request method, path, headers and bodies as plaintext JSON and binary data frames. No application-layer encryption exists in the plugin.
  - [remote-http.ts](https://github.com/earendil-works/pi/blob/main/apps/roam/plugins/radius/remote-http.ts): request and response bodies are forwarded as data frames between the relay and the Pi's loopback server.
  - [remote-mark.ts](https://github.com/earendil-works/pi/blob/main/apps/roam/plugins/radius/remote-mark.ts): the Pi trusts identity headers injected by the relay, which confirms Radius sits in the middle and terminates the connection.
- Sharing through Radius: [apps/roam/docs/radius-sharing.md](https://github.com/earendil-works/pi/blob/main/apps/roam/docs/radius-sharing.md)

This app avoids that intermediary. It embeds a Tailscale node (tsnet) inside the app and dials the Pi Roam server over your tailnet, fronted by `tailscale serve`, so traffic travels in a WireGuard tunnel directly between the phone and the machine running Pi Roam. Tailscale's coordination and DERP servers may route encrypted packets, but they cannot read them. No Earendil relay is in the path.

The companion [Pi Roam Desktop](https://github.com/EstebanForge/pi-roam-desktop) app exists for the same privacy reason: a thin webview with an embedded Tailscale node, so the computer also reaches Pi Roam directly over the tailnet with no VPN app and no relay.

## Install

Grab the signed APK from [releases](https://github.com/EstebanForge/pi-roam-android/releases/latest) and sideload it. [Obtainium](https://obtainium.imranr.dev/) works well for updates.

First launch asks for the server address, the same HTTPS URL that `tailscale serve` fronts, for example `https://yourbox.your-tailnet.ts.net:48444`.

## Configure

The app keeps its settings in a plain JSON file:

`Android/data/xyz.actitud.piroamshell/files/config.json`

Edit it with any file manager or text editor, or use the in-app Settings screen (long press the launcher icon, the tunnel notification, or the Sign in bar). The app writes a self-describing template on first launch. See [config.example.json](config.example.json).

| Key | Default | What it does |
| --- | --- | --- |
| `server_url` | empty | Pi Roam HTTPS URL, for example `https://yourbox.your-tailnet.ts.net:48444` |
| `use_embedded_tailnet` | `true` | `true`: the app joins your tailnet as its own device, no Tailscale VPN app needed. `false`: use the phone's Tailscale VPN and load `server_url` directly |
| `local_port` | `7832` | Loopback port for the embedded tunnel. Change it only if another app holds it |
| `device_name` | empty | Tailscale device name. Empty uses `pi-roam-<phone model>` |

Edits apply when you reopen the app.

## Sign in

Pi Roam keeps its sign-in token in browser storage for the page origin, so a sign-in link opened in Chrome signs in Chrome, not this app.

Sign in one of these ways:

1. Tap the sign-in link on the phone. The app registers for `/_pi-roam/sign-in/` and `/_pi-roam/invite/` links and opens them inside itself. It also sets `server_url` from the link's host.
2. On the "Signed out" page, tap **Sign in** and paste the link. The app reads the link from the clipboard when it looks like one.

The owner link comes from `pi-roam` on the machine that runs the server. A device link comes from **Your settings** then **Sign-ins and security** then **Sign in another device** on an already signed-in device.

## Embedded tailnet

With `use_embedded_tailnet` on, the app runs a tsnet node inside the process and a loopback reverse proxy. The WebView loads `http://127.0.0.1:<local_port>` so the origin stays stable across launches, and the proxy dials `server_url` through the tailnet.

First connect opens a browser once to approve the device on your tailnet. After that the node reconnects silently. A foreground service keeps the tunnel alive while the app is in the background.

The app registers as a new tailnet device named `pi-roam-<model>` (or `device_name`). Revoke it in the Tailscale admin console, or use **Forget tailnet device** in Settings.

## Build

Requirements: JDK 17, Android SDK 35, and the AAR at `android/app/libs/piroamtsnet.aar`.

```sh
cd android
./gradlew assembleDebug      # or assembleRelease
```

Without a signing keystore the release build falls back to the debug key. For a real release key, create `android/keystore.properties` with `storeFile`, `storePassword`, `keyAlias` and `keyPassword`, or point `PI_ROAM_SIGNING_PROPS` at the file.

Run unit tests:

```sh
cd android && ./gradlew testDebugUnitTest
```

### Rebuilding the tsnet AAR

The AAR is a build artifact and stays out of git. The Go module lives in `android/tsnet` and uses a pinned, patched tailscale tree. Follow [android/tsnet/README.md](android/tsnet/README.md) to reconstruct the vendored tree and run `gomobile bind`.

## License

MIT ([LICENSE](LICENSE)).
