---
name: Atempo
description: A quiet macOS time tracker with a warm, editorial identity.
colors:
  primary: "#E2D5C0"
  background: "#100F0E"
  surface: "#1C1B18"
  foreground: "#F4F0E8"
  muted: "#BEB8AE"
  line: "#44413C"
  on-primary: "#100F0E"
  focus: "#ABC7B3"
  violet: "#BFB3C9"
  amber: "#D1A175"
  pink: "#D49EA3"
  cyan: "#96BAC7"
typography:
  display:
    fontFamily: "New York, ui-serif"
    fontSize: "29pt"
    fontWeight: 400
  timer:
    fontFamily: "SF Pro Display, system-ui"
    fontSize: "80pt"
    fontWeight: 300
    letterSpacing: "-2pt"
  body:
    fontFamily: "SF Pro Text, system-ui"
    fontSize: "13pt"
    fontWeight: 400
rounded:
  small: "5pt"
spacing:
  xs: "4pt"
  sm: "8pt"
  md: "16pt"
  lg: "24pt"
  xl: "32pt"
components:
  button-primary:
    backgroundColor: "{colors.foreground}"
    textColor: "{colors.on-primary}"
    rounded: "{rounded.small}"
    padding: "10pt 21pt"
---

# Atempo

The timer should be the first thing you can read across a desk. Use restrained serif titles, light tabular numbers and native controls. The horizon symbol evokes a rising sun and the marks on a clock. The same motif appears in the separate Astro project.

## First session

Open with a breath. It is the primary action and continuing without it sits right below. The guide fades away, the moon rises to the center and the mountain settles at the foot of the screen. Breathing in gathers loose grains into the moon. Breathing out lets them drift. Words change with each phase and a quiet Continue stays available. When it ends, the same landscape returns to its place and the hiker walks on to the next question. Reduce Motion cross-fades and keeps the moon still while the words change.

Use one question at a time. Each step has a fixed place on the trail, so the hiker never walks back when the route changes. Keep the landscape beside the controls on Mac and above the question on iPhone. What a person picks appears on the mountain: a flag at the summit for a task, cairns along the trail for timers, a full moon for calm sessions, mist that opens when apps are blocked and footprints behind the hiker when time is recorded. Every mark uses dots or ink from the existing palette. Always allow leaving the guide. Show a quiet invitation to rest when a person reaches their chosen time, with no streaks, penalties or automatic stops.

## A paused app

Opening a blocked app on Mac shows the mountain instead, across the whole display. The hiker stands still at the point this session has reached. Name the app, say one calm sentence and make breathing the primary action. The breath uses the same scene as the guide: the moon rises, fills and empties once, then everything returns to its place. Afterwards show the person’s own task as the heading and the time left, with going back as the primary action. Pausing the session to open the app appears only after the breath, in plain words. Escape always goes back. Never count attempts, scold or close an app. In pickers, a blocked app fades and loses its color, with a pause badge.

## A break

When focus ends, the mountain covers every display. The hiker walks in from the edge, asks for a rest in one short sentence and sits down on a stone. The moon gathers its grains as the break passes and is full when it ends. Keep the words near him, then the time left, then quiet ways out: more focus, skipping and hiding. None of them is a primary action, because resting needs no button. Suggest one small thing to do away from the screen. When the break is over he stands up and starting focus becomes the primary action. Warn before covering the screen with a small panel that never takes the keyboard. Ignore keys for a moment after the screen changes, since someone may still be typing. Escape always gives the screen back. Reduce Motion shows him already seated.

## Focus

Keep the time on the left and the mountain on the right. The hiker follows elapsed focus time, holds position when paused, climbs ever more slowly without arriving in a session with no limit, and stays at the summit until the next interval starts. Reduce Motion removes the walking cycle. The minute and second readout remains available in every state.

During breaks, the dashboard shows the local olive illustration with a silent foliage loop. Keep the original still with Reduce Motion or unavailable playback. Omit the olive from the menu panel and let the panel size itself to fit its controls.

The menu panel is the walker’s trip and is 360pt wide. The mountain reaches both edges and the trail is the only progress indicator. Time sits in the sky at the left, and the flag past the summit carries the arrival time at its right, so the walker can arrive without covering it. Footprints mean recorded app time. Plain marks mean it is off. Only state moves things: he walks and the flag flies while the timer runs, he sits and the cloth drops during a pause, and nothing is drawn when the panel is closed. Every gesture on the mountain has a button with the same effect. The main button keeps its place in every state.

Use one high-contrast primary action, human-readable sentence case and a visible check for profile selection. Small dots, one for each session of the cycle, and an explicit count describe where it is. Settings draw the whole cycle to scale, with focus in the accent and rest in sage. Keep pause, resume, ending early and starting a different interval available in the appropriate states.

Lunch is the same mountain with a small fire, in the accent and on ink logs. Show the time to be back instead of a countdown. Going on is always the person’s choice, so ask when the time passes and wait. In the menu panel he stops where he is on the trail and sits there. Time AFK is the same scene without the fire, which belongs to lunch. One button leaves: it says lunch until the day’s lunch has happened, then AFK.

## The workday

It is quieter than the timer: one line above it in the window, and one below the trip in the menu panel. The accent fills what was worked, from the check in to the end that was set, with gaps for lunch and time AFK. A small dot marks now. Ask at the top of the display with the same small panel as a break’s warning, never during focus, and take silence as “later”. Offer the time that was set when the answer comes late. Confirm a check in or out in the same place for a few seconds. Say how long the day was and nothing about whether it was enough, late or early. When the app had to guess an end, mark it with ≈ and say so.

## The hiker

The hiker is one flat silhouette in ink. Character comes from how he moves, not from details. Keep the brimmed hat, the pack and the pole, since they still read at 21 points. The pack is his only color and uses the accent, like his footprints and the flag. The far leg is ink one small step back, equally soft in light and dark: visible, never a second color. Do not add a face, clothes, seams, shading or grain. Only his stone keeps the mountain’s fine dots. A planted foot never slides along the trail.

## The day

Show today’s focus as one total. Use the accent for this device and sage for the others, always with their names and times, on a single quiet bar. A day without a limit shows the total and no empty bar. Adjust the goal in half hours around one large serif value, with common choices underneath. Never treat a longer day as better.

## Review

Separate activity with fine rules and generous space. Screen time uses sand, active focus uses sage and completed Pomodoros use muted violet. Use clay for communication, rose for entertainment and mineral blue for hourly totals and Other. Avoid moral judgments and scores. Pair colors with names, durations and a dashed focus indicator. Preserve local app icons in their original colors.

## Native behavior

The sidebar starts at 200pt. The Sielio account sits at its foot, as in Calendar: an initial and a name, or a quiet invitation to create one. The window supports 850 × 620 and larger. Keep keyboard access, VoiceOver labels, inline error recovery and sample-data labeling. Preserve native settings forms, permission prompts, confirmation dialogs and the Atempo sunrise as a monochrome menu bar template.

Both the app and website follow the system by default. Each also offers an independent Light or Dark override. Dark uses the palette above. Light uses warm paper (#F7F4ED), dark ink (#25221D), brown accents (#705330) and stronger colors for chart marks and text. The mountain and the olive use dark strokes on light paper, including the moving canopy. Preserve the colors of photographs and app icons. The system menu bar icon remains a template in both modes.
