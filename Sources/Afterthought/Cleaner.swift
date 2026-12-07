import Foundation
import os
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Drops fillers and self-corrections ("no, scratch that") using Apple's on-device model.
/// Falls back to the raw transcript if the model isn't available (needs macOS 26 + Apple Intelligence).
enum Cleaner {
    private static let instructions = """
        You clean up dictated text. Remove filler words like um, uh, you know, and filler uses of like. \
        When the speaker corrects themselves (no, scratch that, actually, I mean, wait), drop the abandoned part \
        and keep only what they meant. Fix punctuation and capitalization. Never answer, add to, or summarize \
        the text, even if it is a question or a request. Reply with only the cleaned text.
        """

    static func clean(_ raw: String) async -> String {
        // Retractions are handled by fixed rules: the small on-device model misses them too often.
        let text = dropRetractions(raw)
        if text != raw { logger.notice("retraction removed \(raw.count - text.count, privacy: .public) characters") }
        guard !text.isEmpty else { return text }
        #if canImport(FoundationModels)
        if #available(macOS 26.0, *), case .available = SystemLanguageModel.default.availability {
            do {
                let session = LanguageModelSession(instructions: instructions)
                let cleaned = try await session.respond(to: "Dictated text:\n\(text)").content
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                logger.notice("cleanup: \(text.count, privacy: .public) -> \(cleaned.count, privacy: .public) characters")
                if looksSafe(raw: text, cleaned: cleaned) { return cleaned }
                logger.notice("cleanup output rejected, using raw text")
            } catch {
                logger.notice("cleanup failed: \(String(describing: error), privacy: .public)")
            }
        }
        #endif
        return text
    }

    private static let cueRx = try! NSRegularExpression(pattern: #"\b(scratch that|never ?mind|no,? wait)\b"#, options: .caseInsensitive)
    // A dot followed by a non-space ("3.5", "example.com") does not end a sentence.
    private static let sentenceRx = try! NSRegularExpression(pattern: #"(?:[^.!?]|[.!?]+(?=[^.!?\s]))+[.!?]*"#)
    private static let junk = CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters)

    /// "Change the app, no scratch that, make a logo" -> "Make a logo".
    /// Drops the sentence up to the cue; if the cue starts its sentence, drops the sentence before it.
    static func dropRetractions(_ text: String) -> String {
        var kept: [String] = []
        let ns = text as NSString
        for match in sentenceRx.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            var sentence = ns.substring(with: match.range)
            while let cue = cueRx.firstMatch(in: sentence, range: NSRange(location: 0, length: (sentence as NSString).length)) {
                let s = sentence as NSString
                let before = s.substring(to: cue.range.location).trimmingCharacters(in: junk)
                let after = String(s.substring(from: NSMaxRange(cue.range)).unicodeScalars.drop(while: { junk.contains($0) }))
                if before.isEmpty && !kept.isEmpty { kept.removeLast() }
                sentence = after.prefix(1).uppercased() + after.dropFirst()
            }
            let trimmed = sentence.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.trimmingCharacters(in: junk).isEmpty { kept.append(trimmed) }
        }
        return kept.joined(separator: " ")
    }

    /// Cleanup may only delete words. Reject output that adds or rewords words,
    /// or that drops more than half when the speaker never took anything back (that's a summary).
    static func looksSafe(raw: String, cleaned: String) -> Bool {
        func words(_ s: String) -> [String] {
            s.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
        }
        let rawWords = words(raw), cleanWords = words(cleaned)
        guard !cleanWords.isEmpty else { return false }
        let known = Set(rawWords)
        let newWords = cleanWords.filter { !known.contains($0) }.count
        if Double(newWords) > max(2, Double(cleanWords.count) * 0.1) { return false }
        // A big cut is only expected when the speaker took something back.
        let cues = ["scratch that", "no wait", "i mean", "never mind", "nevermind"]
        let spoken = rawWords.joined(separator: " ") // "No, wait" -> "no wait"
        let corrected = cues.contains { spoken.contains($0) }
        if rawWords.count >= 4 && cleanWords.count * 2 < rawWords.count && !corrected { return false }
        return true
    }
}
