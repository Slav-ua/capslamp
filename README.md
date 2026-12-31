# CapsLamp

[Українською](README.uk.md)

CapsLamp turns the Caps Lock light of your Mac into a status light for [Claude Code](https://code.claude.com/docs). Caps Lock itself is never switched on.

| Light | Meaning |
| --- | --- |
| Slowly brightens and dims | At least one session is working |
| Blinks twice, pauses, repeats | A session has finished or needs your answer |
| Off | Nothing is happening |
| Steady | Caps Lock is on |

- Works with Claude Code in the Claude desktop app, in a terminal and in code editors.
- Lights up the built-in keyboard and external ones.
- Runs on macOS 13 and later, on Intel and Apple silicon.
- Stays dark for scheduled tasks until one of them needs an answer, and for `claude -p`.

You don’t need a new Mac: CapsLamp runs even on a 2017 MacBook Pro (Intel) with macOS 13.7, and it has also been tested with a wired Apple Keyboard. The Apple silicon version builds but has not been tried on a real keyboard yet. Reports are welcome.

## Install

```
curl -fsSL https://raw.githubusercontent.com/Slav-ua/capslamp/main/install.sh | bash
```

Then click the Caps Lock icon in the menu bar and choose **Connect to Claude Code**. This adds hooks to `~/.claude/settings.json` and saves a copy of the old file next to it.

You can also download `CapsLamp.zip` from the [releases page](https://github.com/Slav-ua/capslamp/releases/latest). The app is not notarized by Apple, so macOS blocks a copy downloaded with a browser until you allow it under System Settings → Privacy & Security.

## How the light behaves

- The waiting signal ends when you open the app the session lives in. If you are already there, it lasts 5 seconds.
- After you approve a long command, the light stays dark until that command ends.
- When you stop a session with Esc, the light goes off.
- A session that is silent for 20 minutes is treated as stopped.
- The built-in keyboard fades smoothly. External keyboards just switch on and off, so their connection stays free for typing.

## Privacy

CapsLamp never goes online. It keeps the state of each session, the name of the app it runs in and the path of its log in `~/Library/Application Support/CapsLamp`, but no prompts, answers or commands. To notice Esc, it looks for one fixed marker at the end of the session log.

## Remove

1. In the menu, untick **Connect to Claude Code** and **Start at login**.
2. Quit CapsLamp and delete it from the Applications folder.
3. Delete `~/Library/Application Support/CapsLamp`.

If you delete the app first, the hooks that remain do nothing.

## Build

`./build.sh` needs only Apple’s Command Line Tools. `./test.sh` runs the checks, and `./install.sh build/CapsLamp.zip` installs your build.

The menu items also work from a terminal:

```
/Applications/CapsLamp.app/Contents/MacOS/CapsLamp --hooks on|off|status
/Applications/CapsLamp.app/Contents/MacOS/CapsLamp --login on|off|status
```

## Good to know

Apple does not document the way the light is switched, so a macOS update could break it.

## Credits

The idea comes from [Caps Pulse](https://github.com/ilyamiskov/caps-pulse) by Ilya Miskov, an app for macOS 26 and Apple silicon. CapsLamp has its own code. The way to switch the light comes from [pi-caps-blink](https://github.com/bstncartwright/pi-caps-blink) by Boston Cartwright (MIT), see [THIRD-PARTY.md](THIRD-PARTY.md).

[MIT License](LICENSE). Not affiliated with Anthropic or Apple.
