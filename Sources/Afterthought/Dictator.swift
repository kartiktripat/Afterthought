import AVFoundation
import Speech
import os

/// Readable with: log show --last 10m --predicate 'subsystem == "io.github.kartiktripat.afterthought"'
let logger = Logger(subsystem: "io.github.kartiktripat.afterthought", category: "dictation")

/// Records the mic while fn is held and transcribes it with Apple's speech recognizer.
final class Dictator {
    private let recognizer = SFSpeechRecognizer() ?? SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    private let engine = AVAudioEngine()
    private let lock = NSLock() // `request` is read from the audio thread
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var committed = "" // text from chunks the recognizer already finished
    private var segment = ""   // text of the chunk in progress
    private var recording = false
    private var restarts = 0
    private var onDone: ((String) -> Void)?
    private var session = 0 // ignores callbacks from an older recording

    private var fullText: String {
        [committed, segment].filter { !$0.isEmpty }.joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func start() {
        finish() // a previous recording still waiting for its final text gets pasted now
        cancel()
        guard let recognizer, recognizer.isAvailable else { logger.notice("speech recognizer unavailable"); return }

        let input = engine.inputNode
        input.installTap(onBus: 0, bufferSize: 1024, format: input.outputFormat(forBus: 0)) { [weak self] buffer, _ in
            self?.currentRequest()?.append(buffer)
        }
        engine.prepare()
        do { try engine.start() } catch {
            logger.notice("mic failed: \(String(describing: error), privacy: .public)")
            input.removeTap(onBus: 0)
            return
        }
        committed = ""
        segment = ""
        restarts = 0
        recording = true
        beginTask()
    }

    /// Stops listening and calls `done` once with the final text (may be empty).
    func stop(_ done: @escaping (String) -> Void) {
        guard recording, let request = currentRequest() else { return }
        recording = false
        onDone = done
        stopAudio()
        request.endAudio()
        let id = session
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in // fallback if no final result arrives
            guard let self, id == self.session else { return }
            self.finish()
        }
    }

    func cancel() {
        recording = false
        stopAudio()
        task?.cancel()
        task = nil
        setRequest(nil)
        onDone = nil
        session += 1
    }

    private func beginTask() {
        guard let recognizer else { return }
        let req = SFSpeechAudioBufferRecognitionRequest()
        req.shouldReportPartialResults = true
        req.addsPunctuation = true
        req.contextualStrings = ["Afterthought"] // bias towards the app name
        if recognizer.supportsOnDeviceRecognition { req.requiresOnDeviceRecognition = true }
        setRequest(req)

        let id = session
        // Handler runs on the main queue (recognizer.queue default).
        task = recognizer.recognitionTask(with: req) { [weak self] result, error in
            guard let self, id == self.session else { return }
            if let result { self.update(result.bestTranscription.formattedString) }
            guard result?.isFinal == true || error != nil else { return }
            if let error { logger.notice("recognizer ended: \(String(describing: error), privacy: .public)") }
            if self.recording && self.restarts < 30 {
                // Recognizer ended on its own while fn is still held (long pause or time limit):
                // keep what it heard and carry on in a new chunk.
                self.restarts += 1
                self.commitSegment()
                self.beginTask()
            } else {
                self.finish()
            }
        }
    }

    private func update(_ text: String) {
        // After a long pause the recognizer can restart its text from scratch; keep the earlier chunk.
        // shortcut: "shrank by half" is a heuristic; switch to segment timestamps if it misfires.
        if segment.split(separator: " ").count >= 3 && text.count < segment.count / 2 { commitSegment() }
        segment = text
    }

    private func commitSegment() {
        if !segment.isEmpty { committed = committed.isEmpty ? segment : committed + " " + segment }
        segment = ""
    }

    private func finish() {
        guard let done = onDone else { return }
        onDone = nil
        task = nil
        setRequest(nil)
        session += 1
        let text = fullText
        logger.notice("transcript: \(text.count, privacy: .public) characters in \(self.restarts + 1, privacy: .public) chunks")
        done(text)
    }

    private func stopAudio() {
        guard engine.isRunning else { return }
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
    }

    private func currentRequest() -> SFSpeechAudioBufferRecognitionRequest? {
        lock.lock(); defer { lock.unlock() }
        return request
    }

    private func setRequest(_ r: SFSpeechAudioBufferRecognitionRequest?) {
        lock.lock(); defer { lock.unlock() }
        request = r
    }
}
