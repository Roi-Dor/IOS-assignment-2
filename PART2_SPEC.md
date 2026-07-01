# iOS Card Battle — Part 2 Spec (additions to the built app)

**Audience:** a coding agent extending the *existing, working* `CardBattle` app (UIKit + `Main.storyboard`, `GameState` singleton, `LocationManager` — see `IMPLEMENTATION_SPEC.md`).
**Goal:** add the Exercise-2 requirements without regressing any part-1 acceptance criteria. Do not rewrite the architecture; add to it. Note any assumptions in `NOTES.md`.

The part-2 brief adds four capabilities plus submission hygiene:

1. **Night (dark) mode** — night images + lighter text, following the appearance rules taught in class.
2. **Portrait orientation** — every screen must lay out correctly vertically as well as horizontally.
3. **Sound** — a sound on each card flip, plus win / game-over sounds.
4. **Background music** — loops during play and **must stop whenever the game stops** (leaving the screen or the app backgrounding).
5. **Lifecycle + submission** — respect the controller lifecycle (pause the clock/music on exit, resume on return), manage the screen stack, keep the code clean and commented, and ship via git with a README (images + video).

---

## 1. Scope guardrails (do not break part 1)

Before starting, re-read `IMPLEMENTATION_SPEC.md` §10 acceptance criteria. All 13 must still pass after part 2. In particular: location is still requested **once** and stops after the first fix; START is still gated on name **and** side; exactly **10 rounds**; ties resolve to **PC**; the game timer is still invalidated on leaving the Game scene.

Everything below is additive. Prefer editing existing files and the storyboard over restructuring.

---

## 2. Night (dark) mode

The app must respond to the system Light/Dark appearance. Do **not** build a custom in-app toggle — follow the OS trait (`UITraitCollection.userInterfaceStyle`). This is the "rules taught in class" approach: dynamic colors + appearance-aware image assets, so the OS swaps everything automatically.

### 2.1 Text and background colors

Replace every hard-coded color with a **dynamic** one so it adapts automatically:

- Body / title / score text: use `UIColor.label` (not `.black`). Secondary text (e.g. the countdown, side labels): `UIColor.secondaryLabel`.
- Screen backgrounds: `UIColor.systemBackground`.
- Keep the blue START / BACK buttons as-is (a fixed brand blue reads fine on both light and dark backgrounds, matching the mockups on pages 3, 5, 7). Their titles stay white.

In the storyboard, set label colors to **Default (Label Color)** and view backgrounds to **System Background Color** in the Attributes inspector. For any color still set in code, define it once (e.g. an `AppColors` enum) using `UIColor { trait in ... }` dynamic providers if a custom pair is needed; otherwise prefer the system semantic colors above.

### 2.2 Night images (asset appearance variants)

The globe/earth images on the Menu (West Side / East Side) must switch to their **night versions** in dark mode (mockup page 3: the earths become dark blue "night earth" glyphs on black).

Implement with **appearance-aware image sets** in `Assets.xcassets` — this is the class-taught pattern and requires no runtime code:

1. For each image asset (`earthWest`, `earthEast`, and any card face art that has a night variant), open the image set and set **Appearances → Any, Dark** in the Attributes inspector.
2. Drop the day artwork into the *Any* slot and the night artwork into the *Dark* slot.
3. The image views keep the **same asset name**; UIKit picks the right variant per trait. No `if darkMode` branches.

If the part-1 build rendered the globes/cards as **SF Symbols** rather than bundled art, symbols are already appearance-adaptive via tint — but the brief explicitly wants distinct *night images*. So add real image assets (Any + Dark) for at least the two menu globes and wire the menu image views to those asset names. Card faces may stay as SF Symbols (their tint already adapts and the mockups on page 5 show the same card faces in dark mode) — document this choice in `NOTES.md`.

### 2.3 Reacting to live appearance changes

Semantic colors and appearance-aware assets update automatically; you normally do **not** need `traitCollectionDidChange`. Only override it if you have a color/image chosen in code that isn't a dynamic provider — in which case:

```swift
override func traitCollectionDidChange(_ previous: UITraitCollection?) {
    super.traitCollectionDidChange(previous)
    if traitCollection.hasDifferentColorAppearance(comparedTo: previous) {
        applyThemeDependentStyling()   // re-resolve any manually-set colors/images
    }
}
```

**Test:** Simulator → Features → Toggle Appearance (⇧⌘A), on all three screens, in both light and dark.

---

## 3. Portrait orientation

The mockups show landscape (pages 1, 4, 6) and an explicit portrait Menu (page 2) that "behaves correctly." All three screens must be usable in both orientations.

### 3.1 Allowed orientations

In the target's **Info** / General settings enable **Portrait, Landscape Left, Landscape Right** (and optionally Upside Down). Do not lock to landscape. Confirm `Info.plist` `UISupportedInterfaceOrientations` lists all of them.

### 3.2 Adaptive Auto Layout

Every scene must rely on constraints (no fixed frames) and adapt across size classes:

- **Menu:** In landscape the two globes sit left/right with the name/START centered (page 1); in portrait they sit closer together with START pinned near the bottom (page 2). Use constraints that pin relative to margins/center and let spacing flex. Where the layout genuinely differs, install **size-class-specific constraints** in the storyboard (vary for *Compact width* = portrait vs *Regular/Any* = landscape), or adjust a stack view's `axis`/spacing.
- **Game:** two cards + centered timer stay centered and proportional; scores pinned to top corners. This is symmetric and generally needs no per-orientation variation — verify nothing clips.
- **Summary:** centered winner/score labels + button; trivially orientation-safe.

Use `UIStackView`s where practical so re-flow is mostly automatic. For anything the constraints can't express declaratively, override:

```swift
override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
    super.viewWillTransition(to: size, with: coordinator)
    coordinator.animate { _ in self.relayoutForCurrentOrientation() }
}
```

**Test:** rotate the Simulator (⌘← / ⌘→) on each screen in both light and dark mode. Nothing overlaps, clips, or leaves widgets off-screen. Explicitly reproduce mockup page 2 (portrait Menu).

---

## 4. Audio — `AudioManager`

Add a single audio helper and a `Sounds/` asset group. Use **AVFoundation** (`AVAudioPlayer`); no third-party libs.

### 4.1 New file: `Audio/AudioManager.swift`

```swift
import AVFoundation

/// Centralized sound + music playback. One shared instance so music survives
/// view transitions but can be stopped deterministically on lifecycle events.
final class AudioManager {
    static let shared = AudioManager()

    private var musicPlayer: AVAudioPlayer?
    private var sfxPlayers: [AVAudioPlayer] = []   // keep refs so short SFX aren't deallocated mid-play

    private init() { configureSession() }

    private func configureSession() {
        // .ambient => respects the silent switch and mixes politely; adjust if the brief wants playback-through-silent.
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
    }

    // Background music (looping)
    func startMusic(named name: String) { /* load, numberOfLoops = -1, play; guard against double-start */ }
    func stopMusic()  { musicPlayer?.stop(); musicPlayer = nil }
    func pauseMusic() { musicPlayer?.pause() }
    func resumeMusic(){ musicPlayer?.play() }

    // One-shot effects
    func playFlip()   { play(oneShot: "flip") }
    func playWin()    { play(oneShot: "win") }
    func playGameOver(){ play(oneShot: "gameover") } // may reuse win; document choice

    private func play(oneShot name: String) { /* new AVAudioPlayer, append to sfxPlayers, play, prune finished */ }
}
```

Bundle short royalty-free clips (e.g. `flip.wav`, `win.wav`, `gameover.wav`, `bgm.mp3`) added to the target's **Copy Bundle Resources**. Keep them small. Record their source/license in `NOTES.md` (assignment requires clean, attributable assets).

### 4.2 Wiring the sounds

- **Card flip:** in `GameViewController`, call `AudioManager.shared.playFlip()` at the moment of each flip-up (and optionally flip-down) — the same place the `UIView.transition` flip animation fires.
- **Background music:** start in the Game scene when play begins (`viewDidAppear`), via `AudioManager.shared.startMusic(named: "bgm")`.
- **Win / game-over:** on the Summary scene `viewWillAppear`, play `playWin()` (or `playGameOver()`), after music has already been stopped by the Game scene teardown.

### 4.3 Music must stop when the game stops (hard requirement)

The brief is explicit: **background music stops when the game stops.** "Stops" includes: leaving the Game scene (segue to Summary or unwind), *and* the app going to background. Implement in §5 lifecycle hooks. Never let music leak into the Summary or Menu screens.

---

## 5. Controller lifecycle (required, graded)

The brief calls out lifecycle handling directly. `GameViewController` owns a running clock and music; both must **pause on exit/background and resume on return**, and the round timing must not drift or double-fire.

### 5.1 Screen-transition lifecycle (view appearing/disappearing)

- `viewWillDisappear`: invalidate the round timer (already required in part 1) **and** `AudioManager.shared.stopMusic()` (or `pauseMusic()` if returning is possible — but with the segue-to-Summary flow, the Game controller is popped/replaced, so `stopMusic()` is correct).
- `viewWillAppear` / `viewDidAppear`: (re)start music and the round loop only when the scene is actually the active game.

### 5.2 App background/foreground lifecycle (while the Game scene is on screen)

Register in `viewDidAppear`, remove in `viewWillDisappear`:

```swift
NotificationCenter.default.addObserver(self, selector: #selector(appDidBackground),
    name: UIApplication.didEnterBackgroundNotification, object: nil)
NotificationCenter.default.addObserver(self, selector: #selector(appWillForeground),
    name: UIApplication.willEnterForegroundNotification, object: nil)
```

- `appDidBackground`: pause the round timer (invalidate + record remaining time) and `AudioManager.shared.pauseMusic()`.
- `appWillForeground`: resume the round from where it paused and `AudioManager.shared.resumeMusic()`.

**Pausing a `Timer` correctly:** a `Timer` can't truly pause. On background, invalidate it and store `elapsedInRound` (or the remaining seconds). On foreground, reschedule for the remaining interval, then resume the normal cadence. Alternatively drive the loop off a monotonic timestamp (`CACurrentMediaTime()`) and compute phase on each tick so background time is simply skipped — document whichever you pick. The visible score/round state must be consistent after resume; no round is silently lost or double-counted.

### 5.3 Screen-stack management

Keep the navigation stack clean: Menu → Game is a push/segue; Game → Summary should **replace** the Game controller (so Back doesn't return to a finished game) — either an unwind, or `setViewControllers` dropping Game, or present-and-dismiss. Summary → Menu resets state (`GameState.shared.resetForNewGame()`) and returns to a fresh Menu. Confirm you can play a **second** full game after BACK TO MENU with scores/round zeroed and no leftover timer or music.

---

## 6. Code quality (graded)

- Clean, organized code; consistent naming; no dead code or stray print statements.
- Doc comments on the important functions — the round loop, the pause/resume math, `AudioManager` public methods, and the side-assignment logic.
- Keep controllers thin: audio in `AudioManager`, cross-screen state in `GameState`, location in `LocationManager`.

---

## 7. Files touched / added

```
CardBattle/
├── Audio/
│   └── AudioManager.swift        # NEW — music + SFX, session config, pause/resume
├── Controllers/
│   ├── MenuViewController.swift   # night colors via storyboard; night globe assets
│   ├── GameViewController.swift   # flip SFX, start/stop/pause/resume music, bg/fg observers, timer pause math
│   └── SummaryViewController.swift# win/gameover SFX
├── Assets.xcassets/
│   ├── earthWest (Any + Dark)     # NEW night variants
│   ├── earthEast (Any + Dark)     # NEW night variants
│   └── Sounds are in Copy Bundle Resources (flip/win/gameover/bgm)
├── Base.lproj/Main.storyboard     # dynamic colors, size-class constraints for portrait
└── Info.plist                     # add Portrait + Landscape orientations
```

---

## 8. Acceptance criteria (part 2 done when ALL pass — and all part-1 criteria still pass)

1. Toggling the Simulator appearance (⇧⌘A) switches every screen: text becomes lighter and backgrounds dark; no hard-coded black text remains unreadable.
2. Menu globe images visibly change to their **night** variants in dark mode.
3. All three screens render correctly in **portrait**, matching the intent of mockup page 2; rotating between portrait/landscape never clips or overlaps content.
4. A flip sound plays on each card flip.
5. Background music loops during the Game scene and **stops** when leaving the Game scene.
6. Background music **pauses** when the app is backgrounded and **resumes** on return; the round timer pauses and resumes without losing or double-counting a round.
7. A win / game-over sound plays on the Summary screen.
8. After BACK TO MENU you can play a full second game with scores/round reset and no leftover timer or audio.
9. Code is clean and the key functions are commented.
10. Project compiles; all files are committed to git; README includes screenshots and a gameplay video (or a link to it).

---

## 9. Submission checklist (from the brief)

- Compile before pushing; verify **every** file is committed (Storyboard, assets, sounds, `.xcodeproj`). A common miss is uncommitted `Assets.xcassets` contents or sound files.
- `README.md` in the repo: short description, how to run, how to simulate location (Features → Location → Custom), screenshots (light + dark, both orientations), and a gameplay **video** — either attached in the submission system or uploaded and linked from the README/app description.
- Sanity-run all part-1 + part-2 acceptance criteria one final time in the Simulator before submitting.

---

## 10. Suggested implementation order

1. **Dark mode** — swap storyboard colors to semantic, add night image assets. (Low risk, fast to verify with ⇧⌘A.)
2. **Portrait** — enable orientations, fix constraints/size classes, test rotation.
3. **AudioManager** — build it and wire flip/win/music.
4. **Lifecycle** — background/foreground observers + timer pause/resume; the trickiest part, do it last with audio already in place so you can verify music + clock pause together.
5. **Cleanup + README + git.**
