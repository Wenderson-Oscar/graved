<div align="center">

<img src="docs/icon.png" width="112" alt="">

# Graved

**Automatic voice recorder for Mac. It records your calls, meetings and dictations without pressing anything, and keeps it all on your Mac.**

macOS 15 or later · no internet · no account · free · [MIT license](LICENSE)

**English** · [Português (Brasil)](docs/pt-BR/README.md)

</div>

> [!WARNING]
> **While it is open, Graved always records.** Every conversation you have through your Mac's microphone, in any app, is recorded from start to end. It doesn't ask each time, and it keeps going with its window closed and the screen locked.
>
> It goes on like this until **you** turn it off, with **Pause Recording** or **Quit Graved**. The pause ends when you open Graved again.
>
> If you turn on **Also Record Nearby Conversations**, it also records any voice near the Mac, with no app in use. Read this before you install: [what Graved does with the microphone](PRIVACY.md).

<div align="center">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/window-dark.png">
  <img src="docs/window-light.png" width="780" alt="The Graved window: folders on the left, recordings by day on the right and the player at the bottom.">
</picture>

</div>

## What it is for

For finding out later what was said, when nobody remembered to press record.

- **You don't have to remember to record.** It starts when an app opens the microphone and ends when the app lets go of it.
- **It works with any app that uses the microphone**, with nothing to set up: Zoom, Microsoft Teams, Google Meet, WhatsApp, FaceTime.
- **It is easy to find later.** Each recording carries the day, the time and the name of the app. Folders can fill on their own, by length.
- **It is all yours.** Ordinary audio files, on your Mac, with no internet, no account and no subscription.

It records the microphone, not the sound of the call: **with headphones, only your own voice is kept**. It also doesn't transcribe or summarize.

## What it records

| Situation | Out of the box | With **Also Record Nearby Conversations** on |
|---|---|---|
| Call, meeting or dictation in an app | Records from start to end | Records from start to end |
| Conversation near the Mac, no app | Doesn't record | Records, until 30 s of silence |
| Silence, no app | Microphone closed | Listens, but keeps nothing |
| You are muted in the call | **Records**, while the app keeps the microphone open | **Records anyway** |
| Window closed or screen locked | No change | No change |
| Paused or quit | Microphone closed | Microphone closed |
| You switched to another account on the Mac | Microphone closed | Microphone closed |

A recording takes the name of the app that was using the microphone. With no app, it shows up as **Nearby**. After 1 hour it continues in a new file, without losing anything.

Graved uses the same microphone as the app, Bluetooth headsets included. In some calls macOS doesn't say which one that is. Then it uses the microphone chosen in the Mac's **Sound** settings.

## Privacy and security

- **Everything stays on your Mac.** It doesn't use the internet, has no account, doesn't transcribe and sends no statistics.
- **The app does not encrypt the recordings.** Programs running in your Mac account can read their folder. Keep FileVault on.
- **Tell the people around you.** The law changes from place to place, and recording a conversation you are not part of can be a crime.
- **Install it only on your own Mac.** It has no hidden mode, and it was not made to watch anyone.

The details, with the commands to check it yourself, are in the [microphone policy](PRIVACY.md) and in [security](SECURITY.md).

## Install

1. Install **Xcode** from the App Store and open it once. The Command Line Tools alone are not enough.
2. In Terminal:

   ```sh
   git clone https://github.com/Wenderson-Oscar/graved.git
   cd graved
   ./install.sh
   ```

3. macOS asks if Graved can use the microphone: click **Allow**. From then on, it records on its own.

`install.sh` builds the app on your Mac, puts it in `~/Applications/Graved.app` and opens it. To update, run `git pull` and `./install.sh`; macOS asks about the microphone again.

There is no ready-made version to download: without a paid Apple signature, macOS blocks apps that come from the internet.

Made and tested on a MacBook with an Apple chip and macOS 26. It also compiles for Intel, but hasn't been tested on one yet.

## Language

Graved opens in English. For Brazilian Portuguese, click **Português** at the bottom of the folders column, or use **Language** in the menu bar icon's menu.

It changes right away. What belongs to macOS itself, such as the window for choosing a folder, changes the next time you open Graved.

## Listening

Select a recording and press the space bar to play or pause. The ← and → keys skip 15 seconds.

The menu next to the play buttons changes the speed, from 0.5× to 3×. It stays that way for the next recordings, until you change it.

## Folders

- **Create**: **New Folder**, at the bottom of the left column. For a subfolder, right-click a folder and choose **New Subfolder**.
- **Put away**: drag a recording onto a folder, or select it and use **Move to**. Hold ⌘ or ⇧ to select several.
- **Fill on its own**: when you create a folder, or with **Receive Recordings Automatically** inside it, choose a length from 1 to 60 minutes. New recordings of that length or more go straight there. If they fit in more than one folder, they go to the one that asks for more minutes.
- **Take out of Graved**: **Move to**, **Somewhere Else on This Mac**. It leaves the list and stays in the folder you choose.
- **Rename, put inside another, delete**: right-click the folder. If it has recordings, Graved asks whether they go to **No Folder** or to the Trash.

Moving and deleting have **Undo** (⌘Z) for 10 seconds.

## Where recordings are

- New recording: `~/Music/Graved/2026-12-29/14h32m05 WhatsApp.m4a`
- In one of your folders: `~/Music/Graved/Work/Clients/2026-12-29 14h32m05 WhatsApp.m4a`

They are ordinary files and folders: they open anywhere, and what you change in Finder shows up in Graved. Nothing is deleted automatically.

Each hour takes about 29 MB. While it is being recorded it takes about 700 MB, until it ends and is compressed.

## The menu bar icon

- **Green ring**: open, waiting to record.
- **Red disc**: recording.
- **Pause sign, no color**: paused.
- **Orange triangle**: not recording. Click to see why.

The orange microphone next to it and the orange dot near the clock belong to macOS: they show that some app has the microphone open. With **Also Record Nearby Conversations** on, they stay there all the time.

Closing the window stops the recording you are playing, but Graved keeps recording.

## What it doesn't do

- It doesn't record what plays in your headphones: on a call with headphones, only your voice is kept.
- It doesn't transcribe or summarize. The files are ordinary `.m4a`: they open in any program that does.
- It doesn't record while the Mac is asleep. With the lid closed, a MacBook turns off its own microphone.
- It doesn't tell voices apart: other people, or a video on the speakers, are recorded too.
- It doesn't record Siri. The Dictation that comes with macOS may be left out too, because it uses the same service.

## Uninstall

1. In the Graved menu, uncheck **Open at Login** and click **Quit Graved**.
2. In Terminal, before you delete the app, remove the microphone permission and the preferences:

   ```sh
   tccutil reset Microphone local.graved
   defaults delete local.graved
   ```

3. Delete `~/Applications/Graved.app`.

The recordings stay in `~/Music/Graved`. If you no longer want them, delete that folder too.

## Contributing

Help is welcome, in English or Portuguese, and you don't need to know how to code. What helps the most right now:

- **Try it on another Mac.** It hasn't been tested on Intel or on macOS 15 yet.
- **Try it with the apps you use**, and tell us if a recording is missing, starts late or ends early.
- **Fix or improve something.** [CONTRIBUTING.md](CONTRIBUTING.md) shows how to build it, test it and send the change.

If Graved is useful to you, a ⭐ helps other people find it.

Found a bug? Open an issue **without attaching your recordings or anyone else's**. If it is a security flaw, follow [SECURITY.md](SECURITY.md).

## License

[MIT](LICENSE): you can use, change and share it, even commercially, as long as you keep the copyright notice. It comes with no warranty. If you share a modified version, please give it another name and icon, so that nobody takes it for this one.

The names and icons of other apps belong to their owners. Graved has no connection with them.
