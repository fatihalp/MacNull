import Foundation
import MacCleanKit

extension BrowserExtensionRecord {
    var confirmationTitle: String {
        origin == .user ? "Remove extension?" : "About this extension"
    }

    var confirmationMessage: String {
        switch origin {
        case .safariApp:
            "Safari extensions come with apps and are managed by macOS, so this list is read-only. Settings will open instead."
        case .policy:
            browser.policyManagedMessage
        case .component:
            browser.builtInMessage
        case .user:
            "If \(browser.label) is closed, the extension folder moves to the Trash. If it is open, nothing is deleted and you'll see where to remove it. If you use \(browser.label) sync, it may reinstall the extension."
        }
    }
}

extension BrowserKind {
    var policyManagedMessage: String {
        "This extension was installed by a management policy, so \(label) would reinstall it. If you don't recognize it, search System Settings for Profiles or Device Management and remove any profile you don't recognize."
    }

    var builtInMessage: String {
        "This extension is built into \(label) and can't be removed."
    }

    var removeWhileOpenMessage: String {
        switch self {
        case .chrome:
            "Chrome is open, so nothing was deleted. Remove the extension in Chrome from Window > Extensions."
        case .firefox:
            "Firefox is open, so nothing was deleted. Remove the extension in Firefox from Tools > Add-ons and Themes."
        case .brave:
            "Brave is open, so nothing was deleted. Remove the extension in Brave by opening brave://extensions in the address bar."
        case .edge:
            "Edge is open, so nothing was deleted. Remove the extension in Edge by opening edge://extensions in the address bar."
        case .arc:
            "Arc is open, so nothing was deleted. Remove the extension in Arc by opening arc://extensions in the address bar."
        case .safari:
            "Safari is open, so nothing was deleted. Remove the extension in Safari Settings > Extensions."
        }
    }
}

extension BrowserExtensionsClient.RemovalOutcome {
    var userMessage: String? {
        switch self {
        case .openedSafariSettings:
            nil
        case .trashed:
            "The extension was moved to the Trash."
        case .removeInBrowser(let browser):
            browser.removeWhileOpenMessage
        case .managedByPolicy(let browser):
            browser.policyManagedMessage
        case .builtIn(let browser):
            browser.builtInMessage
        case .refused:
            "MacNull couldn't confirm this extension's folder is safe to remove, so nothing was deleted."
        case .failed(let error):
            "Couldn't move it to the Trash: \(error)"
        }
    }
}
