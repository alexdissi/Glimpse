import AppKit
import Carbon.HIToolbox

@MainActor
final class HotKeyCenter {
    static let shared = HotKeyCenter()

    private var actions: [UInt32: () -> Void] = [:]
    private var references: [EventHotKeyRef] = []
    private var installed = false

    @discardableResult
    func register(keyCode: Int, modifiers: Int, action: @escaping () -> Void) -> Bool {
        installHandler()
        let identifier = UInt32(actions.count + 1)
        var reference: EventHotKeyRef?
        let hotKeyID = EventHotKeyID(signature: OSType(0x474C_4D50), id: identifier)
        let status = RegisterEventHotKey(
            UInt32(keyCode), UInt32(modifiers), hotKeyID, GetApplicationEventTarget(), 0, &reference
        )
        guard status == noErr, let reference else { return false }
        actions[identifier] = action
        references.append(reference)
        return true
    }

    fileprivate func fire(_ identifier: UInt32) {
        actions[identifier]?()
    }

    private func installHandler() {
        guard !installed else { return }
        installed = true
        var specification = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var hotKeyID = EventHotKeyID()
            GetEventParameter(
                event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                MemoryLayout<EventHotKeyID>.size, nil, &hotKeyID
            )
            let identifier = hotKeyID.id
            DispatchQueue.main.async {
                MainActor.assumeIsolated { HotKeyCenter.shared.fire(identifier) }
            }
            return noErr
        }, 1, &specification, nil, nil)
    }
}

enum Shortcut {
    static let area = (keyCode: kVK_ANSI_2, modifiers: cmdKey | shiftKey, label: "⇧⌘2")
    static let screen = (keyCode: kVK_ANSI_1, modifiers: cmdKey | shiftKey, label: "⇧⌘1")
    static let window = (keyCode: kVK_ANSI_2, modifiers: cmdKey | shiftKey | optionKey, label: "⌥⇧⌘2")
    static let scroll = (keyCode: kVK_ANSI_6, modifiers: cmdKey | shiftKey | optionKey, label: "⌥⇧⌘6")
    static let library = (keyCode: kVK_ANSI_L, modifiers: cmdKey | shiftKey | optionKey, label: "⌥⇧⌘L")
}
