import AppKit

@main struct Agent {
    // The DMG ships the helper inside the app. The source installer keeps a standalone copy.
    static var applicationURL:URL {
        if let executable=Bundle.main.executableURL {
            let contents=executable.deletingLastPathComponent().deletingLastPathComponent()
            let app=contents.deletingLastPathComponent()
            if contents.lastPathComponent=="Contents", app.pathExtension=="app" {return app}
        }
        return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications/Keyron Desk.app")
    }
    static func startAppIfNeeded() {
        guard let lib=try? Disk.load(), lib.needsBackground,
              NSRunningApplication.runningApplications(withBundleIdentifier:"local.keyron.desk").isEmpty else{return}
        let url=applicationURL
        guard Bundle(url:url)?.bundleIdentifier=="local.keyron.desk" else{return}
        let config=NSWorkspace.OpenConfiguration()
        config.activates=false
        config.addsToRecentItems=false
        config.arguments=["--background"]
        NSWorkspace.shared.openApplication(at:url,configuration:config,completionHandler:nil)
    }
    static func main() throws {
        switch CommandLine.arguments.dropFirst().first {
        case "--version":
            guard let bundle=Bundle(url:applicationURL),bundle.bundleIdentifier=="local.keyron.desk",
                  let version=bundle.infoDictionary?["CFBundleShortVersionString"] as? String else {exit(1)}
            print("KeyronProfile", version)
        case "--export":
            guard CommandLine.arguments.count==3 else {exit(64)}
            let url=URL(fileURLWithPath:CommandLine.arguments[2])
            do {
                guard !FileManager.default.fileExists(atPath:url.path) else{throw Issue("Файл уже существует.")}
                let snapshot=try SettingsFile.snapshot()
                try snapshot.write(url)
                guard try SettingsFile.read(url)==snapshot else{throw Issue("Не удалось проверить экспорт.")}
                print("Export verified",snapshot.library.profiles.count,snapshot.library.automation?.items.count ?? 0)
            } catch {
                FileHandle.standardError.write(Data((error.localizedDescription+"\n").utf8))
                exit(1)
            }
        case "--initialize": _ = try Disk.openLibrary()
        case "--prepare-update":
            // Request a normal quit of this installation. The existing app may veto
            // if the user has unsaved edits. Never force-terminate a process.
            let expected=FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications/Keyron Desk.app").standardizedFileURL.path
            let instances=NSRunningApplication.runningApplications(withBundleIdentifier:"local.keyron.desk").filter{
                $0.bundleURL?.standardizedFileURL.path==expected
            }
            for app in instances where !app.isTerminated {
                if !app.terminate() {exit(75)}
            }
            let deadline=Date().addingTimeInterval(6)
            while Date()<deadline && instances.contains(where:{!$0.isTerminated}) {
                RunLoop.current.run(until:Date().addingTimeInterval(0.1))
            }
            if instances.contains(where:{!$0.isTerminated}) {exit(75)}
        case "--add-rules":
            try Disk.locked {
                var lib=try Disk.load()
                guard lib.automation==nil else{return}
                let backup=Disk.directory.appendingPathComponent("before-autoprofiles.json")
                if !FileManager.default.fileExists(atPath:backup.path) {try Disk.save(lib,backup)}
                lib.addSuggestedRules()
                try Disk.save(lib)
            }
        case "--on-connect":
            var launched=false
            KDOnConnect{ mask in
                if !launched {launched=true; startAppIfNeeded()}
                return Driver.restore(mask:Int(mask))
            }
        case "--status":
            let lib=try Disk.load()
            let h=Hardware()
            print(lib.active.name)
            if let rules=lib.automation {
                let bundle=NSWorkspace.shared.frontmostApplication?.bundleIdentifier
                print("Focus matches active profile:",rules.target(bundle,current:lib.activeID)==lib.activeID)
            }
            print("External pointing devices limited to KRN:",KDSoleMouse())
            for device in UnitKind.allCases {print(device.model,h.connected(device),h.same(device,lib.active.tuning))}
            if let rules=lib.automation {
                print("Automatic:",rules.enabled)
                for rule in rules.items where rule.enabled {
                    print(rule.name,lib.profiles.first{$0.id==rule.profileID}?.name ?? "-")
                }
            }
        default: exit(64)
        }
    }
}
