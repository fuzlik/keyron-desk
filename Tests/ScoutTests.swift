import AppKit
import Carbon
enum ScoutTests {
    static func run() throws {
        let caps=ScoutKey.rows.flatMap{$0}
        precondition(caps.count==68 && Set(caps.map(\.id)).count==68)
        precondition(ScoutKey.rows.allSatisfy{$0.map(\.width).reduce(0,+)==16})
        precondition(ScoutKey.rows.compactMap{$0.last?.id}==[53,76,75,78,79])
        precondition(ScoutKey.functions.count==12 && ScoutKey.byCode[0]==nil)
        precondition(ScoutKey.functions[6].id==64)
        precondition(Set(MouseShortcut.keys.map{$0.0}).count==MouseShortcut.keys.count)
        precondition(Set(ScoutRuntime.virtualKeys).count==KeyProgram.maxPrograms)
        let copy=KeyProgram(steps:[KeyStep(chord:MouseShortcut(8))])
        let macro=KeyProgram(name:"Пример",steps:[KeyStep(chord:MouseShortcut(0),pause:350),KeyStep(chord:MouseShortcut(8,[.command,.shift]))])
        precondition(KeyProgram(steps:macro.steps).title=="Макрос · 2 шага")
        precondition(KeyProgram(steps:Array(repeating:macro.steps[0],count:5)).title=="Макрос · 5 шагов")
        var t=Tuning()
        let key=ScoutKey.byCode[75]!, extra=ScoutKey.byCode[78]!
        for k in ScoutKey.all {
            var a=Tuning()
            a.assign(k,to:41);precondition(a.valid())
            a.assign(k,program:copy);precondition(a.valid() && a.programs.count==1 && a.mapping[String(k.id)]==nil)
            a.assign(k,to:MediaKey.play.usage);precondition(a.valid() && a.programs.isEmpty)
            a.assign(k);precondition(a.action(k)==nil && a.valid())
        }
        t.assign(ScoutKey(0,"Fn"),to:41)
        precondition(t==Tuning())
        print("PASS 68 keys, Fn, row widths, bilingual labels and assignments for all Scout usages")
        t.assign(key,program:macro);t.assign(extra,program:copy)
        for (i,event) in MediaKey.allCases.enumerated() {
            t.assign(ScoutKey.functions[6+i],to:event.usage)
            precondition(MediaKey.find(event.usage)==event)
        }
        precondition(t.programs.count==2 && t.runtimeMap["75"]==104 && t.runtimeMap["78"]==105)
        precondition(t.valid() && t.mapping["226"]==227 && t.mapping["227"]==226 && t.mapping["224"]==nil && t.mapping["44"]==nil)
        var broken=t;broken.mapping["75"]=41;precondition(!broken.valid())
        broken=t;broken.mapping["07"]=9;precondition(!broken.valid())
        broken=t;broken.mapping["5"]=0xC00000099;precondition(!broken.valid())
        broken=t;broken.mapping["5"]=104;precondition(!broken.valid())
        broken=t;broken.programs["75"]?.steps=[];precondition(!broken.valid())
        broken=t;broken.programs["75"]?.steps[0].pause=5000;precondition(!broken.valid())
        broken=t;broken.programs["75"]?.steps[0].chord.code=65535;precondition(!broken.valid())
        broken=t;broken.programs["75"]?.steps=Array(repeating:macro.steps[0],count:13);precondition(!broken.valid())
        broken=t;broken.programs["75"]?.steps=[KeyStep(chord:MouseShortcut(15,[]))];precondition(!broken.valid())
        broken=t;for n in 4...10 {broken.programs[String(n)]=macro};precondition(!broken.valid())
        print("PASS six media usages, conflicting mappings, invalid macro limits, Ctrl+Space and Mac modifiers")
        let old=try JSONDecoder().decode(Tuning.self,from:JSONEncoder().encode(Tuning()))
        precondition(old.programs.isEmpty && old.valid())
        var lib=Library(old);lib.addSuggestedRules()
        lib.profiles[0].tuning=t
        try Disk.save(lib)
        let check=try Disk.load()
        precondition(check==lib && check.active.tuning==t)
        var autoOff=lib; autoOff.automation?.enabled=false
        precondition(autoOff.needsBackground)
        var plain=t;plain.copy(.keyboard,from:old)
        precondition(plain==old)
        plain.copy(.keyboard,from:t);plain.copy(.mouse,from:old)
        precondition(plain==t)
        var row:[String:NSObject]=["id":NSNumber(value:5)]
        for (field,val) in t.items(.keyboard){row[field]=val}
        KDTestSetDevice("keyboard",row); KDTestSetDevice("mouse",nil)
        _=NSApplication.shared
        if !IsSecureEventInputEnabled() {
            let runtime=ScoutRuntime()
            try runtime.refresh(t,pid:ProcessInfo.processInfo.processIdentifier,trusted:true)
            precondition(Hardware().initial().mapping==t.runtimeMap)
            try runtime.refresh(t,pid:nil,trusted:true)
            precondition(Hardware().initial().mapping==t.mapping)
            try runtime.refresh(t,pid:ProcessInfo.processInfo.processIdentifier,trusted:false)
            precondition(Hardware().initial().mapping==t.mapping)
            try runtime.refresh(t,pid:ProcessInfo.processInfo.processIdentifier,trusted:true)
            runtime.stop()
            precondition(Hardware().initial().mapping==t.mapping)
            print("PASS Carbon registration, no keyboard listener, inactive, permission loss and exit with simulated hardware")
        }
        try Driver.routeKeys(t,active:true)
        precondition(Hardware().same(.keyboard,t) && Hardware().initial().mapping==t.runtimeMap)
        try Driver.routeKeys(t,active:false)
        precondition(Hardware().initial().mapping==t.mapping)
        KDTestFail("mapping")
        do {try Driver.routeKeys(t,active:true);preconditionFailure()}catch{}
        precondition(Hardware().initial().mapping==t.mapping)
        try Driver.routeKeys(t,active:true)
        try Driver.foreground("com.google.Chrome")
        precondition(Hardware().initial().mapping==macSwap)
        try Driver.foreground("com.test.Other")
        precondition(Hardware().initial().mapping==t.mapping)
        KDTestSetDevice("keyboard",nil);try Driver.routeKeys(t,active:false)
        do {try Driver.routeKeys(t,active:true);preconditionFailure()}catch{}
        row["mapping"]=macSwap as NSDictionary
        KDTestSetDevice("keyboard",row)
        precondition(Driver.restore(mask:2)==0 && Hardware().initial().mapping==t.mapping)
        row["mapping"]=["44":42] as NSDictionary;KDTestSetDevice("keyboard",row)
        do {try Driver.routeKeys(t,active:true);preconditionFailure()}catch{}
        precondition(Hardware().initial().mapping==["44":42])
        print("PASS legacy decoding, profile persistence, F13–20 routing, clean disarm, focus switch, reconnect, unrelated mappings")
        let player=KeyPlayer()
        var queue=[DispatchWorkItem](),events=[CGEvent](),enabled=true
        player.allowed={pid in enabled && pid==77}
        player.deliver={evt,pid in precondition(pid==77);events.append(evt)}
        player.schedule={ms,task in precondition(ms==350);queue.append(task)}
        player.play(macro,pid:77)
        precondition(events.count==2 && events[0].type == .keyDown && events[1].type == .keyUp)
        precondition(events[0].getIntegerValueField(.keyboardEventKeycode)==0)
        queue.removeFirst().perform()
        precondition(events.count==4 && events.last?.flags==[.maskCommand,.maskShift] && events[2].getIntegerValueField(.keyboardEventKeycode)==8)
        player.play(macro,pid:77);enabled=false;queue.removeFirst().perform()
        precondition(events.count==6)
        enabled=true;player.play(macro,pid:77);player.cancel();queue.removeFirst().perform()
        precondition(events.count==8)
        player.play(macro,pid:78);precondition(events.count==8)
        print("PASS macro output in memory only, delays, key pairs, modifier flags, focus guard, cancellation")
    }
}
