# Pawmodoro 🐾

A menu-bar focus timer for macOS. When your focus time ends, Dozy appears on
each display and keeps you company during a break. Drag her too soon and she
springs back. Once she raises a paw, click her or flick her off a screen edge
to start a full focus session.

Pawmodoro never blocks your keyboard or mouse and needs **no special
permissions** — the rest is enforced by gentle screen coverage, not by trapping
your input.

## Install & run

You build it on your own Mac, so there's nothing to download and no security
warnings to click through.

**Requirements:** macOS 14 or later, and the Xcode Command Line Tools. If you
don't have the tools, run `xcode-select --install` first (one-time).

Then, from the repo:

```sh
scripts/install.sh
```

That builds Pawmodoro, puts it in your **Applications** folder, and launches it.
Look for the **cat/paw icon in your menu bar** (top-right of the screen) — click
it and choose **Start focus**.

> Prefer to just try it without installing? `swift run Pawmodoro` builds and runs
> it in place (quit from Settings, or press Ctrl-C in the terminal).

## Using it

Click the paw to see the countdown. During focus, use **Pause**, **Resume** or
the square stop button. **Take a break now** starts a full break immediately.

Open the sliders to choose session lengths or launch at login. Pick a preset
or use the steppers for 1–60 minutes of focus and 1–30 minutes of break time.
Click **Done** to save. Changes apply the next time that phase starts, even if
you edit them while paused. The back arrow cancels. **Quit Pawmodoro** is here too.

The break clock counts down on each display. When it says **Break complete**,
click Dozy, flick her off an edge, or choose **Flick or click to focus**.
For an urgent interruption, **Emergency Shoo** (⌃⌥⌘.) starts the next focus
session early. You get three uses per day.

## Development

- **Run the tests:** `scripts/test.sh` (this machine builds with the Command
  Line Tools, so tests run through this wrapper rather than `swift test`).
- **Architecture:** pure domain logic lives in the `PawmodoroKit` library
  (fully unit-tested); the AppKit presentation lives in `Pawmodoro`.
  See `CONTEXT.md` for the glossary and `docs/adr/` for key decisions.
- **Packaging a signed, notarized release for distribution:** see
  `packaging/README.md` (needs an Apple Developer account — not required just to
  build and run locally).
