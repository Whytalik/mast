# Mast design system

A small, quiet departure board: times, words, thin lines, and two colors that mean something. Values live in `Sources/MastApp/DesignSystem/Theme.swift`, controls in `Controls.swift`, the mark in `Icons.swift`. Nothing outside that folder defines a color, a font or a corner.

`build/mast --render <folder>` draws every screen with sample data. Look at the pictures after each change.

Two versions were tried before this one: a heavy board with a white boarding pass (too massive, and its white card would light up a dark room), and pure black and white (lifeless). Stay between them.

## Character

- Calm and exact. A fact and a time, never praise, blame, streaks or goals.
- Strict without shouting: what cannot be changed now is dimmed, and one line says why.
- Light on its feet: hairlines on the board, flat cards for settings, small type, one large figure per screen.
- Never a lamp: dark at all hours, no large light areas anywhere.

## Principles

1. Decide once, calmly. Settings are for the calm moment, enforcement for the weak one.
2. Say what will happen before it happens, and never cost anyone their work.
3. Strictness does not weaken: no close button on a break, two postponements. The ways out are counted: an hour with everything open and no breaks, three times a day, and five days off a year. With a PIN both stay hidden until it is entered; both are over by themselves. A looser limit counts only from the next day; closing again is always one click.
4. Be honest about the ways around Mast.
5. The same respect for a person who limits themselves and for a child whose Mac was set up by a parent.

## Color (`Ink`)

| Name | Value | Use |
|---|---|---|
| `ground` | `#11161D` | window |
| `raised` | `#171D26` | the pass, dialogs, hints |
| `faint` | `#202833` | quiet buttons, fields, chosen days |
| `line` | `#28313D` | hairlines, empty tracks |
| `text` | `#E8EBEE` | text |
| `soft` | `#95A1AF` | secondary text |
| `signal` | `#F0C850` | open, on, now, the main button |
| `night` | `#8FAEF5` | everything about the night |
| `stop` | `#FF8A73` | errors and removing |
| `screen` | `#07090D` | break screen |

Color stays on small things: an icon, a time, a switch, a thin bar. It never says something alone; a word stands next to it.

## Type (`Face`)

The system font, San Francisco, so that a group name in any language keeps one face (a bundled Latin font mixed two in one line). Its condensed width for times and countdowns: 84 in the window, 190 on the break screen, 20–24 in rows; `Face.figure` draws them slightly smaller than the number given. Regular width for everything else: 14, rows 15, notes 11–12, setup titles 26. Figures are monospaced.

## Icons

SF Symbols, outline, 12–14 points: on tabs, board rows and the facts of the pass. An icon always has a word next to it and is hidden from VoiceOver.

## Space and shape

Steps 4, 8, 14, 22, 36 (`Space`). Corners 5, the pass 12. No shadows and no gradients. Groups and sections are flat `raised` cards, always: opening a group only adds blocks under an unchanged header. The pass keeps two notches and a dashed tear line; the button sits below it.

## Controls

| Control | Behavior |
|---|---|
| `PlainButton` | `main` (one per view, yellow), `quiet`, `remove` |
| `InkToggle` | yellow when on, an outline when off |
| `DayPicker` | seven days, Monday first |
| `Stepper2` | minutes with minus and plus, in steps |
| `TimeStrip` | a day as a line with two handles, 15 minute steps; the night line is blue and starts at noon so that the night is one piece |
| `BoardField` | text field |
| `PinSheet` | a pad for 4 to 8 digits, or the 6 of a paired phone, also from the keyboard. The QR code beside it is the one light area, 164 points: not every phone reads a dark one |
| `PassShape`, `TearLine` | the pass |

Keep the system control underneath (a `ButtonStyle`, a `ToggleStyle`), or give a full accessibility replacement. A focused control has a yellow ring.

## Tickets

The break shows a dark ticket (`ground`) on almost black (`screen`), with a stub that holds the time to come back and the way out. The ticket is never light. From 20:00 to 7:00 it is dimmed to 60% and appears over 2 seconds.

The night does not cover the screen: a small ticket in the top right corner counts down the last minute, and the apps stay within reach.

The reminder to rest the eyes is a wide `raised` banner in the middle of every display, without a button or a countdown: whoever follows it does not look at the screen. Work goes on under it.

## Motion

Things move only when a fact changes, for 0.15–0.25 s. With Reduce Motion nothing moves and overlays appear at once.

## Words

Short sentences, sentence case, everyday words: sites are *open* or *closed*, apps *sleep* and *wake up*. Say what will happen and when.

## Mark

A mast with a sail, and a yellow rope tied around it three times: Odysseus had himself bound to the mast before the sirens sang. In the menu bar it is one color; a dot appears at night.
