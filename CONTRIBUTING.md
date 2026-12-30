# Contributing to Graved

**English** · [Português (Brasil)](docs/pt-BR/CONTRIBUTING.md)

Thank you for wanting to help. Write in English or Portuguese, whichever you prefer.

## Without writing code

- **Try it on another Mac.** Graved has only been tested on a MacBook with an Apple chip and macOS 26. Tell us how it goes on an Intel Mac or on macOS 15.
- **Try it with the apps you use.** If a recording is missing, starts late or ends early, open an issue with the name of the app.
- **Fix the texts.** Point out anything that is confusing or badly written, in either language.

**Never attach a recording**, yours or anyone else's: issues are public.

## What doesn't go in

People leave a microphone in Graved's hands. These would break that trust, so they are not accepted:

- hiding that it records: a mode with no icon, a disguised name, a hidden installation;
- sending recordings, names or statistics out of the Mac;
- asking for a permission other than the microphone, or adding a third-party library, without talking about it first.

## Changing the code

For anything bigger than a small fix, open an issue first and tell us the idea. That way nobody works for nothing.

1. Install Xcode, make a fork of the project and clone it.
2. Make the change.
3. Run `swift test`. It takes about 2 minutes.
4. Run `./install.sh` and try it by hand.
5. Open the pull request. Tell what changed, why, and how you checked it.

`./install.sh --build-only` builds into `build/`, without installing. If you already use Graved, `./install.sh` replaces it with your version and macOS asks about the microphone again.

### Where things are

- `Sources/Nucleo`: microphone, voice detection, the rules for when to start and stop, files and folders.
- `Sources/Graved`: menu, window, folders column and player.
- `Tests`: they use synthetic voice and temporary folders. They don't open the microphone, unless you ask, or touch your recordings.
- `App`: icon, permission text and what goes into the app besides the code.

### How it is written

- The code and its comments are in Portuguese. If you don't write Portuguese, use English and we sort it out in the review.
- Every text the app shows is written in both languages, side by side: `t("Pause Recording", "Pausar gravação")`.
- The documents also exist in both: English at the root, Portuguese in `docs/pt-BR`. If you only write one of them, say so in the pull request.
- If what Graved does with the microphone changes, [PRIVACY.md](PRIVACY.md), the table in the [README](README.md#what-it-records) and the permission text in `App` change in the same pull request.

### Useful commands

- `swift test --filter MotorTests`: runs only one group of tests.
- `MICROFONE=20 swift test --filter microfoneDeVerdade`: the only test that opens the microphone. It listens for 20 seconds, shows only numbers and the name of the app that is using the microphone, and deletes everything.
- `CARGA=1 swift test -c release -Xswiftc -enable-testing --scratch-path .build/carga --filter duasHorasOuvindo`: measures processor and memory use.
- `swift App/icone.swift`: redraws the icon.

The tests draw the window off the screen and leave the pictures in `.build/fotos`. Look at them when you change something visible.

## License and conduct

What you send is published under the same [MIT license](LICENSE) as the rest of the project.

Be kind and get to the point. Offensive comments are deleted.
