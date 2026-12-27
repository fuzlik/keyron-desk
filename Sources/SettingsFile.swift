import Foundation

// A portable snapshot contains no launch agents, file paths, privacy grants or event history.
struct SettingsFile: Codable, Equatable {
    let format:String
    let version:Int
    let restoreOnConnect:Bool
    let library:Library
    static let maxBytes=8*1024*1024
    static let backups=Disk.directory.appendingPathComponent("Backups",isDirectory:true)
    init(_ library:Library,restore:Bool) {
        format="Keyron Desk"
        version=1
        self.library=library
        restoreOnConnect=restore
    }
    static func snapshot()throws->Self {
        try Disk.locked{Self(try Disk.load(),restore:Disk.automatic)}
    }
    private func validate()throws {
        guard format=="Keyron Desk",version==1 else{throw Issue("Эта версия файла не поддерживается.")}
        guard library.valid else {throw Issue("Проверь профили, сочетания и связи с приложениями в файле.")}
        let profiles=library.profiles
        func title(_ text:String,_ limit:Int)->Bool {
            !text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty &&
            text.count<=limit && text.rangeOfCharacter(from:.controlCharacters)==nil
        }
        var names=Set<String>()
        for profile in profiles {
            let name=profile.name.trimmingCharacters(in:.whitespacesAndNewlines)
            guard title(profile.name,28),title(profile.symbol,120),
                  names.insert(name.lowercased()).inserted else {
                throw Issue("Названия профилей должны быть уникальными и не длиннее 28 символов.")
            }
        }
        for r in library.automation?.items ?? [] {
            guard title(r.name,256),title(r.bundle,512) else {throw Issue("Некорректное правило приложения.")}
        }
    }
    static func decode(_ data:Data,defaultRestore:Bool)throws->Self {
        guard data.count<=maxBytes else{throw Issue("Файл больше 8 МБ. Выбери файл настроек Keyron Desk.")}
        let decoder=JSONDecoder()
        let value:Self
        if let snapshot=try? decoder.decode(Self.self,from:data) {
            value=snapshot
        } else if let top=try? JSONSerialization.jsonObject(with:data) as? [String:Any],
                  top["format"]==nil,top["version"]==nil,top["library"]==nil,
                  let legacy=try? decoder.decode(Library.self,from:data) {
            value=Self(legacy,restore:defaultRestore)
        } else {throw Issue("Файл не распознан. Выбери JSON из Keyron Desk или profiles.json.")}
        try value.validate()
        return value
    }
    static func read(_ url:URL)throws->Self {
        let attributes=try url.resourceValues(forKeys:[.isRegularFileKey,.fileSizeKey])
        guard url.isFileURL,attributes.isRegularFile==true,let bytes=attributes.fileSize,bytes<=maxBytes
        else {throw Issue("Выбери обычный JSON-файл размером до 8 МБ.")}
        let file=try FileHandle(forReadingFrom:url)
        defer {try? file.close()}
        var result=Data()
        while let chunk=try file.read(upToCount:min(65536,maxBytes+1-result.count)),!chunk.isEmpty {
            result.append(chunk)
            if result.count>maxBytes {break}
        }
        return try decode(result,defaultRestore:Disk.automatic)
    }
    func encode()throws->Data {
        try validate()
        let encoder=JSONEncoder()
        encoder.outputFormatting=[.prettyPrinted,.sortedKeys,.withoutEscapingSlashes]
        let data=try encoder.encode(self)
        guard data.count<=Self.maxBytes else {throw Issue("Файл настроек больше 8 МБ.")}
        return data
    }
    func write(_ url:URL)throws {
        let target=url.standardizedFileURL.resolvingSymlinksInPath()
        let service=Disk.directory.standardizedFileURL.resolvingSymlinksInPath()
        guard target.isFileURL, target.pathExtension.lowercased()=="json",
              !target.path.lowercased().hasPrefix(service.path.lowercased()+"/") else {
            throw Issue("Выбери файл .json вне служебной папки Keyron Desk.")
        }
        try encode().write(to:url,options:.atomic)
    }
    @discardableResult
    func install(replacing expected:Self)throws->URL {
        try validate()
        return try Disk.locked {
            let current=Self(try Disk.load(),restore:Disk.automatic)
            guard current==expected else {throw Issue("Настройки изменились после предпросмотра. Выбери файл заново.")}
            guard current != self else {throw Issue("Настройки уже совпадают.")}
            let fm=FileManager.default
            try fm.createDirectory(at:Self.backups,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
            let stamp=ISO8601DateFormatter().string(from:Date()).replacingOccurrences(of:":",with:"-")
            let backup=Self.backups.appendingPathComponent("Keyron-\(stamp)-\(UUID().uuidString.prefix(8)).json")
            try current.encode().write(to:backup,options:.atomic)
            guard try Self.read(backup)==current else {throw Issue("Не удалось проверить резервную копию.")}
            try Driver.transact(library.active.tuning,previous:current.library) {
                try Disk.setRestoreLocked(restoreOnConnect)
                do {try Disk.save(library)}
                catch {
                    try Disk.setRestoreLocked(current.restoreOnConnect)
                    throw error
                }
            }
            return backup
        }
    }
}

struct ImportPlan:Equatable {
    let fileName:String
    let before:SettingsFile
    let after:SettingsFile
    var unchanged:Bool {before==after}
    var oldProfiles:[Profile] {before.library.profiles}
    var newProfiles:[Profile] {after.library.profiles}
    var oldRules:[BindingRule] {before.library.automation?.items ?? []}
    var newRules:[BindingRule] {after.library.automation?.items ?? []}
    var removed:[Profile] {oldProfiles.filter{old in !newProfiles.contains{$0.id==old.id}}}
    var removedRules:[BindingRule] {oldRules.filter{old in !newRules.contains{$0.bundle==old.bundle}}}
    func profileStatus(_ p:Profile)->String {
        guard let old=oldProfiles.first(where:{$0.id==p.id}) else{return "Новый"}
        return old==p ? "Без изменений":"Изменён"
    }
    func ruleStatus(_ r:BindingRule)->String {
        guard let old=oldRules.first(where:{$0.bundle==r.bundle}) else{return "Новое"}
        return old==r ? "Без изменений":"Изменено"
    }
    var actions:Int {newProfiles.reduce(0){$0+$1.tuning.programs.count}}
}
