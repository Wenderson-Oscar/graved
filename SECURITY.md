# Security

**English** · [Português (Brasil)](docs/pt-BR/SECURITY.md)

## Found a flaw?

Don't open an issue: issues are public. On the project's GitHub page, go to **Security** and click **Report a vulnerability**. Only the maintainer receives it.

Say what happens and how to repeat it, in English or Portuguese. **Don't send your recordings or anyone else's.**

This is a personal project, with no guaranteed response time. Fixes only go into the newest version.

## What protects your recordings

- The `~/Music/Graved` folder is closed to the other accounts on the Mac, unless you share it yourself.
- The app asks for a single permission, the microphone, and has no network code.
- It runs with the macOS protection that keeps other programs from getting inside it to use that permission (*hardened runtime*).
- In the macOS log, which other programs can read, it writes only technical messages: no file, app or microphone names. They do show the time each microphone was opened.
- There are no third-party libraries: only what already comes with macOS.

## What it doesn't protect

- **The app does not encrypt the recordings.** Any program running in your account can read them. Keep FileVault on.
- **It can be a way around the microphone permission.** A program in your account that macOS doesn't let use the microphone can still read the recordings. It can also turn on **Also Record Nearby Conversations** without asking you, which takes effect the next time Graved opens. Only keep Graved on a Mac where you trust the programs.
- **macOS does not isolate the app** (*sandbox*). A flaw in it would reach as far as your account does.
- **Apple has not checked this app.** It is built and signed on your own Mac. Don't open a ready-made Graved that someone sent you: build it from here.
- To find out the name of the app that is using the microphone, it calls an internal macOS function, `responsibility_get_pid_responsible_for_pid`. Apple can change that function at any time.

What the app records, where it keeps it and who can listen is in [PRIVACY.md](PRIVACY.md).
