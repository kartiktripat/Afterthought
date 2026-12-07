import AppKit
import os
import AVFoundation
import Speech

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let dictator = Dictator()
    private var fnDownAt: Date?
    private let fnKeyCode: UInt16 = 63 // kVK_Function (fn / Globe)
    private let holdThreshold = 0.3 // shorter presses are taps, not dictation
    private lazy var indicator = Indicator()
    private var listening = false
    private var pendingFeedback: DispatchWorkItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let icon = NSImage(named: "menubar") {
            icon.isTemplate = true // follows light/dark menu bar
            status.button?.image = icon
        } else {
            status.button?.title = "🎙"
        }
        let menu = NSMenu()
        menu.addItem(withTitle: "Hold fn to dictate", action: nil, keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Afterthought", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        status.menu = menu

        // Without Accessibility, macOS silently drops the Cmd+V that types the text.
        let opts = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        if !AXIsProcessTrustedWithOptions(opts) {
            logger.notice("no Accessibility permission")
            DispatchQueue.main.async { self.showAccessibilityHelp() }
        }
        SFSpeechRecognizer.requestAuthorization { logger.notice("speech auth = \($0.rawValue, privacy: .public)") }
        AVCaptureDevice.requestAccess(for: .audio) { logger.notice("mic granted = \($0, privacy: .public)") }

        NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] in self?.flagsChanged($0) }
        NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] _ in self?.otherKeyPressed() }
    }

    private func flagsChanged(_ event: NSEvent) {
        guard event.keyCode == fnKeyCode else { return }
        if event.modifierFlags.contains(.function) {
            guard fnDownAt == nil else { return }
            fnDownAt = Date()
            dictator.start()
            // Sound and pill only once it's clearly a hold, so fn taps and fn+key shortcuts stay silent.
            let item = DispatchWorkItem { [weak self] in self?.setListening(true) }
            pendingFeedback = item
            DispatchQueue.main.asyncAfter(deadline: .now() + holdThreshold, execute: item)
        } else if let downAt = fnDownAt {
            fnDownAt = nil
            pendingFeedback?.cancel()
            if Date().timeIntervalSince(downAt) < holdThreshold { dictator.cancel(); return }
            setListening(false)
            dictator.stop { raw in
                Task {
                    let text = await Cleaner.clean(raw)
                    await MainActor.run { Paster.paste(text) }
                }
            }
        }
    }

    // fn + another key (fn+arrows, fn+F-keys) is a shortcut, not dictation.
    private func otherKeyPressed() {
        guard fnDownAt != nil else { return }
        fnDownAt = nil
        pendingFeedback?.cancel()
        setListening(false, sound: false)
        dictator.cancel()
    }

    private func showAccessibilityHelp() {
        let alert = NSAlert()
        alert.messageText = "Afterthought can't type yet"
        alert.informativeText = "Open Privacy & Security > Accessibility. If Afterthought is listed, select it and click −. Then click +, choose Afterthought.app, and reopen Afterthought."
        alert.addButton(withTitle: "Open Settings")
        alert.addButton(withTitle: "Later")
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn,
           let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    private func setListening(_ on: Bool, sound: Bool = true) {
        guard on != listening else { return }
        listening = on
        if status.button?.image != nil {
            status.button?.contentTintColor = on ? .systemRed : nil
        } else {
            status.button?.title = on ? "🔴" : "🎙"
        }
        if on { indicator.show() } else { indicator.hide() }
        if sound { NSSound(named: on ? "Tink" : "Pop")?.play() }
    }
}
