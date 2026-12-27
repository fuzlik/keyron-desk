import Carbon
import AppKit
import ApplicationServices

// The on-disk mapping never contains our transient F13...F20 triggers.
// A second keyboard, a lost permission or a normal quit restores the ordinary map.
extension Driver {
    static func routeKeys(_ tuning:Tuning, active:Bool) throws {
        guard !tuning.programs.isEmpty else {return}
        try Disk.locked {
            let current=try Disk.load().active.tuning
            guard current==tuning else {throw Issue("Активный профиль уже сменился.")}
            guard let record=Hardware().row(.keyboard) else {
                if active {throw Issue("Ожидаю подключения Scout.")}
                return
            }
            guard let id=record["id"] as? NSNumber, record["custom"]==nil,
                  let map=record["mapping"] as? [String:Int],
                  map==tuning.mapping || map==tuning.runtimeMap
            else {throw Issue("Для Scout обнаружены другие назначения. Проверь профиль.")}
            let next=active ? tuning.runtimeMap:tuning.mapping
            guard next != map else {return}
            guard KDSet("keyboard",id,"mapping",next as NSDictionary) else {
                if let actual=Hardware().row(.keyboard), actual["id"] as? NSNumber == id,
                   let after=actual["mapping"] as? [String:Int], after==tuning.runtimeMap {
                    _=KDSet("keyboard",id,"mapping",tuning.mapping as NSDictionary)
                }
                throw Issue("macOS не приняла сочетания для Scout.")
            }
        }
    }
}

final class KeyPlayer {
    private var pending:DispatchWorkItem?
    private var generation=0
    var deliver:(CGEvent,pid_t)->Void={event,pid in event.postToPid(pid)}
    var allowed:(pid_t)->Bool={pid in
        guard let app=NSWorkspace.shared.frontmostApplication else{return false}
        return app.processIdentifier==pid && app.activationPolicy == .regular &&
            app.bundleIdentifier != "local.keyron.desk" && !IsSecureEventInputEnabled() && AXIsProcessTrusted()
    }
    var schedule:(Int,DispatchWorkItem)->Void={ms,task in
        DispatchQueue.main.asyncAfter(deadline:.now() + .milliseconds(ms),execute:task)
    }
    func cancel() {generation &+= 1; pending?.cancel();pending=nil}
    func play(_ program:KeyProgram, pid:pid_t) {
        cancel()
        guard program.valid else{return}
        send(program,pid,0,generation)
    }
    private func send(_ program:KeyProgram,_ pid:pid_t,_ index:Int,_ token:Int) {
        guard generation==token, allowed(pid) else{return}
        let step=program.steps[index], key=step.chord
        guard let down=CGEvent(keyboardEventSource:nil,virtualKey:CGKeyCode(key.code),keyDown:true),
              let up=CGEvent(keyboardEventSource:nil,virtualKey:CGKeyCode(key.code),keyDown:false) else{return}
        for event in [down,up] {
            event.flags=key.flags
            event.setIntegerValueField(.eventSourceUserData,value:MouseEffect.tag)
            deliver(event,pid)
        }
        guard index+1<program.steps.count else{pending=nil;return}
        let job=DispatchWorkItem{[weak self] in self?.send(program,pid,index+1,token)}
        pending=job
        schedule(step.pause,job)
    }
}

// Register only the assigned function key signals. No keyboard tap or input recording.
final class ScoutRuntime {
    static let signature:UInt32=0x4B524E44
    static let virtualKeys:[Int]=[kVK_F13,kVK_F14,kVK_F15,kVK_F16,kVK_F17,kVK_F18,kVK_F19,kVK_F20]
    private var handler:EventHandlerRef?
    private var refs=[EventHotKeyRef]()
    private var held=Set<Int>()
    private var tuning:Tuning?
    private var pid:pid_t?
    private let player=KeyPlayer()
    private func register(_ count:Int) throws {
        guard (1...Self.virtualKeys.count).contains(count) else{throw Issue("Слишком много сочетаний.")}
        if handler == nil {
            var types=[EventTypeSpec(eventClass:OSType(kEventClassKeyboard),eventKind:UInt32(kEventHotKeyPressed)),
                       EventTypeSpec(eventClass:OSType(kEventClassKeyboard),eventKind:UInt32(kEventHotKeyReleased))]
            let result=InstallEventHandler(GetApplicationEventTarget(),{_,event,ptr in
                guard let event,let ptr else{return OSStatus(eventNotHandledErr)}
                var hot=EventHotKeyID()
                let result=GetEventParameter(event,EventParamName(kEventParamDirectObject),EventParamType(typeEventHotKeyID),
                    nil,MemoryLayout<EventHotKeyID>.size,nil,&hot)
                guard result==noErr,hot.signature==ScoutRuntime.signature, hot.id>0 else{return OSStatus(eventNotHandledErr)}
                let obj=Unmanaged<ScoutRuntime>.fromOpaque(ptr).takeUnretainedValue()
                obj.fire(Int(hot.id)-1,pressed:GetEventKind(event)==UInt32(kEventHotKeyPressed))
                return noErr
            },2,&types,Unmanaged.passUnretained(self).toOpaque(),&handler)
            guard result==noErr else{throw Issue("Не удалось включить сочетания Scout.")}
        }
        if refs.count==count {return}
        unregister()
        for i in 0..<count {
            let hot=EventHotKeyID(signature:Self.signature,id:UInt32(i+1))
            var ref:EventHotKeyRef?
            let result=RegisterEventHotKey(UInt32(Self.virtualKeys[i]),0,hot,GetApplicationEventTarget(),0,&ref)
            guard result==noErr, let ref else {
                unregister()
                throw Issue("F\(13+i) занята другой программой. Сочетания Scout приостановлены.")
            }
            refs.append(ref)
        }
    }
    private func unregister(){
        for ref in refs {UnregisterEventHotKey(ref)}
        refs.removeAll()
        held.removeAll()
    }
    private func fire(_ slot:Int,pressed:Bool){
        guard pressed else {held.remove(slot);return}
        guard let tuning, let pid, tuning.slotKeys.indices.contains(slot),
              let program=tuning.programs[tuning.slotKeys[slot]],held.insert(slot).inserted,
              KDSoleScout(), Hardware().row(.keyboard)?["mapping"] as? [String:Int] == tuning.runtimeMap else{return}
        player.play(program,pid:pid)
    }
    func pause(){player.cancel();pid=nil;held.removeAll()}
    func refresh(_ settings:Tuning, pid target:pid_t?, trusted:Bool) throws {
        guard !settings.programs.isEmpty else{pause();unregister();tuning=nil;return}
        tuning=settings
        let single=KDSoleScout()
        guard let target,trusted,single,!IsSecureEventInputEnabled() else {
            pause();unregister()
            try Driver.routeKeys(settings,active:false)
            if !single && Hardware().connected(.keyboard) {throw Issue("Подключи только одну внешнюю клавиатуру для макросов.")}
            return
        }
        do {
            try register(settings.programs.count)
            try Driver.routeKeys(settings,active:true)
            pid=target
        } catch {
            pause();unregister()
            try? Driver.routeKeys(settings,active:false)
            throw error
        }
    }
    func stop() {
        pause();unregister()
        if let tuning {try? Driver.routeKeys(tuning,active:false)}
        tuning=nil
    }
    deinit {stop(); if let handler {RemoveEventHandler(handler)}}
}
