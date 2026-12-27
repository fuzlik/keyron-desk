import Foundation
import CoreGraphics

enum MousePage:String,CaseIterable {case pointer="Указатель",scroll="Прокрутка",buttons="Кнопки"}

enum MouseTrigger:String,Codable,CaseIterable,Identifiable {
    case back,forward,middle,wheelUp,wheelDown
    var id:String { rawValue }
    var title:String {
        switch self {
        case .back:return "Задняя боковая"
        case .forward:return "Передняя боковая"
        case .middle:return "Нажатие на колесо"
        case .wheelUp:return "Колесо вверх"
        case .wheelDown:return "Колесо вниз"
        }
    }
    var symbol:String {
        switch self {
        case .back:return "chevron.backward.circle"
        case .forward:return "chevron.forward.circle"
        case .middle:return "circle.inset.filled"
        case .wheelUp:return "arrow.up"
        case .wheelDown:return "arrow.down"
        }
    }
    var wheel:Bool {self == .wheelUp || self == .wheelDown}
    static func button(_ number:Int64)->Self? {
        switch number {case 2:return .middle; case 3:return .back; case 4:return .forward; default:return nil}
    }
}
enum MouseAction:String,Codable,CaseIterable {
    case inherit,standard,disable,back,forward,prevTab,nextTab,newTab,copy,paste,undo,redo,zoomIn,zoomOut,actualSize,top,bottom,pageUp,pageDown,custom
    var title:String {
        switch self {
        case .inherit:return "По правилу приложения"
        case .standard:return "Как в macOS"
        case .disable:return "Без действия"
        case .back:return "Назад"
        case .forward:return "Вперёд"
        case .prevTab:return "Предыдущая вкладка"
        case .nextTab:return "Следующая вкладка"
        case .newTab:return "Новая вкладка"
        case .copy:return "Скопировать"
        case .paste:return "Вставить"
        case .undo:return "Отменить"
        case .redo:return "Повторить"
        case .zoomIn:return "Увеличить масштаб"
        case .zoomOut:return "Уменьшить масштаб"
        case .actualSize:return "Масштаб 100 %"
        case .top:return "В начало"
        case .bottom:return "В конец"
        case .pageUp:return "Страница вверх"
        case .pageDown:return "Страница вниз"
        case .custom:return "Своё сочетание…"
        }
    }
    var stroke:MouseShortcut? {
        switch self {
        case .back:return MouseShortcut(33)
        case .forward:return MouseShortcut(30)
        case .prevTab:return MouseShortcut(48,[.control,.shift])
        case .nextTab:return MouseShortcut(48,[.control])
        case .newTab:return MouseShortcut(17)
        case .copy:return MouseShortcut(8)
        case .paste:return MouseShortcut(9)
        case .undo:return MouseShortcut(6)
        case .redo:return MouseShortcut(6,[.shift,.command])
        case .zoomIn:return MouseShortcut(24)
        case .zoomOut:return MouseShortcut(27)
        case .actualSize:return MouseShortcut(29)
        case .top:return MouseShortcut(126)
        case .bottom:return MouseShortcut(125)
        case .pageUp:return MouseShortcut(116,[])
        case .pageDown:return MouseShortcut(121,[])
        default:return nil
        }
    }
}
enum ShortcutMod:String,Codable,CaseIterable {
    case control,option,shift,command
    var glyph:String {
        switch self {case .control:return "⌃";case .option:return "⌥";case .shift:return "⇧";case .command:return "⌘"}
    }
    var titles:String {
        switch self {case .control:return "Control";case .option:return "Option";case .shift:return "Shift";case .command:return "Command"}
    }
    var flag:CGEventFlags {
        switch self {case .control:return .maskControl;case .option:return .maskAlternate;case .shift:return .maskShift;case .command:return .maskCommand}
    }
}
struct MouseShortcut:Codable,Equatable {
    var code:Int
    var mods:Set<ShortcutMod>
    init(_ key:Int=8,_ modifiers:Set<ShortcutMod>=[.command]) {code=key;mods=modifiers}
    static let keys:[(Int,String)]=[
        (0,"A"),(11,"B"),(8,"C"),(2,"D"),(14,"E"),(3,"F"),(5,"G"),(4,"H"),(34,"I"),(38,"J"),(40,"K"),(37,"L"),(46,"M"),
        (45,"N"),(31,"O"),(35,"P"),(12,"Q"),(15,"R"),(1,"S"),(17,"T"),(32,"U"),(9,"V"),(13,"W"),(7,"X"),(16,"Y"),(6,"Z"),
        (29,"0"),(18,"1"),(19,"2"),(20,"3"),(21,"4"),(23,"5"),(22,"6"),(26,"7"),(28,"8"),(25,"9"),
        (27,"−"),(24,"="),(33,"["),(30,"]"),(43,","),(47,"."),(44,"/"),(50,"`"),(41,";"),(39,"'"),(42,"\\"),
        (48,"Tab"),(49,"Пробел"),(53,"Esc"),(36,"Return"),(51,"⌫"),(117,"⌦"),(115,"Home"),(119,"End"),(116,"Page Up"),(121,"Page Down"),
        (123,"←"),(124,"→"),(125,"↓"),(126,"↑"),
        (122,"F1"),(120,"F2"),(99,"F3"),(118,"F4"),(96,"F5"),(97,"F6"),(98,"F7"),(100,"F8"),(101,"F9"),(109,"F10"),(103,"F11"),(111,"F12")]
    var title:String {ShortcutMod.allCases.filter{mods.contains($0)}.map(\.glyph).joined() + (Self.keys.first{$0.0==code}?.1 ?? "?")}
    var flags:CGEventFlags {mods.reduce(CGEventFlags()){ $0.union($1.flag) }}
    var valid:Bool {Self.keys.contains{$0.0==code}}
}
struct MouseBinding:Codable,Equatable {
    var action:MouseAction
    var shortcut:MouseShortcut?
    init(_ a:MouseAction,shortcut:MouseShortcut?=nil){action=a;self.shortcut=shortcut}
    var key:MouseShortcut? {action == .custom ? shortcut:action.stroke}
    var title:String {action == .custom ? (shortcut?.title ?? action.title):action.title}
    var valid:Bool {action == .custom ? shortcut?.valid == true:shortcut==nil}
}
enum WheelDirection:String,Codable,CaseIterable {
    case system,traditional,natural
    var title:String {
        switch self {case .system:return "Системное";case .traditional:return "Обычное";case .natural:return "Естественное"}
    }
    func invert(_ currentlyInverted:Bool) -> Bool {self != .system && (self == .natural) != currentlyInverted}
}
enum SmoothMode:String,Codable,CaseIterable {
    case inherit,on,off
    var title:String {switch self {case .inherit:return "По правилу";case .on:return "Вкл.";case .off:return "Выкл."}}
}
enum SmoothAmount:String,Codable,CaseIterable {
    case quick,balanced,soft
    var title:String {switch self{case .quick:return "Быстро";case .balanced:return "Умеренно";case .soft:return "Мягко"}}
    var factor:Double {switch self {case .quick:return 0.42;case .balanced:return 0.26;case .soft:return 0.17}}
}
struct MouseOptions:Codable,Equatable {
    var acceleration=true
    var smooth=SmoothMode.inherit
    var amount=SmoothAmount.balanced
    var wheelDirection=WheelDirection.system
    var padDirection=WheelDirection.system
    var bindings=[String:MouseBinding]()
    var valid:Bool {bindings.allSatisfy{MouseTrigger(rawValue:$0.key) != nil && $0.value.valid}}
    mutating func set(_ target:MouseTrigger, _ binding:MouseBinding){
        if binding.action == .inherit {bindings.removeValue(forKey:target.rawValue)}
        else {bindings[target.rawValue]=binding}
    }
    func binding(_ target:MouseTrigger)->MouseBinding {
        bindings[target.rawValue] ?? MouseBinding(.inherit)
    }
    var needsEvents:Bool {
        wheelDirection != .system || padDirection != .system || smooth == .on ||
        bindings.values.contains{$0.action != .inherit && $0.action != .standard}
    }
}
struct MousePlan:Equatable {
    let settings:MouseOptions
    let effect:AppEffect
    init(_ settings:MouseOptions,_ effect:AppEffect = .none){self.settings=settings;self.effect=effect}
    var smoothed:Bool {settings.smooth == .on || (settings.smooth == .inherit && effect == .smooth)}
    func action(_ t:MouseTrigger)->MouseBinding {
        let v=settings.binding(t)
        if v.action != .inherit {return v}
        if effect == .browser {
            if t == .back {return MouseBinding(.back)}
            if t == .forward {return MouseBinding(.forward)}
        }
        return MouseBinding(.standard)
    }
    var buttons:Bool { [MouseTrigger.middle,.back,.forward].contains{action($0).action != .standard} }
    var wheel:Bool {
        smoothed || settings.wheelDirection != .system || settings.padDirection != .system ||
        action(.wheelUp).action != .standard || action(.wheelDown).action != .standard
    }
    var enabled:Bool {buttons || wheel}
}
struct WheelInput {
    let continuous:Bool
    let gesture:Bool
    let inverted:Bool
    let modified:Bool
    let vertical:Double
    let horizontal:Bool
    var physicalUp:Bool {inverted ? vertical<0 : vertical>0}
    enum Decision:Equatable {case pass,flip,smooth(Double),perform(MouseBinding)}
    func resolve(_ plan:MousePlan)->Decision {
        guard vertical != 0 else{return .pass}
        // Gesture and momentum events never trigger physical wheel shortcuts.
        if continuous || gesture {
            guard gesture && continuous else{return .pass}
            return plan.settings.padDirection.invert(inverted) ? .flip:.pass
        }
        let flip=plan.settings.wheelDirection.invert(inverted)
        if !modified && !horizontal {
            let action=plan.action(physicalUp ? .wheelUp:.wheelDown)
            if action.action != .standard {return .perform(action)}
            if plan.smoothed {return .smooth(flip ? -vertical:vertical)}
        }
        return flip ? .flip:.pass
    }
}
struct SmoothQueue {
    private(set) var pending:Int=0
    mutating func add(_ delta:Double) {
        guard delta.isFinite && delta != 0 else{return}
        if Double(pending)*delta<0 {pending=0}
        pending=max(-4096,min(4096,pending+Int(min(4096,max(-4096,delta)).rounded())))
    }
    mutating func next(_ amount:SmoothAmount)->Int32 {
        if pending==0 {return 0}
        let step=(pending<0 ? -1:1)*max(1,Int((Double(abs(pending))*amount.factor).rounded()))
        pending-=step
        return Int32(step)
    }
}
