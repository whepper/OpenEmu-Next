// Copyright (c) 2021, OpenEmu Team
//
// Redistribution and use in source and binary forms, with or without
// modification, are permitted provided that the following conditions are met:
//     * Redistributions of source code must retain the above copyright
//       notice, this list of conditions and the following disclaimer.
//     * Redistributions in binary form must reproduce the above copyright
//       notice, this list of conditions and the following disclaimer in the
//       documentation and/or other materials provided with the distribution.
//     * Neither the name of the OpenEmu Team nor the
//       names of its contributors may be used to endorse or promote products
//       derived from this software without specific prior written permission.
//
// THIS SOFTWARE IS PROVIDED BY OpenEmu Team ''AS IS'' AND ANY
// EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED
// WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE
// DISCLAIMED. IN NO EVENT SHALL OpenEmu Team BE LIABLE FOR ANY
// DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES
// (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES;
// LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND
// ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT
// (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS
// SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.

import Foundation
import OpenEmuKit
import Sparkle.SUStandardVersionComparator
import OSLog

final class CoreUpdater: NSObject {
    
    enum Errors: Error {
        case noDownloadableCoreForIdentifierError
        case newCoreCheckAlreadyPendingError
        case invalidCoreListError
    }
    
    private struct CoreListEntry {
        let identifier: String
        let name: String
        let appcastURL: URL
        let systemIdentifiers: [String]
        let systemNames: [String]
    }
    
    static let shared = CoreUpdater()
    
    /// Master switch for remote core list and core update traffic.
    /// All core feed URLs come from our own GitHub Releases-hosted manifest
    /// (`OECoreListURL`); upstream plugin `SUFeedURL` values are never used.
    static let remoteUpdatesEnabled = true
    
    @objc dynamic private(set) var coreList: [CoreDownload] = []
    
    var completionHandler: ((_ plugin: OECorePlugin?, Error?) -> Void)?
    var coreIdentifier: String?
    var alert: OEAlert?
    var coreDownload: CoreDownload?
    
    private var coresDict: [String : CoreDownload] = [:]
    private var autoInstall = false
    private var lastCoreListURLTask: URLSessionDataTask?
    private var pendingUserInitiatedDownloads: Set<CoreDownload> = []
    private var pendingCoreIdentifiers: Set<String> = []
    
    private var coreListURL: URL? {
        guard let coreListURLString = Bundle.main.infoDictionary?["OECoreListURL"] as? String else {
            return nil
        }
        return URL(string: coreListURLString)
    }
    
    override init() {
        super.init()
        
        for plugin in OECorePlugin.allPlugins {
            let download = CoreDownload(plugin: plugin)
            let bundleID = plugin.bundleIdentifier.lowercased()
            coresDict[bundleID] = download
        }
        
        updateCoreList()
    }
    
    private static func parseCoreList(data: Data) throws -> [CoreListEntry] {
        let manifest = try XMLDocument(data: data, options: [])
        let coreNodes = try manifest.nodes(forXPath: "/cores/core") as? [XMLElement] ?? []
        
        return coreNodes.compactMap { coreNode in
            guard
                let identifier = coreNode.attribute(forName: "id")?.stringValue,
                let name = coreNode.attribute(forName: "name")?.stringValue,
                let appcastURLString = coreNode.attribute(forName: "appcastURL")?.stringValue,
                let appcastURL = URL(string: appcastURLString)
            else { return nil }
            
            let systemNodes = (try? coreNode.nodes(forXPath: "./systems/system")) as? [XMLElement] ?? []
            var systemIdentifiers: [String] = []
            var systemNames: [String] = []
            
            for systemNode in systemNodes {
                guard let systemIdentifier = systemNode.attribute(forName: "id")?.stringValue else {
                    continue
                }
                let systemName = systemNode.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines)
                systemIdentifiers.append(systemIdentifier)
                systemNames.append((systemName?.isEmpty == false) ? systemName! : systemIdentifier)
            }
            
            return CoreListEntry(
                identifier: identifier,
                name: name,
                appcastURL: appcastURL,
                systemIdentifiers: systemIdentifiers,
                systemNames: systemNames
            )
        }
    }
    
    private func updateCoreList() {
        willChangeValue(forKey: #keyPath(coreList))
        coreList = coresDict.values.sorted {
            $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
        didChangeValue(forKey: #keyPath(coreList))
    }
    
    @objc func checkForUpdates() {
        guard Self.remoteUpdatesEnabled else {
            if #available(macOS 11.0, *) {
                Logger.download.info("Remote core update checks are disabled in this build.")
            }
            return
        }
        
        guard Thread.isMainThread else {
            performSelector(onMainThread: #selector(checkForUpdates), with: nil, waitUntilDone: false)
            return
        }
        
        guard let coreListURL = coreListURL else {
            if #available(macOS 11.0, *) {
                Logger.download.error("Missing or invalid OECoreListURL in app Info.plist; skipping core update check.")
            }
            return
        }
        
        let task = URLSession.shared.dataTask(with: coreListURL) { data, response, error in
            if let error {
                if #available(macOS 11.0, *) {
                    Logger.download.error("Failed to download core list \(coreListURL, privacy: .public): \(error, privacy: .public)")
                }
                return
            }
            
            guard let data else {
                if #available(macOS 11.0, *) {
                    Logger.download.error("Data was nil for core list \(coreListURL, privacy: .public)")
                }
                return
            }
            
            let entries: [CoreListEntry]
            do {
                entries = try Self.parseCoreList(data: data)
            } catch {
                if #available(macOS 11.0, *) {
                    Logger.download.error("Failed to process core list XML for \(coreListURL, privacy: .public): \(error, privacy: .public)")
                }
                return
            }
            
            var entriesByIdentifier: [String: CoreListEntry] = [:]
            for entry in entries {
                entriesByIdentifier[entry.identifier.lowercased()] = entry
            }
            
            DispatchQueue.main.async {
                for plugin in OECorePlugin.allPlugins {
                    let identifier = plugin.bundleIdentifier.lowercased()
                    guard let entry = entriesByIdentifier[identifier] else {
                        if #available(macOS 11.0, *) {
                            Logger.download.info("Core \(identifier, privacy: .public) is not listed in the OpenEmu Next core manifest; skipping update check.")
                        }
                        continue
                    }
                    
                    self.checkForUpdateInformation(url: entry.appcastURL, plugin: plugin) { item in
                        DispatchQueue.main.async {
                            self.updaterDidFindValidUpdate(for: plugin, item: item)
                        }
                    }
                }
            }
        }
        task.resume()
    }
    
    private func checkForUpdateInformation(url: URL, plugin: OECorePlugin, handler: @escaping (CoreAppcastItem) -> Void) {
        let task = URLSession.shared.dataTask(with: url) { data, response, error in
            if let error {
                if #available(macOS 11.0, *) {
                    Logger.download.error("Failed to download \(url, privacy: .public): \(error, privacy: .public)")
                }
                return
            }
            
            guard let data else {
                if #available(macOS 11.0, *) {
                    Logger.download.error("Data was nil for \(url, privacy: .public): \(error, privacy: .public)")
                }
                return
            }
            
            do {
                let items: [XMLElement]
                let appcast = try XMLDocument(data: data)
                items = try appcast.nodes(forXPath: "/rss/channel/item") as! [XMLElement]
                
                for item in items {
                    if let enclosure = item.elements(forName: "enclosure").first,
                       let fileURL = enclosure.attribute(forName: "url")?.stringValue,
                       let url = URL(string: fileURL),
                       let version = enclosure.attribute(forName: "sparkle:version")?.stringValue,
                       let minOSVersion = item.elements(forName: "sparkle:minimumSystemVersion").first?.stringValue,
                       SUStandardVersionComparator.default.compareVersion(version, toVersion: plugin.version) == .orderedDescending
                    {
                        let item = CoreAppcastItem(url: url, version: version, minOSVersion: minOSVersion)
                        if item.isSupported {
                            handler(item)
                        }
                    }
                }
            } catch {
                if #available(macOS 11.0, *) {
                    Logger.download.error("Failed to process XML document for \(url, privacy: .public): \(error, privacy: .public)")
                }
            }
        }
        
        task.resume()
    }
    
    func checkForUpdatesAndInstall() {
        guard Self.remoteUpdatesEnabled else {
            if #available(macOS 11.0, *) {
                Logger.download.info("Remote core update checks and auto-install are disabled in this build.")
            }
            return
        }
        
        if let val = ProcessInfo.processInfo.environment["OE_DISABLE_UPDATE_CHECK"] as? NSString, val.boolValue {
            if #available(macOS 11.0, *) {
                Logger.download.info("OE_DISABLE_UPDATE_CHECK found; skipping check for updates.")
            }
            return
        }
        autoInstall = true
        checkForUpdates()
    }
    
    func checkForNewCores(completionHandler handler: ((_ error: Error?) -> Void)? = nil) {
        guard Self.remoteUpdatesEnabled else {
            if let handler {
                DispatchQueue.main.async {
                    handler(nil)
                }
            }
            return
        }
        
        guard lastCoreListURLTask == nil else {
            handler?(Errors.newCoreCheckAlreadyPendingError)
            return
        }
        
        guard let coreListURL = coreListURL else {
            handler?(Errors.noDownloadableCoreForIdentifierError)
            return
        }
        
        lastCoreListURLTask = URLSession.shared.dataTask(with: coreListURL) { data, response, error in
            var completionError = error
            var entries: [CoreListEntry] = []
            
            if let error {
                if #available(macOS 11.0, *) {
                    Logger.download.error("Failed to check for new cores for \(coreListURL, privacy: .public): \(error, privacy: .public)")
                }
            } else if let data {
                do {
                    entries = try Self.parseCoreList(data: data)
                } catch {
                    if #available(macOS 11.0, *) {
                        Logger.download.error("Failed to process core list XML for \(coreListURL, privacy: .public): \(error, privacy: .public)")
                    }
                    completionError = error
                }
            } else {
                if #available(macOS 11.0, *) {
                    Logger.download.error("Data was nil for \(coreListURL, privacy: .public)")
                }
                completionError = Errors.invalidCoreListError
            }
            
            DispatchQueue.main.async {
                if completionError == nil {
                    self.addNewCores(from: entries)
                    self.updateCoreList()
                }
                
                handler?(completionError)
                
                self.lastCoreListURLTask = nil
            }
        }
        
        lastCoreListURLTask?.resume()
    }
    
    private func addNewCores(from entries: [CoreListEntry]) {
        for entry in entries {
            let coreID = entry.identifier.lowercased()
            guard coresDict[coreID] == nil, !pendingCoreIdentifiers.contains(coreID) else {
                continue
            }
            
            pendingCoreIdentifiers.insert(coreID)
            
            let download = CoreDownload()
            download.name = entry.name
            download.bundleIdentifier = coreID
            download.systemNames = entry.systemNames
            download.systemIdentifiers = entry.systemIdentifiers
            download.canBeInstalled = true
            
            let appcast = CoreAppcast(url: entry.appcastURL)
            appcast.fetch {
                DispatchQueue.main.async {
                    self.pendingCoreIdentifiers.remove(coreID)
                    guard self.coresDict[coreID] == nil else { return }
                    
                    download.appcastItem = appcast.items.first { $0.isSupported }
                    download.delegate = self
                    
                    if download == self.coreDownload {
                        download.start()
                    }
                    
                    self.coresDict[coreID] = download
                    self.updateCoreList()
                }
            }
        }
    }
    
    func cancelCheckForNewCores() {
        lastCoreListURLTask?.cancel()
        lastCoreListURLTask = nil
    }
    
    // MARK: - Installing with OEAlert
    
    func installCore(for game: OEDBGame, withCompletionHandler handler: @escaping (_ plugin: OECorePlugin?, _ error: Error?) -> Void) {
        guard Self.remoteUpdatesEnabled else {
            handler(nil, Errors.noDownloadableCoreForIdentifierError)
            return
        }
        
        let systemIdentifier = game.system?.systemIdentifier ?? ""
        var validPlugins = coreList.filter { $0.systemIdentifiers.contains(systemIdentifier) }
        
        if !validPlugins.isEmpty {
            let download: CoreDownload
            
            if validPlugins.count == 1 {
                download = validPlugins.first!
            } else {
                // Sort by core name alphabetically to match our automatic core picker behavior
                validPlugins.sort {
                    $0.name.localizedStandardCompare($1.name) == .orderedAscending
                }
                
                // Check if a core is set as default in AppDelegate
                var defaultCore: CoreDownload?
                let key = "defaultCore.\(systemIdentifier)"
                if let defaultCoreID = UserDefaults.standard.string(forKey: key) {
                    defaultCore = validPlugins.first(where: { defaultCoreID.caseInsensitiveCompare($0.bundleIdentifier) == .orderedSame })
                }
                
                // Use default core plugin for this system, otherwise just use first found from the sorted list
                if let defaultCore {
                    download = defaultCore
                } else {
                    download = validPlugins.first!
                }
            }
            
            let coreName = download.name
            let message = String(format: NSLocalizedString("OpenEmu uses 'Cores' to emulate games. You need the %@ Core to play %@", comment: ""), coreName, game.displayName)
            installCore(with: download, message: message, completionHandler: handler)
        }
        else {
            handler(nil, Errors.noDownloadableCoreForIdentifierError)
        }
    }
    
    func installCore(for state: OEDBSaveState, withCompletionHandler handler: @escaping (_ plugin: OECorePlugin?, _ error: Error?) -> Void) {
        guard Self.remoteUpdatesEnabled else {
            handler(nil, Errors.noDownloadableCoreForIdentifierError)
            return
        }
        
        let coreID = state.coreIdentifier.lowercased()
        if let download = coresDict[coreID] {
            let coreName = download.name
            let message = String(format: NSLocalizedString("To launch the save state %@ you will need to install the '%@' Core", comment: ""), state.displayName, coreName)
            installCore(with: download, message: message, completionHandler: handler)
        } else {
            // TODO: create proper error saying that no core is available for the state
            handler(nil, Errors.noDownloadableCoreForIdentifierError)
        }
    }
    
    func installCore(with download: CoreDownload, message: String, completionHandler handler: @escaping (_ plugin: OECorePlugin?, _ error: Error?) -> Void) {
        guard Self.remoteUpdatesEnabled else {
            handler(nil, Errors.noDownloadableCoreForIdentifierError)
            return
        }
        
        let alert = OEAlert()
        alert.messageText = NSLocalizedString("Missing Core", comment: "")
        alert.informativeText = message
        alert.defaultButtonTitle = NSLocalizedString("Install", comment: "")
        alert.alternateButtonTitle = NSLocalizedString("Cancel", comment: "")
        alert.setDefaultButtonAction(#selector(startInstall), andTarget: self)
        
        coreIdentifier = coresDict.first(where: { $1 == download })?.key
        completionHandler = handler
        
        self.alert = alert
        
        if alert.runModal() == .alertSecondButtonReturn {
            handler(nil, NSError(domain: NSCocoaErrorDomain, code: NSUserCancelledError))
        }
        
        completionHandler = nil
        coreDownload = nil
        coreIdentifier = nil
        
        self.alert = nil
    }
    
    func installCore(with download: CoreDownload, completionHandler handler: @escaping (_ plugin: OECorePlugin?, _ error: Error?) -> Void) {
        guard Self.remoteUpdatesEnabled else {
            handler(nil, Errors.noDownloadableCoreForIdentifierError)
            return
        }
        
        let alert = OEAlert()
        
        coreIdentifier = coresDict.first(where: { $1 == download })?.key
        completionHandler = handler
        self.alert = alert
        
        alert.performBlockInModalSession {
            self.startInstall()
        }
        alert.runModal()
        
        completionHandler = nil
        coreDownload = nil
        coreIdentifier = nil
        
        self.alert = nil
    }
    
    // MARK: -
    
    @objc func cancelInstall() {
        coreDownload?.cancel()
        completionHandler = nil
        coreDownload = nil
        alert?.close(withResult: .alertSecondButtonReturn)
        alert = nil
        coreIdentifier = nil
    }
    
    @objc func startInstall() {
        guard Self.remoteUpdatesEnabled else {
            cancelInstall()
            return
        }
        alert?.messageText = NSLocalizedString("Downloading and Installing Core…", comment: "")
        alert?.informativeText = ""
        alert?.defaultButtonTitle = ""
        alert?.setAlternateButtonAction(#selector(cancelInstall), andTarget: self)
        alert?.showsProgressbar = true
        alert?.progress = 0
        
        guard
            let coreID = coreIdentifier,
            let pluginDL = coresDict[coreID]
        else {
            alert?.messageText = NSLocalizedString("Error!", comment: "")
            alert?.informativeText = NSLocalizedString("The core could not be downloaded. Try installing it from the Cores preferences.", comment: "")
            alert?.defaultButtonTitle = NSLocalizedString("OK", comment: "")
            alert?.alternateButtonTitle = ""
            alert?.setDefaultButtonAction(#selector(OEAlert.buttonAction(_:)), andTarget: alert)
            alert?.showsProgressbar = false
            
            return
        }
        
        coreDownload = pluginDL
        coreDownload?.start()
    }
    
    func failInstallWithError(_ error: Error?) {
        alert?.close(withResult: .alertFirstButtonReturn)
        
        completionHandler?(OECorePlugin.corePlugin(bundleIdentifier: coreIdentifier!), error)
        
        alert = nil
        coreIdentifier = nil
        completionHandler = nil
    }
    
    func finishInstall() {
        alert?.close(withResult: .alertFirstButtonReturn)
        
        completionHandler?(OECorePlugin.corePlugin(bundleIdentifier: coreIdentifier!), nil)
        
        alert = nil
        coreIdentifier = nil
        completionHandler = nil
    }
    
    // MARK: - Other user-initiated (= with error reporting) downloads
    
    func installCoreInBackgroundUserInitiated(_ download: CoreDownload) {
        guard Self.remoteUpdatesEnabled else { return }
        assert(download.delegate === self, "download \(download)'s delegate is not the singleton CoreUpdater!?")
        
        pendingUserInitiatedDownloads.insert(download)
        
        download.start()
    }
}

// MARK: - CoreDownload Delegate

private var CoreDownloadProgressContext = 0

extension CoreUpdater: CoreDownloadDelegate {
    
    func coreDownloadDidStart(_ download: CoreDownload) {
        updateCoreList()
        
        download.addObserver(self, forKeyPath: #keyPath(CoreDownload.progress), options: [.new, .old, .initial, .prior], context: &CoreDownloadProgressContext)
    }
    
    func coreDownloadDidFinish(_ download: CoreDownload) {
        updateCoreList()
        
        download.removeObserver(self, forKeyPath: #keyPath(CoreDownload.progress), context: &CoreDownloadProgressContext)
        
        if download == coreDownload {
            finishInstall()
        }
        
        pendingUserInitiatedDownloads.remove(download)
    }
    
    func coreDownloadDidFail(_ download: CoreDownload, withError error: Error?) {
        updateCoreList()
        
        if download == coreDownload {
            failInstallWithError(error)
        }
        
        if pendingUserInitiatedDownloads.contains(download),
           let error = error {
            NSApp.presentError(error)
        }
        
        pendingUserInitiatedDownloads.remove(download)
    }
    
    override func observeValue(forKeyPath keyPath: String?, of object: Any?, change: [NSKeyValueChangeKey : Any]?, context: UnsafeMutableRawPointer?) {
        
        guard context == &CoreDownloadProgressContext else {
            return super.observeValue(forKeyPath: keyPath, of: object, change: change, context: context)
        }
        
        if let object = object as? CoreDownload,
           object == coreDownload {
            alert?.progress = coreDownload!.progress
        }
    }
}

extension CoreUpdater {
    
    private func updaterDidFindValidUpdate(for plugin: OECorePlugin, item: CoreAppcastItem) {
        
        let coreID = plugin.bundleIdentifier.lowercased()
        let download = coresDict[coreID]
        download?.hasUpdate = true
        download?.appcastItem = item
        download?.delegate = self
        
        if autoInstall {
            download?.start()
        }
        
        updateCoreList()
    }
}

private final class CoreAppcast {
    
    let url: URL
    var items: [CoreAppcastItem] = []
    
    init(url: URL) {
        self.url = url
    }
    
    func fetch(completionHandler handler: (() -> Void)? = nil) {
        let url = url
        let task = URLSession.shared.dataTask(with: url) { data, response, error in
            defer { handler?() }
            
            guard let data else { return }
            
            do {
                self.items = try self.process(data: data)
            } catch { 
                if #available(macOS 11.0, *) {
                    Logger.download.error("Failed to process data for \(url, privacy: .public): \(error, privacy: .public)")
                }
            }
        }
        
        task.resume()
    }
    
    private func process(data: Data) throws -> [CoreAppcastItem] {
        let appcast = try XMLDocument(data: data, options: [])
        let items = try appcast.nodes(forXPath: "/rss/channel/item") as! [XMLElement]
        return items.compactMap { item in
            if let enclosure = item.elements(forName: "enclosure").first,
               let fileURL = enclosure.attribute(forName: "url")?.stringValue,
               let url = URL(string: fileURL),
               let version = enclosure.attribute(forName: "sparkle:version")?.stringValue,
               let minOSVersion = item.elements(forName: "sparkle:minimumSystemVersion").first?.stringValue
            {
                return .init(url: url, version: version, minOSVersion: minOSVersion)
            } else {
                return nil
            }
        }
    }
}

struct CoreAppcastItem {
    
    var version: String
    var fileURL: URL
    var minimumSystemVersion: String
    
    init(url: URL, version: String, minOSVersion: String) {
        fileURL = url
        self.version = version
        minimumSystemVersion = minOSVersion
    }
    
    var isSupported: Bool {
        return SUStandardVersionComparator.default.compareVersion(minimumSystemVersion, toVersion: Self.osVersionString) != .orderedDescending
    }
    
    private static let osVersionString: String = {
        let osVersion = ProcessInfo.processInfo.operatingSystemVersion
        return "\(osVersion.majorVersion).\(osVersion.minorVersion).\(osVersion.patchVersion)"
    }()
}
