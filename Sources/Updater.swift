// Updates, through Sparkle (sparkle-project.org). Sparkle checks, downloads, verifies and installs;
// this shows it all in the panel instead of in Sparkle's own windows.
import AppKit
import Sparkle

@MainActor
final class Updater: NSObject, SPUUserDriver {
    private let model: Model
    private var updater: SPUUpdater?
    private var installing = false // the person asked for the update itself, not just whether there is one
    private var expected: UInt64 = 0
    private var received: UInt64 = 0

    init(model: Model) {
        self.model = model
        super.init()
        // Copies built from the source have no key to verify updates with, so they don't update themselves.
        guard let key = Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") as? String, !key.isEmpty else { return }
        let updater = SPUUpdater(hostBundle: .main, applicationBundle: .main, userDriver: self, delegate: nil)
        do { try updater.start() } catch {
            NSLog("Limits can't update itself: %@", "\(error)")
            return
        }
        self.updater = updater
        model.canUpdate = true
        model.checkForUpdate = { [weak self] in self?.look(install: false) }
        model.installUpdate = { [weak self] in self?.look(install: true) }
        model.checksChanged = { [weak self] in self?.follow() }
        follow()
    }

    private func follow() {
        guard let updater, updater.automaticallyChecksForUpdates != model.checksForUpdates else { return }
        updater.automaticallyChecksForUpdates = model.checksForUpdates
    }

    private func look(install: Bool) {
        guard let updater, updater.canCheckForUpdates else { return }
        installing = install
        model.updating = install ? .downloading(nil) : .checking
        updater.checkForUpdates()
    }

    // MARK: What Sparkle tells us, and our answers

    func show(_ request: SPUUpdatePermissionRequest, reply: @escaping (SUUpdatePermissionResponse) -> Void) {
        reply(SUUpdatePermissionResponse(automaticUpdateChecks: model.checksForUpdates, sendSystemProfile: false))
    }

    func showUserInitiatedUpdateCheck(cancellation: @escaping () -> Void) {}

    func showUpdateFound(with item: SUAppcastItem, state: SPUUserUpdateState, reply: @escaping (SPUUserUpdateChoice) -> Void) {
        if installing { return reply(.install) }
        model.found(item.displayVersionString)
        reply(.dismiss) // it waits as a button in the panel until the person wants it
    }

    func showUpdateReleaseNotes(with downloadData: SPUDownloadData) {}
    func showUpdateReleaseNotesFailedToDownloadWithError(_ error: any Error) {}

    func showUpdateNotFoundWithError(_ error: any Error, acknowledgement: @escaping () -> Void) {
        model.updating = .current
        acknowledgement()
    }

    func showUpdaterError(_ error: any Error, acknowledgement: @escaping () -> Void) {
        NSLog("Limits update: %@", "\(error)")
        model.updating = installing ? .installFailed : .checkFailed
        acknowledgement()
    }

    func showDownloadInitiated(cancellation: @escaping () -> Void) {
        expected = 0
        received = 0
        model.updating = .downloading(nil)
    }

    func showDownloadDidReceiveExpectedContentLength(_ expectedContentLength: UInt64) { expected = expectedContentLength }

    func showDownloadDidReceiveData(ofLength length: UInt64) {
        received += length
        if expected > 0 { model.updating = .downloading(min(1, Double(received) / Double(expected))) }
    }

    func showDownloadDidStartExtractingUpdate() { model.updating = .installing }
    func showExtractionReceivedProgress(_ progress: Double) {}
    func showReady(toInstallAndRelaunch reply: @escaping (SPUUserUpdateChoice) -> Void) { reply(.install) }
    func showInstallingUpdate(withApplicationTerminated applicationTerminated: Bool, retryTerminatingApplication: @escaping () -> Void) {
        model.updating = .installing
    }
    func showUpdateInstalledAndRelaunched(_ relaunched: Bool, acknowledgement: @escaping () -> Void) { acknowledgement() }

    func dismissUpdateInstallation() {
        installing = false
        switch model.updating {
        case .checking, .downloading, .installing: model.updating = model.waitingUpdate
        case .idle, .current, .available, .checkFailed, .installFailed: break
        }
    }
}
