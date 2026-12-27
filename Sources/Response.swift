import AppKit
import Combine

// Only logical keycodes delivered to our own, focused overview window.
// No characters, event histories, event taps or global event monitors.
enum LocalControl:Hashable {
    case key(Int), button(Int), wheel
    static let keyboard:[Int:Int] = {
        var codes=[36:40,48:43,49:44,51:42,53:41,117:76,116:75,121:78,57:57,
                   56:225,60:229,59:224,62:228,58:226,61:230,55:227,54:231,63:0]
        for (code,title) in MouseShortcut.keys {
            if let key=ScoutKey.rows.joined().first(where:{$0.label==title}) {codes[code]=key.id}
        }
        return codes
    }()
    static func key(_ virtual:Int,tuning:Tuning)->Self? {
        guard var id=keyboard[virtual] else{return nil}
        // Recover the physical cap for a simple, reversible Alt/Win pair.
        if (226...227).contains(id) || (230...231).contains(id) {
            let other=id ^ 1
            if tuning.mapping[String(other)]==id && tuning.mapping[String(id)]==other { id=other }
        }
        return .key(id)
    }
}

final class LiveResponse {
    let events=PassthroughSubject<(LocalControl,Bool,Int),Never>()
    private var held=Set<LocalControl>()
    private var releasing=[LocalControl:DispatchWorkItem]()
    private var started=[LocalControl:TimeInterval]()
    private var resetTimer:DispatchWorkItem?
    private var modifiers=Set<Int>()
    func send(_ c:LocalControl,down:Bool,step:Int=0) {
        releasing.removeValue(forKey:c)?.cancel()
        if down {
            if held.insert(c).inserted || step != 0 { events.send((c,true,step)) }
            started[c]=ProcessInfo.processInfo.systemUptime
            // Clear a missed release even if the device disconnects.
            resetTimer?.cancel()
            let t=DispatchWorkItem{[weak self] in self?.clear()}
            resetTimer=t
            DispatchQueue.main.asyncAfter(deadline:.now()+12,execute:t)
        } else if held.contains(c) {
            let wait=max(0,0.16 - (ProcessInfo.processInfo.systemUptime-(started[c] ?? 0)))
            let t=DispatchWorkItem{[weak self] in
                guard let self, self.held.remove(c) != nil else{return}
                self.started[c]=nil; self.releasing[c]=nil
                self.events.send((c,false,0))
            }
            releasing[c]=t
            DispatchQueue.main.asyncAfter(deadline:.now()+wait,execute:t)
        }
    }
    func clear() {
        resetTimer?.cancel();resetTimer=nil
        for work in releasing.values {work.cancel()}
        releasing.removeAll();started.removeAll();modifiers.removeAll()
        let current=held;held.removeAll()
        for control in current {events.send((control,false,0))}
    }
    func receive(_ e:NSEvent,tuning:Tuning) {
        switch e.type {
        case .keyDown,.keyUp,.flagsChanged:
            let code=Int(e.keyCode)
            guard let c=LocalControl.key(code,tuning:tuning) else{return}
            if e.type == .flagsChanged {
                if code==57 {send(c,down:true);send(c,down:false);return}
                let down=modifiers.insert(code).inserted
                if !down {modifiers.remove(code)}
                send(c,down:down)
            } else if !e.isARepeat {send(c,down:e.type == .keyDown)}
        case .leftMouseDown,.rightMouseDown,.otherMouseDown,.leftMouseUp,.rightMouseUp,.otherMouseUp:
            guard e.buttonNumber<=4 else{return}
            send(.button(e.buttonNumber),down:[NSEvent.EventType.leftMouseDown,.rightMouseDown,.otherMouseDown].contains(e.type))
        case .scrollWheel:
            guard !e.hasPreciseScrollingDeltas,e.scrollingDeltaY != 0 else{return}
            send(.wheel,down:true,step:(e.scrollingDeltaY>0) != e.isDirectionInvertedFromDevice ? 1:-1)
            send(.wheel,down:false)
        default: break
        }
    }
}
#if !DESK_TEST && !GEOMETRY_TEST
final class DeskWindow:NSWindow {
    weak var ownerDesk:Desk?
    override func sendEvent(_ event:NSEvent) {
        if let desk=ownerDesk,desk.showHome,desk.liveEnabled,
           isKeyWindow,isVisible,NSApp.isActive,attachedSheet==nil,
           desk.overlay==nil,desk.error==nil,!desk.mouseEditorOpen,!(firstResponder is NSTextView) {
            desk.live.receive(event,tuning:desk.library.active.tuning)
        }
        super.sendEvent(event)
    }
    override func keyDown(with event:NSEvent) {
        // Leave shortcuts and navigation to AppKit. A plain test key should not beep.
        if let desk=ownerDesk,desk.showHome,desk.liveEnabled,desk.overlay==nil,
           event.modifierFlags.intersection([.command,.control]).isEmpty,
           !(firstResponder is NSTextView),event.keyCode != 48 {return}
        super.keyDown(with:event)
    }
    override func resignKey() {
        ownerDesk?.live.clear()
        super.resignKey()
    }
}
#endif
