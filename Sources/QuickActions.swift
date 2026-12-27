import Foundation

// Only read the accessory snapshot. It needs no device pairing or Bluetooth session.
enum AccessoryCharge {
    static func parse(_ output:String)->[UnitKind:Int] {
        let names:[String:UnitKind]=["KEYRON Scout 5.0":.keyboard, "KRN WM-T08-1":.mouse]
        var result=[UnitKind:Int](),seen=Set<UnitKind>()
        for line in output.components(separatedBy:.newlines) {
            let item=line.trimmingCharacters(in:.whitespaces)
            guard item.hasPrefix("-"),let marker=item.range(of:"(id="),
                  let kind=names[item[..<marker.lowerBound].dropFirst().trimmingCharacters(in:.whitespaces)] else{continue}
            // Avoid attributing an ambiguous or malformed report to the wrong peripheral.
            guard seen.insert(kind).inserted else {result[kind]=nil; continue}
            let tail=item[marker.upperBound...]
            guard let end=tail.firstIndex(of:")"), UInt64(tail[..<end]) != nil else{continue}
            let reading=tail[tail.index(after:end)...].trimmingCharacters(in:.whitespaces)
            guard let pct=reading.firstIndex(of:"%"),
                  let n=Int(reading[..<pct].trimmingCharacters(in:.whitespaces)),
                  (0...100).contains(n) else{continue}
            result[kind]=n
        }
        return result
    }
    static func read()->[UnitKind:Int] {
        let process=Process(),pipe=Pipe()
        process.executableURL=URL(fileURLWithPath:"/usr/bin/pmset")
        process.arguments=["-g","accps"]
        process.environment=["LC_ALL":"C","PATH":"/usr/bin:/bin"]
        process.standardOutput=pipe
        process.standardError=FileHandle.nullDevice
        do {try process.run()} catch {return [:]}
        let timeout=DispatchWorkItem { if process.isRunning {process.terminate()} }
        DispatchQueue.global(qos:.utility).asyncAfter(deadline:.now()+4,execute:timeout)
        defer {timeout.cancel()}
        let output=pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus==0 else{return [:]}
        return parse(String(decoding:output,as:UTF8.self))
    }
}
extension Hardware {
    var accessoryIDs:[UnitKind:NSNumber] {
        Dictionary(uniqueKeysWithValues:UnitKind.allCases.compactMap { unit in
            guard let id=row(unit)?["id"] as? NSNumber else{return nil}
            return (unit,id)
        })
    }
    func charge(_ values:[UnitKind:Int],for unit:UnitKind,matching ids:[UnitKind:NSNumber])->Int? {
        guard let id=ids[unit], id==row(unit)?["id"] as? NSNumber else{return nil}
        return values[unit]
    }
}
extension Desk {
    var quickBlocked:Bool {dirty || overlay != nil || error != nil || mouseEditorOpen}
    var automaticProfiles:Bool {rules.enabled && !manualProfile}
    var pointerBase:Double {Double(max(8192,library.baseline.pointer))}
    var pointerPercent:Double {Double(library.active.tuning.pointer)*100/pointerBase}
    var pointerLimit:Double {min(250,floor(196608*100/pointerBase))}
    var quickPointerAvailable:Bool {
        !quickBlocked && hardware.connected(.mouse) && library.active.tuning.mouse.acceleration
    }
    func setMenuEnabled(_ value:Bool) throws {
        var next=library
        next.menuBarEnabled=value ? nil : false
        try persist(next)
        onMenuChanged?()
    }
    private func readyForMenu()throws {
        if quickBlocked {throw Issue("Заверши редактирование в Keyron Desk.")}
    }
    // A pin lasts for this app session. Keep the saved per-app rules untouched.
    func quickProfile(_ id:UUID)throws {
        try readyForMenu()
        guard let profile=library.profiles.first(where:{$0.id==id}) else{throw Issue("Профиль больше недоступен.")}
        var next=library
        next.activeID=id
        if id != library.activeID || outOfSync {try persist(next,apply:true)}
        manualProfile=rules.enabled
        selected=id;edit=profile.tuning
        saved=nil;currentRule=nil;autoProblem=nil
        refresh()
        onRulesChanged?()
    }
    func resumeProfiles()throws {
        try readyForMenu()
        guard rules.enabled else {throw Issue("Включи автопрофили в Keyron Desk.")}
        let id=rules.target(lastBundle,current:library.activeID)
        var next=library
        next.activeID=id
        if id != library.activeID || outOfSync {try persist(next,apply:true)}
        manualProfile=false
        selected=id;edit=library.active.tuning
        currentRule=rules.items.first{$0.enabled && $0.bundle==lastBundle}?.name
        saved=nil;autoProblem=nil
        refresh()
        onRulesChanged?()
    }
    func quickSpeed(_ percent:Double,profileID:UUID)throws {
        try readyForMenu()
        guard profileID==library.activeID,let i=library.profiles.firstIndex(where:{$0.id==profileID}) else {
            throw Issue("Профиль сменился. Повтори настройку скорости.")
        }
        guard percent.isFinite, quickPointerAvailable else{throw Issue("Проверь подключение мыши и ускорение курсора.")}
        var next=library
        let amount=min(pointerLimit,max(20,percent.rounded()))
        let raw=Int((amount*pointerBase/100).rounded())
        guard next.profiles[i].tuning.pointer != raw else{return}
        next.profiles[i].tuning.pointer=raw
        try Disk.locked {
            let current=try Disk.load()
            guard current==library else{throw Issue("Профили были изменены. Открой Keyron Desk заново.")}
            try Driver.transact(next.active.tuning,previous:current,mask:UnitKind.mouse.mask,pointerOnly:true) {
                try Disk.save(next)
            }
        }
        library=next
        if selected==profileID {edit.pointer=raw}
        saved=nil
        refresh()
    }
}
