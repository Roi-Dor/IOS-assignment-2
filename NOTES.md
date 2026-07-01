# CardBattle — Notes

UIKit + Storyboard iOS card game built to `IMPLEMENTATION_SPEC.md`, extended per `PART2_SPEC.md`.

## How to run

1. Open `CardBattle.xcodeproj` in Xcode (15+).
2. Select an iOS Simulator (iPhone, iOS 15+) and press Run.
3. Allow the location permission prompt on first launch.
4. To test the side branch: Simulator → **Features → Location → Custom Location…**
   - Longitude `35.0` (> 34.8175) → **East Side**
   - Longitude `34.0` (< 34.8175) → **West Side**
5. To test dark mode: Simulator → **Features → Toggle Appearance** (⇧⌘A).
6. To test orientation: **Device → Rotate Left/Right** (⌘←/⌘→).
7. To test background/foreground pause: mid-round, **Device → Home** (⇧⌘H) or press the Simulator's home button, wait, then reopen the app — the round timer and music resume from where they left off.

## Structure

- `CardBattle/Base.lproj/Main.storyboard` — 3 scenes (Menu, Game, Summary) inside a `UINavigationController` (nav bar hidden). Segues: `toGame`, `toSummary` (code-triggered `show`), `unwindToMenu` (unwind).
- `Controllers/` — `MenuViewController`, `GameViewController`, `SummaryViewController`.
- `State/GameState.swift` — `GameState.shared` singleton (name in `UserDefaults`, side, scores, round).
- `Location/LocationManager.swift` — one-shot CoreLocation fix; stops updates after the first location.
- `Models/Card.swift` — standard 4-suit, 13-rank deck; suit art rendered from `Assets.xcassets` (Clubs/Diamonds/Hearts/Spade PNGs), card back is `CardBack`.
- `Audio/AudioManager.swift` — singleton wrapping `AVAudioPlayer` for looping background music and one-shot SFX (flip/win/game-over).
- `Sounds/` — `flip.wav`, `win.wav`, `gameover.wav`, `bgm.wav`.

## Part 2 additions

- **Dark mode:** most storyboard colors are dynamic (`labelColor` / `systemBackgroundColor`) and need no changes. However, the playing-card face in `GameViewController` originally used `UIColor.systemBackground` (near-black in dark mode) behind the Club/Spade suit artwork, which is baked as solid opaque black pixels (confirmed by decoding the PNGs: `Clubs.png`/`Spade.png` sample as `(0,0,0,255)`). Black-on-near-black made those two suits' icons disappear in dark mode (Hearts/Diamonds stayed visible only because red still contrasts against black) — reported after a real Simulator run and fixed by pinning the card face/rank-text colors so the card itself no longer follows the system trait, matching how a physical playing card doesn't re-theme: `cardFaceColor = .white`, `cardValueTextColor = .black`, `cardBorderColor = .black.withAlphaComponent(0.2)`, set in `styleCard`/`viewDidLoad` in `GameViewController.swift`, overriding the storyboard's dynamic `labelColor` on `playerValueLabel`/`pcValueLabel` at runtime. Everything *outside* the card (screen background, name/score/round labels, Menu scene chrome) still uses dynamic system colors and continues to adapt normally. Added `earthWest` / `earthEast` image assets (`Assets.xcassets`) with **Any + Dark** appearance variants — procedurally generated placeholder globe art (day: blue ocean/green land; night: navy with warm city-light blobs and stars), since no bundled artwork was supplied. Wired as plain `UIImageView`s under the West/East labels on the Menu scene; no runtime code needed, UIKit picks the variant per trait automatically.
- **Portrait:** `Info.plist` already declared Portrait + both Landscape orientations (carried over from part 1), so no orientation-list change was needed. Tightened the Menu scene's vertical constraint constants (100/40/20/30 instead of 120/66/30/54) so the centered name/status/spinner/START stack fits within the shorter safe-area height available in landscape on smaller devices, without clipping. Did **not** add explicit size-class constraint variants — the existing constraint set (corner-pinned side labels, centered vertical stack, proportionally-sized game cards capped by `lessThanOrEqual` height) already reflows correctly in both orientations, so a simpler universal constraint set was used instead of duplicating constraints per size class.
- **Sound:** `AudioManager.shared.playFlip()` fires on every card flip-up (both player and PC cards) in `GameViewController.flipUp`. Background music (`bgm.wav`) starts in `viewDidAppear` and stops in `viewWillDisappear`. `SummaryViewController` plays `playWin()` when the player wins or `playGameOver()` otherwise (house win or a would-be tie, since ties always resolve to PC).
- **Audio assets:** all four clips (`flip.wav`, `win.wav`, `gameover.wav`, `bgm.wav`) are **procedurally synthesized sine-wave tones** (no external/licensed source, so no attribution needed). `bgm.wav` is a `.wav` (not `.mp3` as in the spec's example filename) — its 4-second loop is phase-matched (each component frequency completes a whole number of cycles in the loop window) so it repeats without an audible seam under `AVAudioPlayer`'s `numberOfLoops = -1`.
- **Lifecycle:** `GameViewController` no longer uses nested fixed `Timer`s. Each round phase (face-up 3s, face-down 2s) is scheduled via a single `phaseTimer` plus a monotonic deadline (`CACurrentMediaTime()`) and a stored `pendingAction` closure. On `UIApplication.didEnterBackgroundNotification` the timer is invalidated and the remaining time to the deadline is saved; on `willEnterForegroundNotification` the same pending action is rescheduled for exactly that remaining duration, and `AudioManager` is paused/resumed alongside it. This guarantees a round is never lost or double-counted across a background/foreground cycle. Observers are added in `viewDidAppear` and removed in `viewWillDisappear`, alongside the existing timer invalidation and `stopMusic()` call, so leaving the Game scene (segue to Summary or unwind) always fully tears down the clock and music.

## Assumptions / decisions carried over from part 1

- Score labels show `"<name>: <score>"`; human player's label is on the left, PC on the right.
- Tie rule: `winnerName`/`winnerScore` resolve ties to PC, so Summary never shows a draw.
- Manual `Info.plist` (`GENERATE_INFOPLIST_FILE = NO`).

## Verified in this environment

- `swiftc -parse` succeeds on every `.swift` file (syntax-only check — this environment has Xcode Command Line Tools but not full Xcode/iOS SDK, so a true `xcodebuild` compile could not be run here).
- `xmllint --noout` on `Main.storyboard` — well-formed XML.
- `plutil -lint` on `project.pbxproj` and `Info.plist` — valid property lists.
- All new `Contents.json` asset-catalog files validated as well-formed JSON.
- `project.pbxproj` object graph checked by script for duplicate or dangling object IDs — none found.
- **Not verified here (needs a real Xcode run):** actual compile/link, Simulator boot, on-device dark-mode/orientation/audio/lifecycle behavior. Please do a full build + the manual test steps above before submitting.
