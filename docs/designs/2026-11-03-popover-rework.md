# Popover visual rework (addendum A2)

**Card:** 1859 · **Status:** operator-approved 2026-11-03 (mock v3) · **Authority:** additive to `2026-11-02-menu-bar-countdown-design.md` r3.1 and the A1 addendum. Where this file and A1.8 / design §4 disagree, this file wins for presentation only. No behavior, data or state-machine change.

**Source of truth for look:** `assets/2026-11-03-popover-mock-v3.html` (rendered: `assets/2026-11-03-popover-mock-v3.png`). Fonts and pixel glyphs in the mock are stand-ins; the app uses system fonts and the existing icon pipeline.

**Inspiration:** a single calm tile: centered icon, plain monospaced digits, one pause glyph, a quiet gear top right (operator-supplied screenshot of FocusPet).

## Principles
1. One object, repeated: every chip is the same tile.
2. Fill carries state; accent colour carries identity. Counting tiles are neutral; the chip's accent appears on its icon only. Amber and red mean state and nothing else.
3. Fill and outline carry state; the control glyph and a `+` in the time back them up (the `due soon` caption was removed by the operator).
4. Static: no animation, no spinner, no transition (design §4 stands).

## Chip tile (156 pt wide at the 340 pt popover, 128 pt tall: 16 pt top padding, 14 pt bottom)
Operator revision 2026-11-03: **chips have no label** (the icon is the subject). Order, centered: icon 40 pt, hero digits (26 pt bold, monospaced, `minimumScaleFactor` 0.7), full-width control strip (26 pt). No caption row and no label row in any state, so every tile is the same height and `ChipGridLayout` stays exact.

| State | Surface | Control |
|---|---|---|
| Counting (clean) | neutral translucent fill, glass edge | pause |
| Approaching | neutral fill + 2 pt amber outline; digits amber | pause |
| Overdue | solid red `#CF2F36`; white icon and digits | `Done` (replaces pause; strip filled black 28%) |
| Paused | no fill, 1.5 pt dashed outline; dimmed icon and digits | resume |

Approaching is amber outline plus amber digits only (the `due soon` caption was removed). Overdue is also carried by the `+` in the time and the Done control; paused by the play glyph and the dashed outline. Hero text is the normative `HeroTime` string; overdue renders `+41m overdue` as `+41m`. VoiceOver reads every chip as `Timer, ...` (no label to tell them apart; accepted by the operator).

## Colour
- Accent palette (new chips only; stored chips keep their stored hex): `#6FCFFF #8FE0A0 #D2A4FF #FF93C9 #5EE0CF #A8B1FF`. Hues must stay out of the state hues (0–60° and 340–360°). Each reads at >= 3:1 on the dark tile (`#445D8E` reference).
- Legacy accents (`#F5A623 #4FC3F7 #81C784 #BA68C8 #FF8A65 #FFD54F`) are adjusted for legibility at draw time by lightness only, hue preserved.
- Amber `#FFC15E` (dark), derived darker in light appearance to >= 4.5:1 for the caption. White on the red fill measures 5.11:1.
- Text on tiles in dark appearance: primary 100%, secondary 82%, tertiary 66% white. Measured on the mock: secondary label 4.8:1, paused digits 7.7:1, paused label 5.6:1, amber caption 8.3:1; placeholder 3.5:1 (known weakest).
- Light appearance is **derived, not mocked**: system semantic label colours, tile = black ~6%, hairline black ~12%. Operator reviews it on the Mac.

## Popover
- Width 340 (unchanged). Padding 10, tile gap 8, concentric radii: tile 20, control 12, field pill 20. The window's own corner radius is system-controlled; tile radius is a single constant to tune after seeing it on the Mac.
- Surface: system window material with a blue-ish tint overlay. Reduce Transparency: opaque tint. Increase Contrast: stronger hairline and tile fill.
- The chip grid has an explicit height from the chip count (`ChipGridLayout`): rows x 128 pt plus 8 pt gaps, capped at 408 pt so three full rows (400 pt) fit and longer lists scroll. An explicit height is required because the menu-bar window sizes from natural height and a `ScrollView` with only a maximum collapses (observed 2026-11-03). The earlier "470" cap was an arithmetic slip: three rows of the then 152 pt tiles needed 472.
- **Composer** (replaces the two fields, the icon row and the footer): one pill with a leading 26 pt icon tile button, the deadline field (`in 20 min, Fri 5pm`), and a right-aligned label field with a visible `Label` placeholder; the gear sits beside it. Below it, one status line.
- **Status line precedence:** error, then `Fetching icon…`, then editing note (`Editing. Leave the deadline blank to keep it.` with Cancel), then parse echo. The time prompt (`At what time?`, time picker, Set, Cancel) keeps its current behavior and is drawn as a row in the same style. **Edit mode, the time prompt and error styling are not in the mock;** they reuse the field row and status-line styles and need operator review.
- **Parse echo** (new, pure): `Friday 5:00 PM, in 3 d 7 h`; date-only input reads `Nov 15, then you pick a time`; unparseable or past input shows nothing (the error still appears on submit).
- **Gear menu** (replaces the footer): Notifications toggle, Open at login toggle, Quit Till. A denied permission and a login item awaiting approval appear as extra menu rows with an action. The gear shows an amber dot while either needs attention (notifications denied only counts while the Notifications toggle is on, or a login error exists, or approval is pending).
- **Picker** (inline under the composer): search field, 6-column result grid, a disclosure line for the highlighted result, and a built-in row (all eight built-ins, 26 pt cells; the mock shows six with a caption, dropped to fit). States, all static text: `Searching…`; `No icons match “q”. Try a simpler word, such as coffee or bell.`; the error hint (red-tinted block). Never blank after a search.
- **Empty state:** `Nothing counting down`, `Type when it’s due. Till tells you when time’s up.`, three example chips (`in 20 min`, `Fri 5pm`, `Nov 15`) that fill the field.

## Deviations from settled decisions (operator-approved)
1. Hero digits: true monospace instead of rounded (design §4 said rounded).
2. Translucent popover surface; chips stay solid (no `glassEffect` on chips, unchanged).
3. New cool accent palette (A1.8 item 6); existing chips keep theirs.
4. Footer toggles and Quit move into the gear menu.

## Not in this pass
Custom pixel icon sets, animation of any kind, light-mode mock.

## Menu-bar glyph (operator decision, 2026-11-03, after the mock)
The bar glyph changes from the SF `timer` symbol to Font Awesome 5 Solid `seedling` (Iconify `fa-solid:seedling`, CC BY 4.0). Still one static glyph with the same four tint variants and overdue count (design §6). It is bundled as an embedded SVG (`BarGlyph`), rasterized once at launch and tinted for amber/red, so there is no network call; if rasterizing ever fails the bar falls back to the SF `timer`. Attribution is required (see `THIRD_PARTY_NOTICES.md`); an in-app or download-page credit is still to be added before shipping.

## Duration input (operator decision, 2026-11-03)
Overrides design §7.1 "single term" and A1.6 item 1. A duration is one or more amount/unit pairs in any order, each unit used at most once, with `in` optional: `in 1 day 2 hours`, `1 day 2 hours`, `1h30m`, `1 hour and 30 minutes`, `1 hour, 30 minutes`, `90 min`. Units stay `min|m|mins|minute|minutes`, `h|hr|hour|hours`, `d|day|days`; each amount is validated on its own (1 to 100000). Input that starts with a digit is read as a duration; anything else routes as before (`today`, `tomorrow`, weekday, month). Days and hours are added in one calendar step, so a day keeps wall-clock time across DST. The approach window stays 30 minutes. A repeated unit (`1h 2h`) is the one new error: `Use each unit once, e.g. “1 day 2 hours”.` The old `compoundDuration` error is removed.

## Label removed (operator decision, 2026-11-03)
Overrides design §4 "optional label" and A1.8's second label field. The composer is one pill (icon tile, deadline field) plus the gear. Edit changes the deadline only: right-click, Edit, type a new deadline (a blank deadline shows the usual empty hint; the editing note reads `Editing. Type a new deadline.`). The stored model dropped `label` (schema v2, lightweight migration from v1; existing labels are discarded). Notifications read title `Timer`, body `Time’s up`.

## Glass pass (operator request, 2026-11-03)
First step, tokens only: lighter tray tint (dark 0.45 -> 0.24) so more of the system window material shows, slightly clearer tile fill (dark 0.10 -> 0.08), and a 1 pt glass edge (bright top rim fading to a faint bottom rim) on tiles, the composer pill and the picker. More translucency lowers the guaranteed contrast of text over busy wallpapers; Increase Contrast and Reduce Transparency use stronger edges and an opaque tray. Real `glassEffect` on the tiles would reverse the settled "solid tiles" rule and is not done.

## Default icons (operator decision, 2026-11-03)
New chips, and the composer's icon tile, start with `hugeicons:bio-energy`. The picker's built-in row is nine bundled Iconify icons, in this order: `hugeicons:bio-energy`, then the AI-company marks `logos:claude-icon`, `logos:openai-icon`, `logos:z-ai`, `logos:opencode-icon`, `logos:ollama`, then `withicons:peacock-feather-sketch`, `at-icons:lightning-bolt`, `emojione-monotone:tomato`. They are embedded as SVG (`BundledIconCatalog`), so they are offline, never fetched, and a chip stores the real Iconify id. Single-colour icons are tinted with the chip's accent; the coloured logos (`claude-icon`, `z-ai`, `opencode-icon`) keep their own colours. For `logos`, the compact `-icon` marks are used where the set has them (the plain `logos:claude` and `logos:openai` are wide wordmarks that do not read at tile size). `sf:` icons and the earlier `builtin:seedling` still render for existing chips but are no longer offered. The seedling remains the menu-bar glyph.

## About and credits (operator decision, 2026-11-03)
The gear menu gains `About Till` above `Quit Till`. It opens the standard macOS About panel with the icon credits as its credits text (`Credits.text()`): each bundled set's author, license and a link, the icon names it supplies, the CC BY 4.0 attributions (Emoji One, Font Awesome), a trademark disclaimer for the Claude, OpenAI, Z.ai, opencode and Ollama marks, and a note that icons picked from Iconify keep their own licenses. A test requires every bundled icon collection to have a credit, so a new bundled icon cannot ship without one. This is the one system window the app opens; the design's "no secondary windows" applies to Till's own UI, and the panel is user-initiated and standard. Still to add: the exact upstream MIT license text for Hugeicons, with icons and @icons (operator offered to source them).

## Deadline input grammar (operator decision, 2026-11-27)
Widens the duration rules above. The operator asked why the parser was so weak next to open-source ones; the answer was the design's "zero third-party runtime dependencies" rule plus a narrow original scope (the mature parsers are in Python, Java and JavaScript; the Swift ones are small or abandoned), so the parser was extended in place (`NaturalDeadline`, still pure and deterministic) and not replaced. Case-insensitive; commas are ignored; `@` reads as `at`.

| Family | Accepted | Notes |
|---|---|---|
| Durations | `[in] 20 min`, `1 day 2 hours`, `2 weeks`, `90 seconds`, `1h30m` | units `s`, `min`, `h`, `d`, `w` and their spellings; each unit once; days and weeks keep wall-clock time across DST |
| Word amounts | `a week`, `an hour`, `half an hour`, `half a day` | `a`/`an` = 1; half of an hour is 30 min, of a minute 30 s, of a day 12 h, of a week 84 h |
| Clock | `5pm`, `5 pm`, `5:30pm`, `17:00`, `9:30`, `noon`, `midnight` | 24-hour needs the colon; 12-hour needs 1 to 12; optional leading `at` |
| Day and clock | `today`, `tomorrow`, a weekday, then a clock | unchanged except for the wider clock |
| Bare clock | `5pm`, `at 17:00`, `noon` | the next time the clock shows it: later today if still ahead, otherwise tomorrow |
| Date | `Nov 15`, `15 Nov`, `Nov 15th`, optional 4-digit year | no time asks for one (09:00 proposed); no year means the next occurrence |
| Date and clock | `Nov 15 5pm`, `15th Nov at noon`, `Nov 15, 2027 9am` | must be in the future, else "already passed" |

Routing of input that starts with a digit: a day-first date (`15 nov`), else a duration (`5m` is minutes), and only if the duration scan finds nothing recognisable, a bare clock (`5pm`, `17:00`). A duration's own errors (zero, too large, repeated unit) are returned unchanged.
Not in this pass, needs an operator decision: `next Friday`; `tonight` and `end of day` (they need a time-of-day policy); decimals such as `1.5 hours`.

