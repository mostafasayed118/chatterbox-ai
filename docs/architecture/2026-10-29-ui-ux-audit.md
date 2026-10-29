# UI/UX audit — 2026-10-29

**Capture set:** Windows desktop build of the real app, window at 360dp logical
width (540px at 150% DPI) and a 320–333dp pass, on a machine whose Windows text
scale is **130%** — so the rendered type was effectively 360dp × 1.3, stricter
than the 1.0 baseline. Light + dark, English + Arabic. Driven through the Windows
accessibility tree. No golden tests exist in the repo, and no Android device was
attached.

**Not covered:** a physical Android pass and a `textScaler 2.0` visual pass. The
fix campaign adds automated 2.0 + 320/360dp overflow probes to close the second
gap.

Severity: **P0** broken, **P1** seriously undermines quality, **P2** polish,
**P3** preference.

## Findings

| # | Sev | Screen | Finding | Fix |
|---|-----|--------|---------|-----|
| 1 | P0 | Settings → Chat recovery | At 360dp the row collapses: title wraps per word ("Chat / recov / ery"), subtitle into six fragments, trailing "Replace recovery code" clipped. Same in Arabic. `recovery_code_tile.dart:42-63` | Lay the tile out as a column; action below the text |
| 2 | P0 | Onboarding → key step | "Save key and continue" is cut in half; `SizedBox(height: 50)` cannot grow. `onboarding_screen.dart:354-361` | Remove fixed heights; size CTAs from content |
| 3 | P1 | App-wide | `bodyLarge` 20/w800 is Material's input text, list-tile title and dialog content; no `titleMedium`/`labelLarge`. Base URL clips to `https://api.river.ai/` at 20px bold; chat rows read as blue headings. `app_theme.dart:279-295` | Eight-role TextTheme (the capture recommended five; shipped as eight-role) + `listTileTheme`/`dialogTheme`/`inputDecorationTheme` |
| 4 | P1 | Settings | `secondaryContainer` resolves to `secondary` = white → selected segment invisible in light, a white slab in dark. `app_theme.dart:274-278` | Fill the scheme roles explicitly |
| 5 | P1 | Settings | "1024" wraps to "102 / 4" in the 4-segment control at 360dp. `settings_sections.dart:237-245` | Replace with a compact dropdown |
| 6 | P1 | Dark theme | `bodySmall` is pure white → secondary text as bright as titles. `app_theme.dart:329-333` | Muted `onSurfaceVariant` token in both themes |
| 7 | P1 | Home | App-bar title truncates to "ChatterBo…" at 360dp; RTL shows "…ChatterBo". `home_app_bar.dart:31-46` | Remove the duplicated theme toggle; title style `titleLarge` |
| 8 | P1 | Home | Composer hint wraps and clips at 360dp. `composer.dart:98-137` | Short hint ("Message"), one line |
| 9 | P1 | Recovery gate | The 52-character / 13-group code (64 displayed chars) in 20px extra-bold letterspaced wraps 4–6 ragged lines, breaking groups; actions below the fold. `recovery_code_gate.dart:124-162` | Monospace, 4 whole groups per line (4 lines: 4/4/4/1), actions visible |
| 10 | P1 | Home | Disabled clear-conversation trash is painted error red. `composer.dart:166-172` | Colour only when enabled |
| 11 | P1 | Home | Error bubble says "Add your key in Settings" but only offers Retry. `message_bubble.dart:133-134` | Offer "Open settings" for `notConfigured`/`unauthorized` |
| 12 | P1 | Home | No new-chat action on the chat screen. `home_app_bar.dart:47-74` | Add it (paid for by removing the theme toggle) |
| 13 | P1 | Home (empty) | Starter prompts fall below the fold at ≤333dp; illustration 140 + centred column. `empty_state.dart:19-51` | Smaller art, tighter stack, prompts above the fold |
| 14 | P2 | Settings | No section dividers; destructive "Clear all chats" is the most prominent CTA. `settings_screen.dart:275-331` | Hairlines; destructive as a text button, last |
| 15 | P2 | Settings | Theme uses `SegmentedButton`, language an underlined `DropdownButton` that reads as a text field. | One control language |
| 16 | P2 | App-wide | Radii 8/12/20/30; error reds `#E53935` vs `#B00020`. | Radius + colour tokens |
| 17 | P2 | Chats | Delete dialog has no title; destructive confirm not error-coloured. `conversation_parts.dart:32-52` | Title + error colour |
| 18 | P2 | Chats | Empty/no-results is a bare centred `Text`. `conversations_screen.dart:152-160` | Short empty state with a new-chat action |
| 19 | P2 | Home | "Offline" means "no models", not "no network". `status_chip.dart:15-30` | "Ready"/"Unavailable" |
| 20 | P2 | Settings | Save buttons always enabled; no dirty state. | Out of scope (behaviour) — documented debt |
| 21 | P2 | App-wide | Arabic body has no `height`/family → ~1.4 line height. | `height` on the text theme |
| 22 | P2 | Copy | AR tone mixes MSA/colloquial; three strings ungrammatical (`reminderDescription`, `errorNetwork`, `settingsApiKeyConfigured`). | Rewrite those strings |
| 23 | P2 | App bar | Elevation tint makes the bar #F5F7FF / #03050D against #FFF / #000. | Flat bar + hairline |
| 24 | P3 | Chat | No timestamps in the transcript. | Out of scope (data model) — documented debt |
| 25 | P3 | Chat | Error bubble has no icon for sighted users. | Out of scope |

**Status (2026-10-29 close-out):** finding 9 shipped as a centred `Wrap` of
whole 4-character groups, not the "4 groups per line" the table proposed: the
groups never split, and the run breaks where the available width decides.
Finding 18 is implemented — the Chats empty state now carries an icon, the
empty/search copy, and (when not searching) a new-chat action. Finding 7 is
closed by giving the brand title the whole app-bar slot at 360dp: the logo left
the bar and the title no longer ellipsizes there (320dp at large text scales may
still ellipsize by design). Findings 20 and
24 remain deferred debt (Settings dirty-state guards and transcript timestamps).
The error-bubble tint is intentional: it is a tint under the bubble's ink, not
the `error` role ink.

## Non-goals

- No new dependencies, no new assets.
- No persistence or data-model change (rules out transcript timestamps).
- The model picker's key icon stays as the app-bar settings shortcut.
