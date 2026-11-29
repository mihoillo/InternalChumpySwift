# SwiftyXrayKit

A Swift package for running Xray-core inside a `NEPacketTunnelProvider` on iOS and macOS.

[![SPM](https://img.shields.io/badge/SwiftPM-compatible-brightgreen.svg?style=flat)](https://github.com/apple/swift-package-manager)
[![Swift 6.0](https://img.shields.io/badge/language-Swift6.0-orange.svg?style=flat)](https://developer.apple.com/swift)

## Overview

SwiftyXrayKit wraps **LibXray** — a custom Apple-platform build of the Chumpy core ([`ChumpyXray/cucx`](https://github.com/ChumpyXray/cucx), private) using a patched [Xray-core](https://github.com/XTLS/Xray-core) (previously [`dima-u/libXray-apple`](https://github.com/dima-u/libXray-apple), whose patches were ported forward). The key patch makes Xray's TUN inbound work over a `SOCK_STREAM` socketpair, which is required inside the iOS Network Extension sandbox where `SOCK_SEQPACKET` is forbidden.

No SOCKS5 proxy or tun2socks layer needed — packets flow directly between `NEPacketTunnelFlow` and Xray's TUN stack.

## What's included

| | |
|---|---|
| `XrayBridge` | Bridges `NEPacketTunnelFlow` ↔ Xray TUN inbound via a `SOCK_STREAM` socketpair |
| `SwiftyXray` | Low-level libXray wrapper: run, stop, share-link conversion, port allocation |
| `XrayTuningPreset` | Tuning parameters with `.mobile`, `.desktop`, and `.default` presets |
| `GeoFilesLoader` | Downloads `geoip.dat` / `geosite.dat` with progress tracking |

## Features

- ✅ Based on Xray-core v26.10.31 (ChumpyXray/cucx build; full protocol set — not slimmed)
- ✅ iOS 15+ and macOS 13+
- ✅ Direct TUN inbound — no SOCKS5 or tun2socks
- ✅ Share link input (VMess, VLESS, and others)
- ✅ Tuning presets for mobile and desktop
- ✅ Config transform hook — mutate the final JSON before run
- ✅ Raw config file support — bypass kit patching entirely
- ✅ Geo-site and geo-ip downloader

## Installation

This kit ships as a local package of the app (`Packages/SwiftyXrayKit`); the
binary target points at the `LibXray.xcframework.zip` release asset in this
repository (tag `core-*`, built by the cucx CI) — update both URL and
checksum when the core moves.

```swift
dependencies: [
    .package(path: "Packages/SwiftyXrayKit")
]
```

## Usage

### Minimal setup

```swift
import NetworkExtension
import SwiftyXrayKit

class PacketTunnelProvider: NEPacketTunnelProvider {

    var bridge: XrayBridge?

    override func startTunnel(options: [String: NSObject]?, completionHandler: @escaping (Error?) -> Void) {
        setTunnelNetworkSettings(makeNetworkSettings()) { [weak self] error in
            guard let self, error == nil else { completionHandler(error); return }
            do {
                try self.startXray()
                completionHandler(nil)
            } catch {
                completionHandler(error)
            }
        }
    }

    private func startXray() throws {
        let config = try String(contentsOf: configFileURL, encoding: .utf8)
        let bridge = XrayBridge(packetFlow: packetFlow)
        try bridge.start(
            config: .json(config),
            dataDir: geoDataDir,
            finalConfigPath: finalConfigURL
        )
        self.bridge = bridge
    }

    override func stopTunnel(with reason: NEProviderStopReason, completionHandler: @escaping () -> Void) {
        bridge?.stop()
        bridge = nil
        completionHandler()
    }
}
```

### Share link input

Pass a VMess / VLESS / etc. share link directly — the kit converts it to JSON:

```swift
try bridge.start(config: .url("vless://..."), dataDir: geoDir, finalConfigPath: finalPath)
```

### Tuning presets

`.default` resolves to `.mobile` on iOS and `.desktop` on macOS:

```swift
try bridge.start(config: .json(config), dataDir: geoDir, finalConfigPath: finalPath,
                 preset: .mobile)
```

Customise individual fields:

```swift
var preset = XrayTuningPreset.mobile
preset.memoryLimitMB = 40
preset.tcpMaxInFlight = 256
try bridge.start(config: .json(config), dataDir: geoDir, finalConfigPath: finalPath,
                 preset: preset)
```

| Preset | memoryLimitMB | tcpBufMaxKB | tcpMaxInFlight | udpMaxConns | idleTimeoutSec |
|---|---|---|---|---|---|
| `.mobile` | 30 | 1024 | 512 | 256 | 120 |
| `.desktop` | 50 | 4096 | 8192 | 4096 | 300 |

### Config transform

Intercept the kit-built config dictionary (TUN inbound already injected) and return a modified copy:

```swift
try bridge.start(config: .json(config), dataDir: geoDir, finalConfigPath: finalPath,
                 configTransform: { config in
                     var c = config
                     c["log"] = ["loglevel": "warning"]
                     c["dns"] = ["servers": ["1.1.1.1", "8.8.8.8"]]
                     return c
                 })
```

### Raw config file

Skip all kit patching and run a fully pre-built Xray JSON:

```swift
try bridge.startWithRawConfig(rawConfigPath: myConfigURL, dataDir: geoDir)
```

### Geo files

```swift
let loader = GeoFilesLoader()
try await loader.download(to: geoDataDir) { progress in
    print("Downloading: \(Int(progress * 100))%")
}
```

### Bytes transferred

```swift
// Call periodically to get stats since last call
let stats = bridge.getAndClearStats()
print("↑ \(stats.sent) ↓ \(stats.received)")
```

## Backend

The xcframework is built from **ChumpyXray/cucx** (bindings `chumpycore` + the
`libXray` compat surface), pinned to xray-core v26.10.31 and carrying the
patches ported forward from [`dima-u/libXray-apple`](https://github.com/dima-u/libXray-apple) / [`dima-u/Xray-core-apple`](https://github.com/dima-u/Xray-core-apple):

- **`tun_darwin`** — `SOCK_STREAM` socketpair support in the TUN inbound (iOS NE sandbox doesn't allow `SOCK_SEQPACKET`)
- **`udp_fullcone`** — `SetMaxUDPConns` with enforcement
- **`tls/config`** — `ResetSessionCache` for clean restart

Not carried over (obsolete on v26.10.31): the gVisor tuning patch
(`SetTCPBufMaxKB`/`SetTCPMaxInFlight` remain in the API as no-ops — gVisor
was removed upstream and the new TUN stack needs no tuning), the geoip
cache-clear patch (WeakCacheMap now), and the slim distro build.

The share-link conversion (`ConvertShareLinksToXrayJson`) is the Chumpy
cross-platform port of the Android client's parsers — the same bytes the
Android app produces.

## License

Apache 2.0. See [LICENSE](LICENSE).
