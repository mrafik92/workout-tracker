# UI Rework: Design Guidelines

**Date:** 2026-12-03
**Scope:** every screen, sheet and shared widget under `lib/screens/` and `lib/widgets/`, plus
`lib/theme/app_theme.dart`. UI only: no schema, DAO, provider or session-logic changes.
**Supersedes:** the visual language in `2026-05-05-liquid-glass-redesign.md` ("Liquid Glass").
**Reference:** [`assets/2026-12-03-ui-rework-reference.png`](assets/2026-12-03-ui-rework-reference.png)
(right-hand phone is the chosen palette; the middle phone is the workout screen). Component sheet:
[`assets/2026-12-03-ui-kit.png`](assets/2026-12-03-ui-kit.png).

---

## 1. Why the current UI fails

Seen on the real app with sample data, after the colour rework:

1. **Everything is a pill.** Week, Switch, "+25% vs Week 1", "13 Weight Up", "PR", "2 / 3 taken", "Take All",
   "Target 2 RIR", "NOW", "Last". When every fact has a container, nothing stands out.
2. **Boxes inside boxes.** Supplement rows are outlined cards inside a card. The active exercise is an
   outlined, tinted, glowing card holding outlined fields holding outlined pills.
3. **Labels are duplicated.** A section heading above the card ("PROGRESSIVE OVERLOAD") and an eyebrow
   inside it ("THIS WEEK").
4. **Low density.** Large radii and padding mean two and a half cards fit on a screen.
5. **Every card invents its own layout** and its own button style (outlined pill, tinted pill, text
   link, grey pill).
6. **Chrome collides with content.** Lists scroll under the status bar and show through the tab bar.
7. **Decoration without meaning.** Emoji, coloured icons, strike-through text, borders.

## 2. Principles

1. **Content before chrome.** Text and numbers carry the screen. Containers stay quiet.
2. **Two layers, no more.** Cards sit on the background. Inside a card the only other fill is an *inset*
   (a field, a value, a tile, a secondary button). Never a card in a card.
3. **Blue is the one hue that isn't a meaning.** The primary button and selected segment are a solid
   royal blue (`cta`); the selected tab, eyebrow labels, row icon tiles and data (charts, rings,
   progress, sparklines, suggestions, text links) use the softer `accent`. Kept moderately saturated,
   never neon. *(Revised 2026-12-04: the all-grey UI read as too muted; this replaced "white is what
   you operate, blue is what you read".)*
4. **Green, red and gold mean something.** Green: done or up. Red: down or destructive. Gold: a PR,
   so PR values are drawn in gold wherever they're listed. They never decorate. No other hues exist in dark mode.
5. **Plain text beats a pill.** Metadata is muted text joined with ` · `. A badge is allowed only for a
   status that carries one of the meaning colours, and at most one per card header or row.
6. **One primary action per screen.** One blue button. Everything else is a secondary button or text.
7. **One card, one job.** Label, headline, one visual or one list, at most one action.

## 3. Tokens

All tokens live in `lib/theme/app_theme.dart`, the single theme file. Screens never hold a hex value,
a `Colors.white54`, or a one-off `withValues(alpha: …)` text colour.

### 3.1 Colour (dark)

| Token | Value | Use |
|---|---|---|
| `background` | `#181C21` | Screen. Flat, nothing painted on it. A cool slate (after Philips Hue's dark UI). |
| `surface` | `#2F3237` | Cards: a neutral grey clearly lifted off the slate, with `cardShadow` (black 30%, blur 16, y 6) beneath. |
| `surfaceHigh` | `#3D4045` | Insets: fields, values, tiles, secondary buttons, tracks; the tab bar pill. |
| `sheet` | `#25292F` | Bottom sheets and dialogs. |
| `text` | `#EEEEF1` | Titles, values, body. |
| `textMuted` | `#B2B3BA` | Labels, metadata, inactive tabs. |
| `textFaint` | `#6F7077` | Placeholders, disabled, axis labels. Never for information the user must read. |
| `divider` | `#FFFFFF` at 6% | Hairlines inside lists. Prefer spacing. |
| `cta` / `onCta` | `#3464CC` / `#FFFFFF` | Primary button, selected segment (5.5:1). |
| `accent` | `#6FAAEA` | Data, links, eyebrow labels, icon tiles, selected tab tint. |
| `success` | `#52CD86` | Done, up. |
| `danger` | `#F47C76` | Down, destructive. |
| `gold` | `#EEC651` | PRs. |

`AppColors` already carries most of these. Add `text`, `textMuted`, `textFaint`, `surface`,
`surfaceHigh`, `background` and `divider` so widgets stop reaching for `Colors.white54`.
A tinted fill is always `wash(color)` (colour at about 15% over the surface), never a border.

### 3.2 Type (Inter)

| Style | Size / weight | Use |
|---|---|---|
| `display` | 28 / 800, tracking -0.4 | Title of a tab root ("Today"). |
| `title` | 20 / 700 | Title of a pushed screen, hero card title. |
| `headline` | 17 / 700 | Card title, exercise name, sheet title. |
| `body` | 15 / 500 | Rows, values in fields. |
| `meta` | 13 / 500, `textMuted` | Card labels, metadata, subtitles. |
| `eyebrow` | 11 / 600, caps, tracking +0.8, `textMuted` | Hero eyebrow and list-group labels only. |
| `stat` | 28 / 800, tabular figures | The one headline number of a card. |
| `statSmall` | 20 / 700, tabular figures | Secondary numbers. |
| `button` | 15 / 700 | Buttons. |

All numbers use tabular figures. Sentence case everywhere ("Start workout", not "Start Workout").
Caps only in `eyebrow`. No other sizes.

### 3.3 Space, shape, depth

- **Grid:** 4. Allowed gaps: 4, 8, 12, 16, 24.
- **Screen gutter** 16. **Card padding** 16. **Gap between cards** 12. Row height at least 48.
- **Radii:** card 20, control 12 (buttons 14), small 8, full only for the tab bar and status badges.
- **Depth:** no borders, no glows, no blur, no gradients. Cards carry one soft `cardShadow` (revised
  2026-12-04: flat cards read as muddy). Two further exceptions: the tab bar has
  one soft shadow, and the single hero card per screen has a faint accent glow in its top-right corner.
- **Motion:** switching tabs (Today, Progress, Hub) is instant, with no transition (`TabStack`). A
  page flip and a fade-through were both tried and dropped. Tabs stay alive once visited and keep their
  scroll position. Pushed screens use the `GlassRoute` transition.

## 4. Components

Build these once in `lib/widgets/ui/` and use them everywhere. Each takes data in and callbacks out.

| Component | Spec |
|---|---|
| `AppCard` | `surface`, radius 20, padding 16, optional `onTap`. `AppCard.hero` adds the corner glow. |
| `CardHeader` | `meta` label on the left, optional trailing: a plain value ("2 / 3"), a `Delta`, a `StatusBadge` or a `TextAction`. |
| `GroupLabel` | `eyebrow` above a group of rows on list screens (Hub, settings, pickers). Not used above cards that label themselves. |
| `PrimaryButton` | `cta` fill, height 48, radius 14, full width, optional leading icon. One per screen. |
| `SecondaryButton` | `surfaceHigh` fill, `text` label, same shape. Destructive variant uses `danger` text. |
| `TextAction` | `accent` text 13 / 600, no container, 44 tap target. |
| `IconAction` | 40 circle, `surfaceHigh`, 20 icon in `text`. |
| `ValueField` | `surfaceHigh`, radius 12, height 44, centred `body` value with its unit ("80 kg"). Focused: 1.5 `accent` ring. |
| `DoneToggle` | 36 square, radius 10. Off: `surfaceHigh`. On: `success` with a dark check. |
| `IconTile` | 36 square, radius 10, `wash(accent, 0.14)` with an 18 `accent` icon (`danger` on a destructive row). Active: solid `accent` with an `onSolid` icon. |
| `StatusBadge` | Full radius, `wash(color)` fill, coloured 12 / 700 text. Gold "★ PR", green, red only. |
| `Delta` | "▲ 6.2%" in `success` or "▼ 3%" in `danger`, 13 / 700, no container. |
| `Segmented` | `surfaceHigh` track, radius 12, height 40. Selected: `cta` fill with `onCta` text. Others `textMuted`. |
| `Choice` | A selectable option in a wrap (filters, muscle pickers, weekdays). `surfaceHigh`, radius 10, height 36, `body` text. Selected: `cta` fill with `onCta` text. This is a control, not a metadata pill. |
| `ProgressBar` | Height 6, radius 3, `surfaceHigh` track. Fill `accent` for data, `success` for completion. |
| `StatBlock` | `meta` label over a `stat` number with its unit. |
| `ListRow` | Optional `IconTile`, `body` title, `meta` subtitle, trailing value or chevron. No box per row. |
| `ScreenHeader` | Tab root: `meta` line, `display` title, trailing `IconAction`. Pushed: back `IconAction`, `title`, optional `TextAction`. Opaque, so content never shows under the status bar. |
| `AppTabBar` | Floating pill, `surfaceHigh`, spanning the width inside the 16 gutters; tabs share it equally. The shell shows icons only (outlined, filled when selected: today, insights, grid view) with the label kept for screen readers; the selected item is `onTabSelected` on a `tabSelected` wash. A bottom fade keeps content from showing through. |
| `AppSheet` | `sheet`, top radius 24, grab handle, `headline` title, padding 16, primary button pinned at the bottom. |
| `EmptyState` | `IconTile`, one `body` line, one `meta` line, one `TextAction` or `SecondaryButton`. |
| `RingTimer` | 4 stroke, `accent` on a `surfaceHigh` track, `statSmall` time inside. |
| Charts | Bars radius 6, `accent`; empty or future bars `surfaceHigh`. Lines 2.5 `accent`, no fill, no grid. Axis text 11 `textFaint`. |

### Card anatomy

```
┌──────────────────────────────────────┐
│ Label                      trailing  │   CardHeader
│ 18.4 t                               │   headline: stat or title
│ ▂▅▁▃▁▁▁                              │   one visual or one list
│ [ action ]                           │   at most one
└──────────────────────────────────────┘
```

## 5. Never

- A border or outline on a card, pill or button.
- A card inside a card.
- A pill for metadata (week, counts, targets, "now").
- A gradient, glow, blur or shadow outside the two exceptions in 3.3.
- Emoji, or a coloured icon that only decorates.
- Strike-through for done items. Use `textMuted` plus a green `DoneToggle`.
- A second white button on the same screen.
- Purple, teal, orange or any hue outside the table in 3.1.
- A heading above a card that repeats the card's own label.
- Hex values, `Colors.white54`, or ad-hoc alpha text colours outside the theme file.
- Changes to behaviour, navigation targets, data or copy that tests assert on, unless the ticket says so.

## 6. Light theme

Same structure and components; the palette is the neutral counterpart of dark. The primary button,
the selected segment and choice share dark's royal blue `cta` with white text; the selected tab is
an `accent` wash with an `accent` icon. The four hues are the dark ones darkened until they pass WCAG AA (4.5:1) as text on both
`surface` and `background`; `test/theme_contrast_test.dart` enforces this for both themes.

| Token | Value | Contrast on surface / background | Use |
|---|---|---|---|
| `background` | `#F4F4F6` | | Screen. Flat. |
| `surface` | `#FFFFFF` | | Cards. |
| `surfaceHigh` | `#E9E9EE` | | Insets, tracks, secondary buttons. |
| `sheet` | `#FFFFFF` | | Sheets and dialogs, raised over the scrim. |
| `text` | `#1C1C20` | 17.0 / 15.5 | Titles, values, body. |
| `textMuted` | `#66676E` | 5.6 / 5.1 | Labels, metadata, inactive tabs. |
| `textFaint` | `#8E8F96` | 3.2 / 2.9 | Placeholders, disabled, axis labels only. |
| `divider` | `#000000` at 8% | | Hairlines. |
| `cta` / `onCta` | `#3464CC` / `#FFFFFF` | | Primary button, selected segment and choice. |
| `accent` | `#3065C0` | 5.6 / 5.1 | Data, links. |
| `success` | `#177A45` | 5.4 / 4.9 | Done, up. |
| `danger` | `#C8373B` | 5.2 / 4.7 | Down, destructive. |
| `gold` | `#8A6700` | 5.2 / 4.8 | PRs; also caution. |
| `onSolid` | `#FFFFFF` | | Icons on a solid success / accent / gold fill. |
| `tabBar` | `#FFFFFF` | | Floating tab bar pill. |
| `tabSelected` / `onTabSelected` | accent at 14% / `#3065C0` | | Selected tab. |
| `tabBarShadow` | `#000000` at 12% | | The tab bar's one shadow (dark: 35%). |
| `heroGlow` | accent at 14% | | Hero card corner glow (dark: 24%). |
| `scrim` | `#000000` at 40% | | Behind sheets and dialogs (dark: 60%). |

Dark gains the matching `tabBar` (`#333339`), `tabSelected` (`accent` at 18%), `onTabSelected` (`#9DC5F1`, a lighter accent that keeps 5:1 on its wash),
`tabBarShadow`, `heroGlow` and `scrim` tokens with its existing values. The legacy multi-hue light
palette, `AppPalette` and the unused tokens are gone; "warning" and the volume colours are `gold` and
`danger`.

### 6.1 Colour schemes (added 2026-12-04)

Hub → Appearance → Colour picks an `AccentScheme`, stored in SharedPreferences as `theme_accent`
(default `blue`). A scheme swaps only the accent-driven tokens (`accent`, `cta`/`onCta`,
`tabSelected`/`onTabSelected`, `heroGlow`) through `AppColors.of(brightness, scheme)`. Surfaces, text
and the meaning colours (green, red, gold) never change. Every scheme passes the contrast checks in
both brightnesses (`theme_contrast_test.dart` runs all of them).

| Scheme | Dark accent / button | Light accent / button | Idea |
|---|---|---|---|
| Blue | `#6FAAEA` / `#3464CC`, white text | `#3065C0` / `#3464CC` | The default described above. |
| Mono | `#6FAAEA` / `#EEEEF1`, dark text | `#3065C0` / `#1C1C20` | Black-and-white UI; blue only in data, charts and progress. The original rule 3. |
| Periwinkle | `#8E9BFA` / `#8E9BFA`, `#161A3D` text | `#4F5BD5` / `#8E9BFA` | A soft blue-violet, friendlier than blue and distinct from green and red. |
| Amber | `#F5A83C` / `#F5A83C`, dark text | `#8F5200` / `#F5A83C` | Warm, tuned to the brightness of green and red. |
| Cobalt | `#7A9BFF` / `#3358F0`, white text | `#2F4FD8` / `#3358F0` | A deeper, more saturated blue. |
| Teal | `#4CC7C2` / `#4CC7C2`, `#0E1F1E` text | `#0A6B67` / `#4CC7C2` | Calm blue-green. |
| Sage | `#A3C4A0` / `#A3C4A0`, `#16201A` text | `#4A6E4B` / `#A3C4A0` | Earthy grey-green; paler and greyer than `success`. |
| Terracotta | `#E8946E` / `#E08660`, dark text | `#A3502C` / `#E08660` | Earthy clay. |
| Rose | `#F497B6` / `#F497B6`, `#2A1520` text | `#AE3A66` / `#F497B6` | Soft pink. |

Added 2026-12-04: Cobalt, Teal, Sage, Terracotta and Rose go through `AppColors._accented` (selected tab at
accent 18%/14% with a lighter accent icon in dark, hero glow at 24%/14%).

### 6.2 Background styles (added 2026-12-04)

Hub → Appearance → Background picks a `BackgroundStyle` for dark mode, stored as `theme_background`
(default `slate`). Light mode ignores it.

| Style | Ground | Cards / insets / sheet | Extras |
|---|---|---|---|
| Slate | `#181C21` | `#2F3237` / `#3D4045` / `#25292F` | Soft `cardShadow` under cards (after Philips Hue). |
| Earth | `#1C1A17` | `#2B2824` / `#393530` / `#23201C` | Warm earthy brown with `cardShadow`; secondary text warmed to `#B9B3A8` / `#78736B`. |
| Black | `#0C0C0D` | `#1E1F21` / `#2C2E31` / `#18191B` | No card shadow. Cards fade to `cardTint` (accent at 7%) at their right edge, and Today's ground carries a faint wash (neighbouring hue 5% left, accent 7% right). An `AccentBackdrop` behind the top of Today: rising bars of light with a trend line (progressive overload), beside the title, in the accent and a neighbouring hue (accent hue + 55°), fading out downwards, with the Today header left unfilled so it shows through (after Revolut). The one exception to "nothing painted on the background". |

## 7. How each ticket is verified

1. `flutter analyze` shows no new issues and `flutter test` passes.
2. The screen is checked on the Android emulator, in dark mode, with the sample data already on it,
   against the reference image and this document. Before and after screenshots go in the ticket.
3. The "Never" list is checked against the diff.

## 8. Tickets

Worked in this order, each building on the last, on the integration branch `feat/ui-rework`.

1. Foundation: tokens, the component kit, a debug-only gallery screen, shell chrome (header, tab bar).
2. Today screen and all its cards.
3. Active workout: session shell, exercise card, set row, rest timer.
4. Active workout sheets and overlays: keypad, RIR, notes, swap, library, countdown, resume, celebration.
5. Progress hub and exercise history.
6. Reports: progressive overload detail, weekly muscle report, body map.
7. Session history and session detail.
8. Hub and profile.
9. Programs: list, program setup, WOD setup, WOD exercise setup, week view.
10. Exercise library and muscle assignment.
11. Bodyweight: weight hub, goal setup, weigh-in sheet.
12. Daily tasks, supplements, reminder and drum pickers.
13. Flash workouts and challenges.
14. Light theme parity, removal of the legacy glass widgets, final consistency audit.
