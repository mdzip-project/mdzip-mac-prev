import CoreServices
import Foundation
import MDZipSearch
import os

private let log = Logger(subsystem: "org.mdzip.preview", category: "search")

/// Whether this person turned it off, in Studio's Help > System Integration, which then has Spotlight
/// read the files again. The home folder is asked for by name: a sandboxed process can be given another.
private func turnedOff() -> Bool {
    guard let home = getpwuid(getuid())?.pointee.pw_dir else { return false }
    return access(String(cString: home) + "/Library/Application Support/mdzip-studio/search-off", F_OK) == 0
}

/// Gives Spotlight the words in an .mdz file. PlugIn.c calls it.
@_cdecl("MDZipImport")
public func importFile(_ url: CFURL, _ attributes: CFMutableDictionary) -> Bool {
    // Read with: log show --last 5m --predicate 'subsystem == "org.mdzip.preview"'
    // File names and text stay out of the log.
    autoreleasepool {
        // Said to have worked, with no words, so that those from before are dropped.
        if turnedOff() {
            log.debug("turned off")
            return true
        }
        do {
            let found = try SearchText.read(url as URL)
            let values = attributes as NSMutableDictionary
            values[kMDItemTitle as String] = found.title
            values[kMDItemDescription as String] = found.about
            if !found.authors.isEmpty { values[kMDItemAuthors as String] = found.authors }
            if !found.keywords.isEmpty { values[kMDItemKeywords as String] = found.keywords }
            values[kMDItemTextContent as String] = found.text
            return true
        } catch {
            // The file is then found by its name.
            log.error("failed: \(String(describing: error), privacy: .private)")
            return false
        }
    }
}
