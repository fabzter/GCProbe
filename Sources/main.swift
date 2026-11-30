//
//  main.swift
//  GCProbe — a macOS GameController framework inspector
//
//  Shows exactly what macOS's GameController framework reports for every
//  connected controller: identity, category, every button/axis/dpad value,
//  live event log. Built for diagnosing dead or partial controller input —
//  see README.md for why this needs to be a signed .app to work at all.
//

import GameController
import AppKit
import Foundation

// MARK: - Logging

let logURL = URL(fileURLWithPath: NSHomeDirectory() + "/Library/Logs/GCProbe.log")
var logLines: [String] = []
let logLock = NSLock()

func logLine(_ s: String) {
    let stamped = "\(ISO8601DateFormatter().string(from: Date())) \(s)"
    logLock.lock()
    logLines.append(stamped)
    try? logLines.joined(separator: "\n").write(to: logURL, atomically: true, encoding: .utf8)
    logLock.unlock()
}

// MARK: - Formatting helpers

func fmt(_ v: Float) -> String { String(format: "%+.2f", v) }

func buttonState(_ b: GCControllerButtonInput) -> String {
    b.isPressed ? "■" : "□"
}

func describeExtended(_ eg: GCExtendedGamepad) -> String {
    let d = eg.dpad
    let ls = eg.leftThumbstick
    let rs = eg.rightThumbstick
    return String(
        format: "dpad %@%@%@%@ xy(%@,%@)  L(%@,%@)  R(%@,%@)  A%@ B%@ X%@ Y%@",
        buttonState(d.up), buttonState(d.down), buttonState(d.left), buttonState(d.right),
        fmt(d.xAxis.value), fmt(d.yAxis.value),
        fmt(ls.xAxis.value), fmt(ls.yAxis.value),
        fmt(rs.xAxis.value), fmt(rs.yAxis.value),
        buttonState(eg.buttonA), buttonState(eg.buttonB),
        buttonState(eg.buttonX), buttonState(eg.buttonY)
    )
}

// MARK: - Window

final class ProbeWindowController: NSObject, NSWindowDelegate {
    let window: NSWindow
    let statusLabel: NSTextField
    let padLabels: [NSTextField]
    let logView: NSTextView
    let scrollView: NSScrollView

    override init() {
        window = NSWindow(
            contentRect: NSRect(x: 160, y: 160, width: 860, height: 560),
            styleMask: [.titled, .closable, .resizable, .miniaturizable],
            backing: .buffered, defer: false
        )
        window.title = "GCProbe"
        window.minSize = NSSize(width: 640, height: 420)

        statusLabel = NSTextField(frame: .zero)
        statusLabel.isEditable = false
        statusLabel.isBezeled = false
        statusLabel.backgroundColor = .clear
        statusLabel.font = NSFont.systemFont(ofSize: 13, weight: .medium)
        statusLabel.stringValue = "Scanning for controllers…"

        var labels: [NSTextField] = []
        for _ in 0..<4 {
            let l = NSTextField(frame: .zero)
            l.isEditable = false
            l.isBezeled = false
            l.backgroundColor = .clear
            l.font = NSFont.monospacedSystemFont(ofSize: 11.5, weight: .regular)
            l.stringValue = ""
            l.lineBreakMode = .byTruncatingTail
            labels.append(l)
        }
        padLabels = labels

        logView = NSTextView(frame: .zero)
        logView.isEditable = false
        logView.font = NSFont.monospacedSystemFont(ofSize: 11, weight: .regular)
        logView.backgroundColor = NSColor(white: 0.08, alpha: 1)
        logView.textColor = NSColor(white: 0.9, alpha: 1)

        scrollView = NSScrollView(frame: .zero)
        scrollView.documentView = logView
        scrollView.hasVerticalScroller = true

        super.init()

        // layout
        let content = NSView(frame: window.contentRect(forFrameRect: window.frame))
        window.contentView = content

        statusLabel.frame = NSRect(x: 14, y: content.bounds.height - 34, width: content.bounds.width - 28, height: 20)
        statusLabel.autoresizingMask = [.width, .minYMargin]
        content.addSubview(statusLabel)

        var y = content.bounds.height - 60
        for l in padLabels {
            l.frame = NSRect(x: 14, y: y, width: content.bounds.width - 28, height: 18)
            l.autoresizingMask = [.width, .minYMargin]
            content.addSubview(l)
            y -= 22
        }

        scrollView.frame = NSRect(x: 10, y: 10, width: content.bounds.width - 20, height: y - 16)
        scrollView.autoresizingMask = [.width, .height]
        content.addSubview(scrollView)

        window.delegate = self
        window.makeKeyAndOrderFront(nil)
    }

    func appendLog(_ s: String) {
        logView.string += s + "\n"
        logView.scrollToEndOfDocument(nil)
    }

    func windowWillClose(_ notification: Notification) {
        NSApplication.shared.terminate(nil)
    }
}

// MARK: - Controller tracking

final class ControllerMonitor {
    let ui: ProbeWindowController
    var wiredControllers = NSHashTable<GCController>.weakObjects()

    init(ui: ProbeWindowController) {
        self.ui = ui
    }

    func start() {
        NotificationCenter.default.addObserver(
            forName: .GCControllerDidConnect, object: nil, queue: .main
        ) { [weak self] note in
            guard let self, let c = note.object as? GCController else { return }
            self.onConnect(c)
        }
        NotificationCenter.default.addObserver(
            forName: .GCControllerDidDisconnect, object: nil, queue: .main
        ) { [weak self] note in
            guard let self, let c = note.object as? GCController else { return }
            let msg = "DISCONNECT: \(c.vendorName ?? "?")"
            logLine(msg)
            self.ui.appendLog(msg)
        }
        // catch controllers already connected at launch
        for c in GCController.controllers() { onConnect(c) }
    }

    func onConnect(_ c: GCController) {
        let msg = "CONNECT: \(c.vendorName ?? "?") [\(c.productCategory)]"
        logLine(msg)
        ui.appendLog(msg)
        wireEvents(c)
    }

    func wireEvents(_ c: GCController) {
        guard let eg = c.extendedGamepad else {
            let msg = "  note: no extendedGamepad profile on \(c.vendorName ?? "?")"
            logLine(msg)
            ui.appendLog(msg)
            return
        }
        eg.dpad.valueChangedHandler = { [weak self] (pad, x, y) in
            let msg = String(
                format: "DPAD  x:%+.0f y:%+.0f  up:%d down:%d left:%d right:%d",
                x, y,
                eg.dpad.up.isPressed, eg.dpad.down.isPressed,
                eg.dpad.left.isPressed, eg.dpad.right.isPressed
            )
            logLine(msg)
            self?.ui.appendLog(msg)
        }
        eg.leftThumbstick.valueChangedHandler = { [weak self] (_, x, y) in
            let msg = String(format: "LSTICK x:%+.2f y:%+.2f", x, y)
            logLine(msg)
            self?.ui.appendLog(msg)
        }
        eg.rightThumbstick.valueChangedHandler = { [weak self] (_, x, y) in
            let msg = String(format: "RSTICK x:%+.2f y:%+.2f", x, y)
            logLine(msg)
            self?.ui.appendLog(msg)
        }
        let faceButtons: [(String, GCControllerButtonInput)] = [
            ("A", eg.buttonA), ("B", eg.buttonB), ("X", eg.buttonX), ("Y", eg.buttonY),
        ]
        for (name, btn) in faceButtons {
            btn.pressedChangedHandler = { [weak self] (_, _, pressed) in
                let msg = "BTN   \(name) \(pressed ? "pressed" : "released")"
                logLine(msg)
                self?.ui.appendLog(msg)
            }
        }
    }

    func refresh() {
        let pads = GCController.controllers()
        if pads.isEmpty {
            ui.statusLabel.stringValue = "No controllers — press any controller button to wake it"
        } else {
            ui.statusLabel.stringValue = "\(pads.count) controller\(pads.count == 1 ? "" : "s") — log: \(logURL.path)"
        }
        for (i, label) in ui.padLabels.enumerated() {
            guard i < pads.count else { label.stringValue = ""; continue }
            let c = pads[i]
            if let eg = c.extendedGamepad {
                label.stringValue = "pad\(i) \(c.vendorName ?? "?") [\(c.productCategory)]  " + describeExtended(eg)
            } else {
                label.stringValue = "pad\(i) \(c.vendorName ?? "?") [\(c.productCategory)]  (no extendedGamepad profile)"
            }
        }
    }
}

// MARK: - App entry

logLine("GCProbe start")

let app = NSApplication.shared
app.setActivationPolicy(.regular)

let ui = ProbeWindowController()
app.activate(ignoringOtherApps: true)

let monitor = ControllerMonitor(ui: ui)
monitor.start()

Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { _ in
    monitor.refresh()
}

logLine("window live, monitoring")
ui.appendLog("GCProbe live — press buttons / move sticks. Full log: \(logURL.path)")

app.run()
