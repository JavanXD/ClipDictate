import Foundation

@MainActor
protocol HUDService: AnyObject {
    func showRecording()
    func showProcessing(_ message: String)
    func showCopied()
    func showError(_ message: String)
}

