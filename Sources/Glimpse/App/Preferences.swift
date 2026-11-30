import Foundation
import GlimpseCore
import Observation
import ServiceManagement

@MainActor
@Observable
final class Preferences {
    static let shared = Preferences()

    @ObservationIgnored private let defaults = UserDefaults.standard

    var onboarded: Bool { didSet { defaults.set(onboarded, forKey: "onboarded") } }
    var namingStyle: NamingStyle { didSet { defaults.set(namingStyle.rawValue, forKey: "namingStyle") } }
    var template: String { didSet { defaults.set(template, forKey: "template") } }
    var smartNames: Bool { didSet { defaults.set(smartNames, forKey: "smartNames") } }
    var saveFolderPath: String { didSet { defaults.set(saveFolderPath, forKey: "saveFolderPath") } }
    var tidyEnabled: Bool { didSet { defaults.set(tidyEnabled, forKey: "tidyEnabled") } }
    var tidyAfterHours: Int { didSet { defaults.set(tidyAfterHours, forKey: "tidyAfterHours") } }
    var watchSystemScreenshots: Bool { didSet { defaults.set(watchSystemScreenshots, forKey: "watchSystemScreenshots") } }
    var safeCopy: Bool { didSet { defaults.set(safeCopy, forKey: "safeCopy") } }
    var copyAfterCapture: Bool { didSet { defaults.set(copyAfterCapture, forKey: "copyAfterCapture") } }
    var showPreview: Bool { didSet { defaults.set(showPreview, forKey: "showPreview") } }
    var playSound: Bool { didSet { defaults.set(playSound, forKey: "playSound") } }
    var githubRepository: String { didSet { defaults.set(githubRepository, forKey: "githubRepository") } }
    var selfTimerSeconds: Int { didSet { defaults.set(selfTimerSeconds, forKey: "selfTimerSeconds") } }
    var useNotch: Bool { didSet { defaults.set(useNotch, forKey: "useNotch") } }
    var appIcon: AppIconStyle {
        didSet {
            guard appIcon != oldValue else { return }
            defaults.set(appIcon.rawValue, forKey: "appIcon")
            AppIcon.apply(appIcon)
        }
    }
    var launchAtLogin: Bool {
        didSet {
            guard launchAtLogin != oldValue else { return }
            do {
                if launchAtLogin { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            } catch {
                launchAtLogin = SMAppService.mainApp.status == .enabled
            }
        }
    }

    private init() {
        defaults.register(defaults: [
            "namingStyle": NamingStyle.clean.rawValue,
            "template": Namer.defaultTemplate,
            "smartNames": true,
            "saveFolderPath": Paths.desktop.path,
            "tidyEnabled": true,
            "tidyAfterHours": 24,
            "watchSystemScreenshots": true,
            "safeCopy": true,
            "copyAfterCapture": true,
            "showPreview": true,
            "playSound": true,
            "githubRepository": "",
            "selfTimerSeconds": 5,
            "useNotch": true,
        ])
        onboarded = defaults.bool(forKey: "onboarded")
        namingStyle = NamingStyle(rawValue: defaults.string(forKey: "namingStyle") ?? "") ?? .clean
        template = defaults.string(forKey: "template") ?? Namer.defaultTemplate
        smartNames = defaults.bool(forKey: "smartNames")
        saveFolderPath = defaults.string(forKey: "saveFolderPath") ?? Paths.desktop.path
        tidyEnabled = defaults.bool(forKey: "tidyEnabled")
        tidyAfterHours = max(1, defaults.integer(forKey: "tidyAfterHours"))
        watchSystemScreenshots = defaults.bool(forKey: "watchSystemScreenshots")
        safeCopy = defaults.bool(forKey: "safeCopy")
        copyAfterCapture = defaults.bool(forKey: "copyAfterCapture")
        showPreview = defaults.bool(forKey: "showPreview")
        playSound = defaults.bool(forKey: "playSound")
        githubRepository = defaults.string(forKey: "githubRepository") ?? ""
        selfTimerSeconds = max(1, defaults.integer(forKey: "selfTimerSeconds"))
        useNotch = defaults.bool(forKey: "useNotch")
        appIcon = AppIconStyle(rawValue: defaults.string(forKey: "appIcon") ?? "") ?? .classic
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    var saveFolder: URL {
        get { URL(fileURLWithPath: saveFolderPath, isDirectory: true) }
        set { saveFolderPath = newValue.path }
    }

    var naming: NamingSettings {
        NamingSettings(style: namingStyle, template: template, smart: smartNames && SmartNamer.isAvailable)
    }
}

struct NamingSettings: Sendable {
    var style: NamingStyle
    var template: String
    var smart: Bool
}
