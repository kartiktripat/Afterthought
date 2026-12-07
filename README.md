# Afterthought

A small macOS menu bar app for dictation. Hold fn (Globe), speak, let go. What you said is typed into the text field that has focus.

The menu bar icon turns red while it listens, and a small pill appears at the bottom of the screen.

## Taking words back

These phrases remove what you said before them: "scratch that", "never mind" (or "nevermind") and "no wait".

- The words in the same sentence before the phrase are dropped. "Change the app, scratch that, make a logo" becomes "Make a logo".
- If the phrase starts a sentence, the sentence before it is dropped too.
- This always applies, even when you mean the words literally.

If Apple's on-device model is available, it then removes filler words, handles other self-corrections and fixes punctuation. If its output adds too many new words or cuts too much, it is ignored.

## Requirements

- macOS 13 or later.
- AI cleanup needs macOS 26 with Apple Intelligence. Without it you get the transcript as heard, with only the phrase rules above applied.
- To build: Xcode or the Command Line Tools with Swift 5.9 or later. Build with the macOS 26 SDK or later, or AI cleanup is left out.

## Build and install

```
bash build.sh
open /Applications/Afterthought.app
```

`build.sh` builds the app, quits a running copy and installs it to /Applications, replacing any older one.

## Permissions

1. Allow Microphone and Speech Recognition when asked.
2. In System Settings > Privacy & Security > Accessibility, add /Applications/Afterthought.app. Then quit it from the menu bar and open it again.
3. Set System Settings > Keyboard > "Press globe key to" to **Do Nothing**. Otherwise fn also opens emoji or dictation.

## Signing

With ad-hoc signing, macOS drops the Accessibility permission on each rebuild. To avoid that, create a Code Signing certificate named `Afterthought Dev` in Keychain Access. `build.sh` uses it, or an `Apple Development` certificate if you have one.

If fn stops working after a rebuild, remove Afterthought from the Accessibility list, add it again and reopen the app.

## Privacy

- Speech is turned into text by Apple's speech recognizer. It runs on your Mac when your language supports that. If not, your audio may be sent to Apple's servers.
- The app does not write your dictated text to disk or to its logs.
- Text is typed by putting it on the clipboard and pressing Cmd+V. Clipboard managers may keep a copy.
- The earlier clipboard is put back only if it held text. Only the plain text is restored. If it held no text, your dictation stays on the clipboard.
- Without Accessibility permission, nothing is typed. The app beeps and leaves the text on the clipboard.

## Notes

- A quick tap of fn (under 0.3s) does nothing. fn plus another key (fn+arrows, fn+F-keys) cancels dictation.
- Logs (no dictated text): `log show --last 10m --predicate 'subsystem == "io.github.kartiktripat.afterthought"'`

## Icons

`Assets/` holds the source SVGs plus the generated `Afterthought.icns` and `menubar.png` / `menubar@2x.png` that `build.sh` copies into the app.

## License

MIT. See [LICENSE](LICENSE).
