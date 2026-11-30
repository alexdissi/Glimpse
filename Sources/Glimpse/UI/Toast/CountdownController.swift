import AppKit
import SwiftUI

@MainActor
@Observable
final class CountdownState {
    var remaining: Int = 0
}

@MainActor
enum Countdown {
    static func run(seconds: Int) async {
        let state = CountdownState()
        state.remaining = seconds
        let panel = HUDPanel(rootView: CountdownView(state: state), interactive: false)
        let screen = ScreenCapturer.screenUnderMouse.frame
        let size = panel.frame.size
        panel.setFrameOrigin(CGPoint(x: screen.midX - size.width / 2, y: screen.midY - size.height / 2))
        panel.fadeIn()
        for value in stride(from: seconds, to: 0, by: -1) {
            withAnimation(.snappy) { state.remaining = value }
            NSSound(named: "Tink")?.play()
            try? await Task.sleep(for: .seconds(1))
        }
        panel.orderOut(nil)
    }
}

struct CountdownView: View {
    let state: CountdownState

    var body: some View {
        Text("\(state.remaining)")
            .font(.system(size: 76, weight: .bold, design: .rounded))
            .monospacedDigit()
            .contentTransition(.numericText(countsDown: true))
            .frame(width: 150, height: 150)
            .glassEffect(.regular, in: Circle())
            .padding(20)
    }
}
