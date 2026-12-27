import Foundation

// USB HID keyboard page. Fn is handled inside the keyboard and has no usage.
struct ScoutKey: Identifiable, Hashable {
    let id: Int
    let label: String
    let ru: String
    let width: Double
    init(_ usage:Int, _ label:String, _ ru:String = "", _ width:Double = 1) {
        id=usage; self.label=label; self.ru=ru; self.width=width
    }
    var name:String {
        switch id {
        case 224:return "Левый Ctrl"
        case 228:return "Правый Ctrl"
        case 225:return "Левый Shift"
        case 229:return "Правый Shift"
        case 226:return "Левый Alt"
        case 230:return "Правый Alt"
        case 231:return "Правый Win"
        case 44:return "Пробел"
        case 57:return "Caps Lock"
        case 42:return "Backspace"
        case 76:return "Delete"
        case 75:return "Page Up"
        case 78:return "Page Down"
        default:return ru.isEmpty ? label : label + " / " + ru
        }
    }
    var target:String { (224...231).contains(id) ? keyName(id) : name }
    var isBlue:Bool {id==41 || id==40}
    var light:Bool {[42,43,57,76,75,78,53,225,229,226,230,224,228,227,0].contains(id)}
    static func letters(_ latin:String,_ russian:String)->[ScoutKey] {
        zip(latin.utf8,russian).map { ScoutKey(Int($0)-65+4,String(UnicodeScalar($0)),String($1)) }
    }
    static let rows:[[ScoutKey]] = [
        [ScoutKey(41,"Esc")] + (0..<10).map{ScoutKey(30+$0,String(($0+1)%10))}
           + [ScoutKey(45,"−"),ScoutKey(46,"="),ScoutKey(42,"⌫","",2),ScoutKey(53,"`","Ё")],
        [ScoutKey(43,"Tab","",1.5)] + letters("QWERTYUIOP","ЙЦУКЕНГШЩЗ") +
           [ScoutKey(47,"[","Х"),ScoutKey(48,"]","Ъ"),ScoutKey(49,"\\","",1.5),ScoutKey(76,"Del")],
        [ScoutKey(57,"Caps","",1.75)] + letters("ASDFGHJKL","ФЫВАПРОЛД") +
           [ScoutKey(51,";","Ж"),ScoutKey(52,"'","Э"),ScoutKey(40,"Enter","",2.25),ScoutKey(75,"PgUp")],
        [ScoutKey(225,"Shift","",2.25)] + letters("ZXCVBNM","ЯЧСМИТЬ") +
           [ScoutKey(54,",","Б"),ScoutKey(55,".","Ю"),ScoutKey(56,"/"),ScoutKey(229,"Shift","",1.75),ScoutKey(82,"↑"),ScoutKey(78,"PgDn")],
        [ScoutKey(224,"Ctrl","",1.25),ScoutKey(227,"Win","",1.25),ScoutKey(226,"Alt","",1.25),
         ScoutKey(44,"","",6.25),ScoutKey(230,"Alt"),ScoutKey(0,"Fn"),ScoutKey(228,"Ctrl"),
         ScoutKey(80,"←"),ScoutKey(81,"↓"),ScoutKey(79,"→")]
    ]
    static let functions=(1...12).map {ScoutKey(57+$0,"F\($0)")}
    static let extra=[ScoutKey(74,"Home"),ScoutKey(77,"End"),ScoutKey(231,"Win")]
    static let all = rows.flatMap{$0}.filter{$0.id != 0} + functions + extra
    static let byCode = Dictionary(uniqueKeysWithValues:all.map{($0.id,$0)})
    static let sources = Set(all.map{String($0.id)})
    static let targets = Set(all.map(\.id)).union(MediaKey.allCases.map(\.usage))
    static func targetName(_ n:Int) -> String {
        MediaKey.find(n)?.title ?? byCode[n]?.target ?? keyName(n)
    }
}

enum MediaKey:Int, CaseIterable, Identifiable {
    case previous=0xB6, play=0xCD, next=0xB5, quieter=0xEA, mute=0xE2, louder=0xE9
    var id:Int {rawValue}
    // Encoded as full consumer-page usage to keep pre-1.3 keyboard codes intact.
    var usage:Int {0xC00000000 + rawValue}
    static func find(_ n:Int)->Self? {allCases.first{$0.usage==n}}
    var title:String {
        switch self {
        case .previous:return "Предыдущий трек"
        case .play:return "Пуск / пауза"
        case .next:return "Следующий трек"
        case .quieter:return "Тише"
        case .mute:return "Вкл. / выкл. звук"
        case .louder:return "Громче"
        }
    }
    var icon:String {
        switch self {
        case .previous:return "backward.end.fill"
        case .play:return "playpause.fill"
        case .next:return "forward.end.fill"
        case .quieter:return "speaker.wave.1.fill"
        case .mute:return "speaker.slash.fill"
        case .louder:return "speaker.wave.3.fill"
        }
    }
}
struct KeyStep: Codable, Equatable {
    var chord:MouseShortcut
    var pause:Int = 150 // ms before the next step
    var valid:Bool {chord.valid && (50...2000).contains(pause)}
}
struct KeyProgram: Codable, Equatable {
    var name:String = ""
    var steps:[KeyStep]
    static let maxSteps=12
    static let maxPrograms=8
    var valid:Bool {
        !steps.isEmpty && steps.count <= Self.maxSteps && name.count <= 32 &&
        steps.allSatisfy(\.valid) && (steps.count>1 || !steps[0].chord.mods.isEmpty)
    }
    var title:String {
        if steps.count==1 {return steps[0].chord.title}
        let unit = (2...4).contains(steps.count) ? "шага":"шагов"
        return name.isEmpty ? "Макрос · \(steps.count) \(unit)" : name
    }
    var preview:String {steps.map{$0.chord.title}.joined(separator:"  →  ")}
}
extension Tuning {
    var programs:[String:KeyProgram] {
        get {keyPrograms ?? [:]}
        set {keyPrograms = newValue.isEmpty ? nil : newValue}
    }
    var keysValid:Bool {
        programs.count <= KeyProgram.maxPrograms &&
        programs.allSatisfy {ScoutKey.sources.contains($0.key) && mapping[$0.key] == nil && $0.value.valid} &&
        mapping.allSatisfy {ScoutKey.sources.contains($0.key) && ScoutKey.targets.contains($0.value)}
    }
    var slotKeys:[String] {programs.keys.sorted{(Int($0) ?? 0)<(Int($1) ?? 0)}}
    var runtimeMap:[String:Int] {
        var result=mapping
        for (i,key) in slotKeys.enumerated() {result[key]=104+i} // F13...F20
        return result
    }
    func action(_ key:ScoutKey) -> String? {
        let code=String(key.id)
        return programs[code]?.title ?? mapping[code].map{ScoutKey.targetName($0)}
    }
    mutating func assign(_ key:ScoutKey, to target:Int?=nil, program:KeyProgram?=nil) {
        guard key.id != 0 else{return}
        let source=String(key.id)
        mapping[source]=(program == nil && target != key.id) ? target:nil
        programs[source]=program
    }
    mutating func macModifiers(){
        for (source,target) in macSwap {
            mapping[source]=target
            programs[source]=nil
        }
    }
}
