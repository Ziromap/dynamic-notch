import Foundation
import IOKit.pwr_mgt
import SwiftUI

/// Keeps the Mac and its screen awake, like `caffeinate -d`: a public power assertion, released when time is up
/// or you turn it off (and by macOS if the app quits). Closing the lid still sleeps the Mac.
@MainActor @Observable
final class KeepAwake {
    /// When it ends; `.distantFuture` for "until I turn it off"; nil when off.
    private(set) var until: Date?
    /// The length picked (nil = no limit), so only its button shows as on.
    private(set) var length: TimeInterval?
    @ObservationIgnored private var assertion: IOPMAssertionID = 0
    @ObservationIgnored private var timer: Task<Void, Never>?

    var isOn: Bool { until != nil }

    /// Turns it on for `duration` seconds, or until turned off when nil.
    func start(for duration: TimeInterval?) {
        if assertion == 0 {
            let created = IOPMAssertionCreateWithName(kIOPMAssertPreventUserIdleDisplaySleep as CFString,
                                                      IOPMAssertionLevel(kIOPMAssertionLevelOn),
                                                      "Dynamic Notch: Keep Awake" as CFString, &assertion)
            guard created == kIOReturnSuccess else { assertion = 0; return }
        }
        until = duration.map { Date.now + $0 } ?? .distantFuture
        length = duration
        timer?.cancel()
        if let duration {
            // One wait for the whole time, not a tick: nothing runs meanwhile.
            timer = Task { [weak self] in
                try? await Task.sleep(for: .seconds(duration))
                guard !Task.isCancelled else { return }
                self?.stop()
            }
        }
    }

    func stop() {
        timer?.cancel()
        timer = nil
        if assertion != 0 { IOPMAssertionRelease(assertion); assertion = 0 }
        until = nil
        length = nil
    }

    /// Time left, counting down by the second ("1:59:58"), or "∞" with no end. Text(timerInterval:)
    /// redraws itself, only while on screen, as the system's own timers do.
    @ViewBuilder func countdown() -> some View {
        if let until, until != .distantFuture {
            Text(timerInterval: Date.now...max(until, .now), countsDown: true)
        } else {
            Text("∞")
        }
    }

    /// The countdown at its widest (h:mm:ss, digits all one width), so the island doesn’t jump as it ticks.
    static let countdownSample = "0:00:00"
}

struct KeepAwakeSection: View {
    let awake: KeepAwake

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(SystemSection.awake.title)
            row
        }
    }

    private var row: some View {
        HStack(spacing: 10) {
            Image(systemName: awake.isOn ? "cup.and.saucer.fill" : "cup.and.saucer")
                .font(.system(size: 14, weight: .semibold)).foregroundStyle(.white.opacity(awake.isOn ? 1 : 0.6))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 26)
            VStack(alignment: .leading, spacing: 1) {
                // The section title already says what it is: the row says whether it's on.
                Text(awake.isOn ? tr("Activado", "On") : tr("Desactivado", "Off"))
                    .font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                Group {
                    if let until = awake.until, until != .distantFuture {
                        HStack(spacing: 3) { Text(tr("Quedan", "Left:")); awake.countdown() }
                    } else {
                        Text(awake.isOn ? tr("Hasta que lo apagues", "Until you turn it off")
                                        : tr("La pantalla se apaga como siempre", "The screen sleeps as usual"))
                    }
                }
                .font(.system(size: 11, weight: .medium)).monospacedDigit().foregroundStyle(.white.opacity(0.5))
            }
            Spacer(minLength: 0)
            choice("1 h", 3600)
            choice("2 h", 7200)
            choice("∞", nil)
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    /// Picking the running choice again turns it off.
    private func choice(_ label: String, _ duration: TimeInterval?) -> some View {
        let on = awake.isOn && awake.length == duration
        return Button {
            if on { awake.stop() } else { awake.start(for: duration) }
        } label: {
            Text(label).font(.system(size: 11, weight: .semibold))
                .foregroundStyle(on ? .black : .white)
                .padding(.horizontal, 9).padding(.vertical, 4)
                .background(on ? .white.opacity(0.9) : .white.opacity(0.12), in: Capsule())
        }
        .buttonStyle(PressScale())
        .accessibilityLabel(duration == nil ? tr("Mantener despierto sin límite", "Keep awake with no limit")
                            : tr("Mantener despierto \(label)", "Keep awake for \(label)"))
        .accessibilityValue(on ? tr("Activado", "On") : tr("Desactivado", "Off"))
    }
}
