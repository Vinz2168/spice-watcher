#!/bin/bash
# Compila e installa SPICE Watcher in ~/Applications
# Installa o aggiorna:  bash installa-spice-watcher.sh
# Disinstalla:          bash installa-spice-watcher.sh --disinstalla
set -e

APP="$HOME/Applications/SPICE Watcher.app"
SRC="$HOME/bin/spice-watcher.swift"

case "${1:-}" in
  "") ;;
  --disinstalla)
    pkill -x spice-watcher 2>/dev/null || true
    rm -rf "$APP"
    rm -f "$SRC"
    # revoca il permesso di accesso a Download
    tccutil reset SystemPolicyDownloadsFolder local.spice-watcher >/dev/null 2>&1 || true
    echo "SPICE Watcher disinstallato."
    echo "Se era tra gli Elementi login, toglilo da Impostazioni di Sistema > Generali."
    exit 0
    ;;
  *)
    echo "Opzione sconosciuta: $1 (usa --disinstalla, oppure nessuna opzione)"
    exit 1
    ;;
esac

if ! xcrun --find swiftc >/dev/null 2>&1; then
  echo "Manca swiftc. Lancia: xcode-select --install"
  echo "Al termine dell'installazione riesegui questo script."
  exit 1
fi

if [ ! -x /opt/homebrew/bin/remote-viewer ]; then
  echo "Attenzione: /opt/homebrew/bin/remote-viewer non trovato."
fi

pkill -x spice-watcher 2>/dev/null || true
rm -rf "$APP"
mkdir -p "$HOME/bin" "$APP/Contents/MacOS"

cat > "$SRC" <<'EOF'
import Cocoa

let viewer = "/opt/homebrew/bin/remote-viewer"
let fm = FileManager.default
let downloads = fm.homeDirectoryForCurrentUser.appendingPathComponent("Downloads")

class AppDelegate: NSObject, NSApplicationDelegate {
    var item: NSStatusItem!
    var timer: Timer?
    let status = NSMenuItem(title: "", action: nil, keyEquivalent: "")
    let toggle = NSMenuItem(title: "", action: #selector(toggleWatch), keyEquivalent: "")

    func applicationDidFinishLaunching(_ n: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let menu = NSMenu()
        toggle.target = self
        menu.addItem(status)
        menu.addItem(toggle)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Esci", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        item.menu = menu
        start()
    }

    func start() {
        timer = Timer.scheduledTimer(timeInterval: 0.5, target: self, selector: #selector(scan), userInfo: nil, repeats: true)
        refresh()
        notify("In ascolto: apri Console → SPICE")
    }

    @objc func toggleWatch() {
        if timer == nil { start(); return }
        timer?.invalidate()
        timer = nil
        refresh()
        notify("In pausa")
    }

    func refresh() {
        let on = timer != nil
        status.title = on ? "In ascolto" : "In pausa"
        toggle.title = on ? "Metti in pausa" : "Riprendi"
        item.button?.image = NSImage(systemSymbolName: on ? "display" : "pause.circle", accessibilityDescription: "SPICE")
    }

    @objc func scan() {
        let keys: Set<URLResourceKey> = [.contentModificationDateKey, .fileSizeKey]
        guard let files = try? fm.contentsOfDirectory(at: downloads, includingPropertiesForKeys: Array(keys)) else {
            status.title = "Accesso a Download negato"
            return
        }
        status.title = "In ascolto"
        for f in files {
            let name = f.lastPathComponent
            guard name.hasPrefix("pve-spice"), name.contains(".vv"),
                  !["crdownload", "download", "part"].contains(f.pathExtension),
                  let v = try? f.resourceValues(forKeys: keys),
                  let date = v.contentModificationDate, (v.fileSize ?? 0) > 0 else { continue }
            if Date().timeIntervalSince(date) > 20 {
                try? fm.removeItem(at: f)   // ticket vecchio
            } else {
                open(f)
            }
        }
    }

    func open(_ f: URL) {
        let tmp = fm.temporaryDirectory.appendingPathComponent("spice-\(UUID().uuidString).vv")
        do {
            try fm.moveItem(at: f, to: tmp)
            try run(viewer, [tmp.path]) { try? FileManager.default.removeItem(at: tmp) }
            notify("Apro la VM")
        } catch {
            try? fm.removeItem(at: tmp)
            notify("Errore: Remote Viewer non si avvia")
        }
    }

    func notify(_ text: String) {
        try? run("/usr/bin/osascript", ["-e", "display notification \"\(text)\" with title \"SPICE Watcher\""])
    }

    func run(_ path: String, _ args: [String], done: (() -> Void)? = nil) throws {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: path)
        p.arguments = args
        var env = ProcessInfo.processInfo.environment
        env["__CFBundleIdentifier"] = nil
        env["PATH"] = "/opt/homebrew/bin:/usr/bin:/bin"
        p.environment = env
        p.standardInput = FileHandle.nullDevice
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        p.terminationHandler = { _ in done?() }
        try p.run()
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
EOF

cat > "$APP/Contents/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.spice-watcher</string>
<key>CFBundleName</key><string>SPICE Watcher</string>
<key>CFBundleExecutable</key><string>spice-watcher</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>LSUIElement</key><true/>
<key>NSDownloadsFolderUsageDescription</key><string>Serve per trovare i file .vv di Proxmox</string>
</dict></plist>
EOF

echo "Compilo..."
xcrun swiftc "$SRC" -o "$APP/Contents/MacOS/spice-watcher"
codesign --force -s - "$APP"
open "$APP"
echo "Fatto: cerca l'icona del monitor nella barra dei menu."
