# ios/tsnet

The Go half of the iOS embedded tailnet: a gomobile XCFramework that runs a tsnet node plus an `httputil.ReverseProxy` on a fixed loopback port, so the WKWebView keeps a stable origin while all traffic rides the embedded node.

Bind surface (Swift class `Tsbridge` in framework `PiRoamTsnet`): `Start(stateDir, hostname, upstream, port)`, `Stop`, `State`, `LoginURL`, `ProxyURL`, `SignOut(stateDir)`.

## Build the XCFramework

Needs macOS with Xcode (gomobile refuses iOS targets elsewhere) and Go 1.27+.

```sh
cd ios/tsnet
go mod tidy
gomobile bind -target=ios -tags ios -o ../Frameworks/PiRoamTsnet.xcframework .
```

`-tags ios` selects Tailscale's iOS netmon path. The XCFramework is a build artifact and stays out of git (see `.gitignore`).
