# What Graved does with the microphone

**English** · [Português (Brasil)](docs/pt-BR/PRIVACY.md)

**While it is open, Graved always records.** Every conversation you have through your Mac's microphone, in any app, is recorded without asking you each time. It goes on like this until you turn it off.

Everything stays **only on your computer**. Nothing is sent anywhere, not even to whoever makes Graved.

This page is about version 1.0, from December 2026.

## When it listens and when it records

Graved has access to the **whole microphone**: to everything the microphone picks up, not just your calls. You choose between two ways of working.

### Out of the box: only when an app uses the microphone

The microphone stays closed until some app opens its own. Then Graved records **everything the microphone picks up**, from start to end, with or without a voice.

When the app lets go of the microphone, Graved listens for about 5 more seconds, in case the app comes back. If it does, the recording goes on, with those seconds included. If it doesn't, at most the first 2 stay in the recording, and Graved closes the microphone.

That goes for any app that uses the microphone: calls, meetings, dictation, voice messages. It doesn't ask or warn you each time. The exception is Siri, which macOS keeps listening all the time. The Dictation that comes with macOS uses the same service as Siri and may be left out too.

### With “Also Record Nearby Conversations” on

This option is in the menu bar icon's menu and comes turned off. With it on, the microphone stays open all the time, **with or without an app in use**.

- **Someone talks near the Mac:** it records, from 2 seconds before the voice, and ends after 30 seconds of silence. That includes other people in the room and the voice in a video on the speakers. The exception is while you play a recording in Graved on the Mac's speakers: voices don't count then. Nothing new starts, and the one in progress ends after 30 seconds.
- **An app uses the microphone:** it records from start to end, as above, plus up to 2 seconds from before the app opened it.
- **Nobody talks and no app is using it:** the sound stays in memory for up to 6 seconds and is gone. It doesn't go to the disk.

What tells whether there is a voice is a feature of macOS itself, running on your Mac. It doesn't understand the words or recognize who is speaking. It can also be wrong: a noise that sounds like a voice can become a recording.

### What does **not** make it stop

- **Closing the window.** It stays in the menu bar.
- **Locking the screen.**
- **Muting yourself in the call.** Mute belongs to the call app. Graved listens to the microphone directly and records what you say while that app keeps the microphone open.

### What makes it stop

- **Pause Recording**, in the menu or in the window: closes the microphone and saves what was being recorded. The pause lasts until you resume **or open the app again**.
- **Quit Graved.**
- **Taking away the permission** in System Settings, Privacy & Security, Microphone, and quitting Graved. Without it, Graved hears nothing when it opens again.
- **The Mac going to sleep.** During a recording, though, Graved doesn't let the Mac fall asleep on its own.
- **Less than 2 GB free on the disk.** It saves what it has and starts again by itself when there is room.
- **Switching to another account on the same Mac** (*fast user switching*). It saves what it has, closes the microphone and starts again by itself when you come back to yours.

If **Open at Login** is checked (it comes unchecked), Graved starts again every time you log in, with only the icon showing and no window.

## How to tell if it is listening

While it is open, Graved shows an icon in the menu bar: green when it is listening or waiting for an app, red when it is recording, a pause sign when you pause it. Graved has no option to hide it, but macOS can: when the menu bar is full, or in System Settings.

macOS also shows an orange dot whenever some app has the microphone open.

## What is kept

| What | Where | Until when |
|---|---|---|
| The recordings | `~/Music/Graved` | Until you delete them. Nothing is deleted automatically |
| The recording in progress | `~/Music/Graved/.em-andamento` | Until it ends. If the app crashes halfway, it is saved the next time Graved opens |
| The length each folder receives on its own | On the folder itself | Until you turn it off or delete the folder |
| The language, the playback speed, the window size, the menu option and the last folder you chose in **Somewhere Else on This Mac** | `~/Library/Preferences/local.graved.plist` | Until you delete them |

Quiet sound is made louder before it is saved, so a distant conversation can end up clear.

Each file carries the date, the time, the length, the waveform, and the name and identifier of the app that was using the microphone. **When you send a recording to someone, this can go with it**, and the file name itself shows the day, the time and the app.

Deleting in Graved moves it to the Trash. The recording is only gone for good when you empty the Trash.

## What it doesn't do

- It doesn't use the internet. There is no network code in the app: it doesn't send sound, file names or statistics.
- It tells nothing to whoever makes it: not what you record, nor that you use Graved.
- It doesn't transcribe, doesn't recognize who is speaking, and has no account and no ads.
- It doesn't record the screen, the keyboard or the sound inside other apps.
- It doesn't update itself.

## Who can listen to the recordings

- **Programs running in your Mac account:** yes. Graved **does not encrypt** the recordings: to macOS, they are files of yours like any other.
- **Other accounts on the same Mac:** no, the folder is closed to them. The exceptions are an administrator, and a folder that you share with them yourself.
- **Someone who takes your Mac while it is off:** no, if FileVault is on in System Settings, Privacy & Security.
- **Backups:** Time Machine and other services that copy the Music folder take the recordings with them.

## Other people

Graved records whoever is near the microphone, and nothing warns them that it is open.

- **Tell people before you record.** The law changes from place to place. In some, everyone has to agree, and recording a conversation you are not part of can be a crime. If in doubt, don't record.
- **Install it only on your own Mac.** It was not made to watch anyone.
- Whoever uses the app is responsible for what is recorded.

## Check it yourself

With Graved installed and open, in Terminal:

```sh
# The only permission it asks for: com.apple.security.device.audio-input, the microphone
codesign -d --entitlements - ~/Applications/Graved.app

# The internet connections it has open: none show up
lsof -nP -i -a -c Graved

# Network code, in the project folder: nothing shows up
grep -rnE "URLSession|NWConnection|CFSocket|socket\(" Sources
```

## How to stop, delete and remove

To delete a recording, press ⌫ in Graved or delete the file in Finder. To remove the app, the permission and the preferences, follow [Uninstall](README.md#uninstall).

## If this changes

When what the app does with the microphone changes, this page changes with it, and the previous text stays in the repository's history.
