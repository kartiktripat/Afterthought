import AppKit
import os

enum Paster {
    /// Types `text` into the focused field by pasting it, then puts the old clipboard back.
    static func paste(_ text: String) {
        guard !text.isEmpty else { logger.notice("nothing to paste"); return }
        logger.notice("pasting \(text.count, privacy: .public) characters with Cmd+V")
        let pb = NSPasteboard.general
        let old = pb.string(forType: .string) // shortcut: restores plain text only, not images/files; save all items if that matters
        pb.clearContents()
        pb.setString(text, forType: .string)
        guard AXIsProcessTrusted() else {
            // Cmd+V would be silently dropped, so leave the text on the clipboard rather than lose it.
            logger.notice("no Accessibility permission: text left on clipboard")
            NSSound.beep()
            return
        }

        let src = CGEventSource(stateID: .combinedSessionState)
        let vKey: CGKeyCode = 9 // shortcut: "V" on QWERTY layouts; look it up via the keyboard layout if the user switches layouts
        for down in [true, false] {
            let e = CGEvent(keyboardEventSource: src, virtualKey: vKey, keyDown: down)
            e?.flags = .maskCommand
            e?.post(tap: .cghidEventTap)
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            guard let old else { return }
            pb.clearContents()
            pb.setString(old, forType: .string)
        }
    }
}
