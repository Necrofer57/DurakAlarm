import Foundation
import SwiftUI
import AlarmKit
import ActivityKit

/// Metadata attached to AlarmKit system alarms scheduled when approaching a destination.
@available(iOS 26.0, *)
nonisolated struct TransitAlarmMetadata: AlarmMetadata {
    let destination: String
}

/// Integrates Apple's AlarmKit (iOS 26+) to trigger the genuine iPhone system alarm sound and alert.
@available(iOS 26.0, *)
final class SystemAlarmService {
    static let shared = SystemAlarmService()

    var onActiveAlarmEnded: (() -> Void)?

    private var activeAlarmID: UUID?
    private var hasSeenActiveAlarmInUpdates = false
    private var observationTask: Task<Void, Never>?

    private init() {}

    /// Requests AlarmKit permission from the user when needed.
    func requestAuthorizationIfNeeded() async -> Bool {
        let manager = AlarmManager.shared
        switch manager.authorizationState {
        case .authorized:
            return true
        case .notDetermined:
            do {
                let status = try await manager.requestAuthorization()
                return status == .authorized
            } catch {
                return false
            }
        case .denied:
            return false
        @unknown default:
            return false
        }
    }

    /// Triggers a genuine system alarm immediately (within ~1 second) using the default iPhone alarm sound.
    func triggerImmediateAlarm(title: String) async -> Bool {
        let authorized = await requestAuthorizationIfNeeded()
        guard authorized else { return false }

        stopActiveAlarm()

        let alertPresentation: AlarmPresentation.Alert
        if #available(iOS 26.1, *) {
            alertPresentation = AlarmPresentation.Alert(
                title: LocalizedStringResource(stringLiteral: title)
            )
        } else {
            alertPresentation = AlarmPresentation.Alert(
                title: LocalizedStringResource(stringLiteral: title),
                stopButton: AlarmButton(
                    text: LocalizedStringResource("Durdur"),
                    textColor: .white,
                    systemImageName: "stop.circle.fill"
                )
            )
        }

        let attributes = AlarmAttributes<TransitAlarmMetadata>(
            presentation: AlarmPresentation(alert: alertPresentation),
            metadata: TransitAlarmMetadata(destination: title),
            tintColor: .red
        )

        let alarmID = UUID()
        let fireDate = Date().addingTimeInterval(1.0)
        let configuration = AlarmManager.AlarmConfiguration<TransitAlarmMetadata>.alarm(
            schedule: .fixed(fireDate),
            attributes: attributes,
            sound: .default
        )

        do {
            _ = try await AlarmManager.shared.schedule(id: alarmID, configuration: configuration)
            hasSeenActiveAlarmInUpdates = false
            activeAlarmID = alarmID
            startObservingAlarmUpdates()
            return true
        } catch {
            return false
        }
    }

    /// Stops and removes any active AlarmKit alarm scheduled by this app.
    func stopActiveAlarm() {
        hasSeenActiveAlarmInUpdates = false
        guard let id = activeAlarmID else { return }
        activeAlarmID = nil
        try? AlarmManager.shared.stop(id: id)
        try? AlarmManager.shared.cancel(id: id)
    }

    private func startObservingAlarmUpdates() {
        guard observationTask == nil else { return }
        observationTask = Task { [weak self] in
            for await alarms in AlarmManager.shared.alarmUpdates {
                guard let self else { break }
                guard let activeID = self.activeAlarmID else { continue }
                if alarms.contains(where: { $0.id == activeID }) {
                    self.hasSeenActiveAlarmInUpdates = true
                } else if self.hasSeenActiveAlarmInUpdates {
                    self.activeAlarmID = nil
                    self.hasSeenActiveAlarmInUpdates = false
                    self.onActiveAlarmEnded?()
                }
            }
        }
    }
}
