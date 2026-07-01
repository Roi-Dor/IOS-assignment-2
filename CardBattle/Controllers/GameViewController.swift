import UIKit
import QuartzCore

final class GameViewController: UIViewController {
    @IBOutlet weak var playerScoreLabel: UILabel!
    @IBOutlet weak var pcScoreLabel: UILabel!
    @IBOutlet weak var playerNameLabel: UILabel!
    @IBOutlet weak var playerCardView: UIView!
    @IBOutlet weak var pcCardView: UIView!
    @IBOutlet weak var playerCardImageView: UIImageView!
    @IBOutlet weak var pcCardImageView: UIImageView!
    @IBOutlet weak var playerBackImageView: UIImageView!
    @IBOutlet weak var pcBackImageView: UIImageView!
    @IBOutlet weak var playerValueLabel: UILabel!
    @IBOutlet weak var pcValueLabel: UILabel!
    @IBOutlet weak var roundLabel: UILabel!

    private let totalRounds = 10
    // Fixed (non-dynamic) colors: the suit artwork is hard-baked black/red ink,
    // like a real playing card, so the card face and its rank text must NOT
    // follow the system light/dark trait or the black Club/Spade glyphs vanish
    // against a near-black systemBackground face in dark mode.
    private let cardFaceColor = UIColor.white
    private let cardValueTextColor = UIColor.black
    private let cardBorderColor = UIColor.black.withAlphaComponent(0.2)

    // Single active phase timer for the round loop, driven off a monotonic
    // deadline (CACurrentMediaTime) so background time can be paused/resumed
    // without losing or double-counting a round.
    private var phaseTimer: Timer?
    private var phaseDeadline: TimeInterval?
    private var pendingAction: (() -> Void)?
    private var pausedRemaining: TimeInterval?

    override func viewDidLoad() {
        super.viewDidLoad()
        navigationController?.setNavigationBarHidden(true, animated: false)
        playerNameLabel.text = GameState.shared.playerName
        styleCard(playerCardView)
        styleCard(pcCardView)
        playerValueLabel.textColor = cardValueTextColor
        pcValueLabel.textColor = cardValueTextColor
        showBacks()
        updateScores()
        roundLabel.text = "Round 0 / \(totalRounds)"
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        NotificationCenter.default.addObserver(self, selector: #selector(appDidBackground),
            name: UIApplication.didEnterBackgroundNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(appWillForeground),
            name: UIApplication.willEnterForegroundNotification, object: nil)

        GameState.shared.resetForNewGame()
        updateScores()
        AudioManager.shared.startMusic(named: "bgm")
        startNextRound()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        NotificationCenter.default.removeObserver(self, name: UIApplication.didEnterBackgroundNotification, object: nil)
        NotificationCenter.default.removeObserver(self, name: UIApplication.willEnterForegroundNotification, object: nil)
        cancelPhaseTimer()
        AudioManager.shared.stopMusic()
    }

    // MARK: - App background/foreground

    @objc private func appDidBackground() {
        guard let deadline = phaseDeadline else { return }
        phaseTimer?.invalidate()
        phaseTimer = nil
        pausedRemaining = max(0.01, deadline - CACurrentMediaTime())
        phaseDeadline = nil
        AudioManager.shared.pauseMusic()
    }

    @objc private func appWillForeground() {
        AudioManager.shared.resumeMusic()
        guard let remaining = pausedRemaining, let action = pendingAction else { return }
        pausedRemaining = nil
        schedulePhase(after: remaining, action: action)
    }

    // MARK: - Round loop

    /// Schedules `action` to run after `duration`, tracked by a monotonic deadline
    /// so `appDidBackground`/`appWillForeground` can pause and resume it precisely.
    private func schedulePhase(after duration: TimeInterval, action: @escaping () -> Void) {
        pendingAction = action
        phaseDeadline = CACurrentMediaTime() + duration
        phaseTimer?.invalidate()
        phaseTimer = Timer.scheduledTimer(withTimeInterval: duration, repeats: false) { [weak self] _ in
            self?.firePendingAction()
        }
    }

    private func firePendingAction() {
        phaseTimer = nil
        phaseDeadline = nil
        let action = pendingAction
        pendingAction = nil
        action?()
    }

    private func cancelPhaseTimer() {
        phaseTimer?.invalidate()
        phaseTimer = nil
        phaseDeadline = nil
        pendingAction = nil
        pausedRemaining = nil
    }

    private func startNextRound() {
        GameState.shared.round += 1
        let current = GameState.shared.round
        roundLabel.text = "Round \(current) / \(totalRounds)"

        let playerCard = Deck.random()
        let pcCard = Deck.random()

        flipUp(playerCardView, back: playerBackImageView, image: playerCardImageView, value: playerValueLabel, card: playerCard)
        flipUp(pcCardView, back: pcBackImageView, image: pcCardImageView, value: pcValueLabel, card: pcCard)

        if playerCard.rank > pcCard.rank {
            GameState.shared.playerScore += 1
        } else if pcCard.rank > playerCard.rank {
            GameState.shared.pcScore += 1
        }
        updateScores()

        // Face-up for 3s, then flip to backs for the remaining 2s of the 5s round.
        schedulePhase(after: 3.0) { [weak self] in
            self?.beginFaceDownPhase()
        }
    }

    private func beginFaceDownPhase() {
        showBacksAnimated()
        schedulePhase(after: 2.0) { [weak self] in
            self?.advanceRound()
        }
    }

    private func advanceRound() {
        if GameState.shared.round >= totalRounds {
            performSegue(withIdentifier: "toSummary", sender: self)
        } else {
            startNextRound()
        }
    }

    private func styleCard(_ card: UIView) {
        card.layer.cornerRadius = 12
        card.layer.borderWidth = 1
        card.layer.borderColor = cardBorderColor.cgColor
        card.clipsToBounds = true
        card.backgroundColor = cardFaceColor
    }

    private func flipUp(_ card: UIView, back: UIImageView, image: UIImageView, value: UILabel, card model: Card) {
        AudioManager.shared.playFlip()
        UIView.transition(with: card, duration: 0.4, options: .transitionFlipFromLeft) {
            image.image = UIImage(named: model.suitImageName)
            image.isHidden = false
            value.text = "\(model.rank)"
            value.isHidden = false
            back.isHidden = true
        }
    }

    private func showBacksAnimated() {
        for card in [(playerCardView, playerBackImageView, playerCardImageView, playerValueLabel),
                     (pcCardView, pcBackImageView, pcCardImageView, pcValueLabel)] {
            UIView.transition(with: card.0!, duration: 0.4, options: .transitionFlipFromRight) {
                card.1?.isHidden = false
                card.2?.isHidden = true
                card.3?.isHidden = true
            }
        }
    }

    private func showBacks() {
        for card in [(playerBackImageView, playerCardImageView, playerValueLabel),
                     (pcBackImageView, pcCardImageView, pcValueLabel)] {
            card.0?.isHidden = false
            card.1?.isHidden = true
            card.2?.isHidden = true
        }
    }

    private func updateScores() {
        playerScoreLabel.text = "\(GameState.shared.playerName): \(GameState.shared.playerScore)"
        pcScoreLabel.text = "\(GameState.pcName): \(GameState.shared.pcScore)"
    }
}
