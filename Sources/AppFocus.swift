import AppKit
import ApplicationServices

final class AppFocus {
    private let desk: Desk
    private var tokens=[NSObjectProtocol]()
    private var pending:DispatchWorkItem?
    private let effect=MouseEffect()
    private let keys=ScoutRuntime()
    func shutdown(){pending?.cancel();deviceRefresh?.invalidate();keys.stop();effect.stop()}
    private var deviceRefresh:Timer?
    init(_ desk:Desk) {self.desk=desk}
    func start() {
        let center=NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didActivateApplicationNotification,NSWorkspace.didWakeNotification,NSWorkspace.sessionDidBecomeActiveNotification] {
            tokens.append(center.addObserver(forName:name,object:nil,queue:.main){[weak self] _ in self?.queue()})
        }
        desk.onRulesChanged={ [weak self] in self?.queue() }
        queue()
    }
    deinit {
        for t in tokens {NSWorkspace.shared.notificationCenter.removeObserver(t)}
        pending?.cancel()
        deviceRefresh?.invalidate()
        effect.stop()
    }
    func queue() {
        keys.pause()
        pending?.cancel()
        effect.stop()
        deviceRefresh?.invalidate()
        let next=DispatchWorkItem{[weak self] in self?.activate()}
        pending=next
        DispatchQueue.main.asyncAfter(deadline:.now()+0.20,execute:next)
    }
    func activate() {
        guard let app=NSWorkspace.shared.frontmostApplication,app.activationPolicy == .regular,
              let id=app.bundleIdentifier else {keys.stop();return}
        let own = id=="local.keyron.desk"
        if !own {desk.handleFocus(id)}
        let plan=MousePlan(desk.library.active.tuning.mouse,desk.rules.effect(for:id))
        update(plan,id)
        guard plan.enabled || own || !desk.library.active.tuning.programs.isEmpty else{return}
        deviceRefresh=Timer.scheduledTimer(withTimeInterval:2.0,repeats:true){[weak self] _ in self?.update(plan,id)}
    }
    private func update(_ plan:MousePlan,_ id:String) {
        let trusted=AXIsProcessTrusted(),sole=KDSoleMouse()
        let front=NSWorkspace.shared.frontmostApplication
        let target:pid_t? = id != "local.keyron.desk" && front?.bundleIdentifier==id && (desk.autoProblem==nil || desk.autoProblem=="macOS не разрешила дополнительные действия мыши.") ? front?.processIdentifier:nil
        do {
            try keys.refresh(desk.library.active.tuning,pid:target,trusted:trusted)
            if desk.keyProblem != nil {desk.keyProblem=nil}
        } catch {
            if desk.keyProblem != error.localizedDescription {desk.keyProblem=error.localizedDescription}
        }
        if desk.mouseAccess != trusted {desk.mouseAccess=trusted}
        if desk.soleMouse != sole {desk.soleMouse=sole}
        let defaults=UserDefaults.standard
        if defaults.object(forKey:"MouseFeaturesPermitted") == nil || defaults.bool(forKey:"MouseFeaturesPermitted") != trusted {
            defaults.set(trusted, forKey:"MouseFeaturesPermitted")
        }
        guard NSWorkspace.shared.frontmostApplication?.bundleIdentifier==id, trusted, id != "local.keyron.desk",plan.enabled else{effect.stop();return}
        var next=plan
        if !sole {
            // With an absent or ambiguous mouse, only explicit trackpad gestures are eligible.
            var pad=MouseOptions()
            pad.padDirection=plan.settings.padDirection
            next=MousePlan(pad)
        }
        if effect.running && effect.plan != next {effect.stop()}
        if !next.enabled {effect.stop();return}
        if !effect.running {
            if !effect.start(next,id) {desk.autoProblem="macOS не разрешила дополнительные действия мыши."}
            else if desk.autoProblem=="macOS не разрешила дополнительные действия мыши." {desk.autoProblem=nil}
        }
    }
}

// Only mouse buttons and scroll events. No keyboard event tap, no input log.
final class MouseEffect {
    private var port:CFMachPort?
    private var source:CFRunLoopSource?
    private(set) var plan=MousePlan(MouseOptions())
    private var target=""
    private var timer:Timer?
    private var queue=SmoothQueue()
    private var consumed=Set<Int64>()
    static let tag:Int64=0x4b524e414445534b
    var running:Bool {port != nil}
    var deliver:(CGEvent)->Void={event in event.post(tap:.cgSessionEventTap)}
    var inFocus:(String)->Bool={ NSWorkspace.shared.frontmostApplication?.bundleIdentifier==$0 }
    func prepare(_ settings:MousePlan,_ bundle:String) {
        stop()
        plan=settings
        target=bundle
    }
    func start(_ settings:MousePlan,_ bundle:String)->Bool {
        prepare(settings,bundle)
        var kinds=[CGEventType]()
        if plan.wheel {kinds.append(.scrollWheel)}
        if plan.buttons {kinds += [.otherMouseDown,.otherMouseUp,.otherMouseDragged]}
        guard !kinds.isEmpty else{return false}
        let mask:CGEventMask=kinds.reduce(0){$0 | (CGEventMask(1)<<$1.rawValue)}
        guard let tap=CGEvent.tapCreate(tap:.cgSessionEventTap,place:.headInsertEventTap,options:.defaultTap,eventsOfInterest:mask,callback:{ _,type,event,ptr in
            guard let ptr else{return Unmanaged.passUnretained(event)}
            let owner=Unmanaged<MouseEffect>.fromOpaque(ptr).takeUnretainedValue()
            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                owner.cancelScroll()
                owner.consumed.removeAll()
                if let p=owner.port {CGEvent.tapEnable(tap:p,enable:true)}
                return Unmanaged.passUnretained(event)
            }
            return owner.consume(type,event) ? nil : Unmanaged.passUnretained(event)
        },userInfo:Unmanaged.passUnretained(self).toOpaque()) else{return false}
        guard let src=CFMachPortCreateRunLoopSource(kCFAllocatorDefault,tap,0) else {CFMachPortInvalidate(tap);return false}
        port=tap;source=src
        CFRunLoopAddSource(CFRunLoopGetMain(),src,.commonModes)
        CGEvent.tapEnable(tap:tap,enable:true)
        return true
    }
    private func cancelScroll() {
        timer?.invalidate();timer=nil;queue=SmoothQueue()
    }
    func stop() {
        cancelScroll();consumed.removeAll()
        if let source {CFRunLoopRemoveSource(CFRunLoopGetMain(),source,.commonModes)}
        if let port {CFMachPortInvalidate(port)}
        port=nil;source=nil
    }
    private func perform(_ binding:MouseBinding)->Bool {
        if binding.action == .disable {return true}
        guard let combo=binding.key,combo.valid,
              let down=CGEvent(keyboardEventSource:nil,virtualKey:CGKeyCode(combo.code),keyDown:true),
              let up=CGEvent(keyboardEventSource:nil,virtualKey:CGKeyCode(combo.code),keyDown:false) else{return false}
        for e in [down,up] {
            e.flags=combo.flags
            e.setIntegerValueField(.eventSourceUserData,value:Self.tag)
            deliver(e)
        }
        return true
    }
    static let mods:CGEventFlags=[.maskShift,.maskControl,.maskAlternate,.maskCommand]
    static func input(_ event:CGEvent)->WheelInput {
        let points=event.getIntegerValueField(.scrollWheelEventPointDeltaAxis1)
        let amount=points != 0 ? Double(points) : Double(event.getIntegerValueField(.scrollWheelEventDeltaAxis1))*12
        let horizontal=event.getIntegerValueField(.scrollWheelEventDeltaAxis2) != 0 || event.getIntegerValueField(.scrollWheelEventPointDeltaAxis2) != 0
        let gesture=event.getIntegerValueField(.scrollWheelEventScrollPhase) != 0 || event.getIntegerValueField(.scrollWheelEventMomentumPhase) != 0
        let inverted=NSEvent(cgEvent:event)?.isDirectionInvertedFromDevice ?? UserDefaults.standard.bool(forKey:"com.apple.swipescrolldirection")
        return WheelInput(continuous:event.getIntegerValueField(.scrollWheelEventIsContinuous) != 0,gesture:gesture,inverted:inverted,modified:!event.flags.intersection(mods).isEmpty,vertical:amount,horizontal:horizontal)
    }
    func consume(_ type:CGEventType,_ event:CGEvent)->Bool {
        guard event.getIntegerValueField(.eventSourceUserData) != Self.tag,inFocus(target) else{return false}
        if type != .scrollWheel {
            let b=event.getIntegerValueField(.mouseEventButtonNumber)
            guard let trigger=MouseTrigger.button(b) else{return false}
            if type == .otherMouseUp {return consumed.remove(b) != nil}
            if type == .otherMouseDragged {return consumed.contains(b)}
            guard type == .otherMouseDown,event.flags.intersection(Self.mods).isEmpty else{return false}
            guard perform(plan.action(trigger)) else{return false}
            consumed.insert(b)
            return true
        }
        let input=Self.input(event)
        if input.continuous || input.modified || input.gesture {cancelScroll()}
        switch input.resolve(plan) {
        case .pass: return false
        case .flip:
            let line=event.getIntegerValueField(.scrollWheelEventDeltaAxis1)
            let points=event.getIntegerValueField(.scrollWheelEventPointDeltaAxis1)
            let fixed=event.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1)
            event.setIntegerValueField(.scrollWheelEventDeltaAxis1,value:0 &- line)
            event.setIntegerValueField(.scrollWheelEventPointDeltaAxis1,value:0 &- points)
            event.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1,value:-fixed)
            return false
        case let .perform(binding):
            cancelScroll()
            return perform(binding)
        case let .smooth(amount):
            queue.add(amount)
            if timer==nil {
                let t=Timer(timeInterval:1.0/90,repeats:true){ [weak self] _ in self?.tick() }
                RunLoop.main.add(t,forMode:.common);timer=t
            }
            return true
        }
    }
    func tick() {
        guard queue.pending != 0,inFocus(target),CGEventSource.flagsState(.combinedSessionState).intersection(Self.mods).isEmpty else{
            cancelScroll();return
        }
        let delta=queue.next(plan.settings.amount)
        guard let e=CGEvent(scrollWheelEvent2Source:nil,units:.pixel,wheelCount:1,wheel1:delta,wheel2:0,wheel3:0) else{return}
        e.setIntegerValueField(.eventSourceUserData,value:Self.tag)
        deliver(e)
        if queue.pending==0 {cancelScroll()}
    }
}
