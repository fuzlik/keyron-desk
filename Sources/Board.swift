import SwiftUI

enum BoardPage:String,CaseIterable {
    case board="Раскладка", assigned="Назначения", repeatKey="Повтор"
    var icon:String {
        switch self {case .board:return "keyboard";case .assigned:return "list.bullet";case .repeatKey:return "repeat"}
    }
}

private struct CapPress:ButtonStyle {
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    func makeBody(configuration:Configuration)->some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.965:1)
            .offset(y:configuration.isPressed && !reduceMotion ? 2:0)
            .animation(reduceMotion ? nil:.easeOut(duration:0.09),value:configuration.isPressed)
    }
}
struct KeyCap:View {
    let key:ScoutKey
    let selected:Bool
    let changed:Bool
    var small=false
    @State private var over=false
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    private var lit:Bool {selected || over}
    private var top:Color {
        if key.isBlue {return DeskAccent.current.highlight}
        return key.light ? Color(0x969da8):Color(0x606672)
    }
    private var bottom:Color {
        if key.isBlue {return DeskAccent.current.solid}
        return key.light ? Color(0x717887):Color(0x454954)
    }
    private var size:CGFloat {
        if key.id==42 || (79...82).contains(key.id){return 16}
        return key.label.count > 2 ? (key.width>1.3 ? 11.5:10) : 13
    }
    var body:some View {
        let shape=RoundedRectangle(cornerRadius:small ? 6:8,style:.continuous)
        ZStack {
            shape.fill(LinearGradient(colors:[top,bottom,key.isBlue ? Color(0x172b87):Color(0x252a32)],startPoint:.topLeading,endPoint:.bottomTrailing))
            shape.strokeBorder(.black.opacity(0.35),lineWidth:1)
            ZStack {
                shape.fill(LinearGradient(colors:[top,bottom,top.opacity(0.88)],startPoint:.top,endPoint:.bottom))
                shape.fill(LinearGradient(colors:[.white.opacity(0.12),.clear,.black.opacity(0.04),.clear,.white.opacity(0.09)],startPoint:.leading,endPoint:.trailing))
                shape.fill(DeskAccent.current.solid.opacity(selected ? 0.76:over ? 0.25:0))
                shape.fill(LinearGradient(colors:[.white.opacity(over ? 0.18:0.03),.clear],startPoint:.topLeading,endPoint:.bottomTrailing))
                shape.strokeBorder(.white.opacity(key.isBlue ? 0.32:0.22),lineWidth:0.8)
                if key.id==44 {
                    Capsule().fill(.white.opacity(0.35)).frame(width:40,height:2)
                } else if key.ru.isEmpty {
                    Text(key.label).font(.system(size:small ? 11:size,weight:.medium,design:.rounded))
                       .lineLimit(1).minimumScaleFactor(0.75).padding(.horizontal,2)
                } else {
                    Text(key.label).font(.system(size:13,weight:.semibold,design:.rounded)).offset(x:-5,y:-4)
                    Text(key.ru).font(.system(size:10,weight:.medium)).opacity(0.82).offset(x:6,y:6)
                }
                if changed {
                    Circle().fill(Color(0x86ffe2)).frame(width:4.5,height:4.5)
                        .shadow(color:Color(0x6fffdb).opacity(0.85),radius:3)
                        .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topTrailing).padding(4)
                }
                if key.id==9 || key.id==13 {
                    Capsule().fill(.white.opacity(0.34)).frame(width:7,height:1.2)
                        .frame(maxHeight:.infinity,alignment:.bottom).padding(.bottom,3)
                }
                shape.strokeBorder(selected ? DeskAccent.current.reflection:over ? DeskAccent.current.highlight:Color.clear,lineWidth:selected ? 2:1.6)
            }.foregroundStyle(Color.white).shadow(color:.black.opacity(0.14),radius:0.5,y:1)
             .padding(.horizontal,small ? 0.8:1.3).padding(.top,0.8).padding(.bottom,small ? 2.5:4)
        }.shadow(color:lit ? DeskAccent.current.highlight.opacity(0.9):.black.opacity(0.5),radius:lit ? 6:0.8,y:1)
         .offset(y:over && !reduceMotion ? -1.5:0).animation(reduceMotion ? nil:.easeOut(duration:0.12),value:over)
         .animation(reduceMotion ? nil:.easeInOut(duration:0.15),value:selected)
         .onHover{over=$0}
    }
}
struct ScoutBoard: View {
    let tuning:Tuning
    let selection:Int
    let pick:(ScoutKey)->Void
    func cap(_ k:ScoutKey,small:Bool=false)->some View {
        let action=tuning.action(k)
        return Button{pick(k)} label:{
            KeyCap(key:k,selected:selection==k.id,changed:action != nil,small:small)
                .contentShape(Rectangle())
        }.buttonStyle(CapPress())
        .accessibilityLabel(k.name).accessibilityValue(action ?? (k.id==0 ? "Функциональный ряд":"По умолчанию"))
        .help(k.id==0 ? "Показать клавиши F1–F12":"\(k.name)  →  \(action ?? k.target)")
    }
    var body:some View {
        GeometryReader { geo in
            let pitch=(geo.size.width-17)/16
            VStack(spacing:3) {
                ForEach(ScoutKey.rows.indices,id:\.self) { i in
                    HStack(spacing:3) {
                        ForEach(ScoutKey.rows[i]){key in
                            cap(key).frame(width:max(1,pitch*key.width-3))
                        }
                    }
                }
            }.padding(.horizontal,10).padding(.top,9).padding(.bottom,12)
              .frame(width:geo.size.width,height:geo.size.height)
              .background(RoundedRectangle(cornerRadius:11,style:.continuous).fill(Color(0x181b24)).padding(5))
              .background(LinearGradient(colors:[Color(0xb3b9c3),Color(0x69717d),Color(0x33394a)],startPoint:.topLeading,endPoint:.bottomTrailing),
                          in:RoundedRectangle(cornerRadius:15,style:.continuous))
              .overlay(RoundedRectangle(cornerRadius:15,style:.continuous).strokeBorder(.white.opacity(0.23)))
              .background(RoundedRectangle(cornerRadius:15,style:.continuous).fill(Color(0x252a35)).offset(y:4))
              .shadow(color:Color.black.opacity(0.16),radius:9,y:8)
        }.aspectRatio(3.08,contentMode:.fit)
    }
}

struct ScoutSettings:View {
    @ObservedObject var desk:Desk
    @Namespace var currentTab
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @State private var page:BoardPage = .board
    @State private var selected=226
    @State private var showFn=false
    private var assigned:[ScoutKey] {ScoutKey.all.filter{desk.edit.action($0) != nil}}
    private var current:ScoutKey {ScoutKey.byCode[selected] ?? ScoutKey(226,"Alt")}
    private func pick(_ k:ScoutKey) {
        if k.id==0 {showFn.toggle();return}
        selected=k.id
        desk.overlay = .editKey(k)
    }
    private var bar:some View {
        HStack(spacing:8) {
            HStack(spacing:3){
                ForEach(BoardPage.allCases,id:\.rawValue){part in
                    Button{page=part} label:{
                        HStack(spacing:6){
                            Image(systemName:part.icon)
                            Text(part.rawValue).lineLimit(1)
                        }.font(.system(size:13,weight:.semibold))
                        .frame(maxWidth:.infinity).frame(height:32)
                        .foregroundStyle(page==part ? Color.blueInk:Color.muted)
                        .background {if page==part {RoundedRectangle(cornerRadius:8).fill(Color.panel).matchedGeometryEffect(id:"tab",in:currentTab)}}
                        .contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityAddTraits(page==part ? .isSelected:[])
                }
            }.padding(3).background(Color.ink.opacity(0.08),in:RoundedRectangle(cornerRadius:11))
            Menu {
                Button("Alt и Win как на MacBook"){desk.edit.macModifiers()}
                Button("Музыка на F7–F12") {
                    for (i,key) in [MediaKey.previous,.play,.next,.mute,.quieter,.louder].enumerated() {
                        desk.edit.assign(ScoutKey.functions[6+i],to:key.usage)
                    }
                    page = .board;showFn=true;selected=65
                }
                Divider()
                Button("Вернуть заводскую раскладку") {desk.edit.mapping=[:];desk.edit.programs=[:]}
                Button("Как при первом запуске") {
                    desk.edit.mapping=desk.library.baseline.mapping
                    desk.edit.programs=desk.library.baseline.programs
                }
            } label:{Label("Шаблоны",systemImage:"square.on.square")}.frame(width:155).controlSize(.large)
        }
    }
    private var board:some View {
        let b=ScoutBoard(tuning:desk.edit,selection:selected,pick:pick)
        return VStack(alignment:.leading,spacing:13){
            HStack {
                Text("Нажми на клавишу, чтобы выбрать действие").font(.system(size:13,weight:.medium))
                Spacer()
                Button{showFn.toggle()}label:{
                    HStack(spacing:5){Text("Fn  ·  F1–F12");Image(systemName:showFn ? "chevron.up":"chevron.down")}
                     .font(.system(size:12,weight:.semibold)).foregroundStyle(Color.blueInk)
                }.buttonStyle(.plain)
            }.padding(.horizontal,2)
            if showFn {
                HStack(spacing:4){ForEach(ScoutKey.functions){key in b.cap(key,small:true).frame(maxWidth:.infinity)}}
                    .frame(height:32)
                Text("Fn обрабатывает сама Scout. Выбери F-клавишу, которую она передаёт Mac.").font(.system(size:12)).foregroundStyle(Color.muted)
            }
            b
            HStack(spacing:6) {
                Circle().fill(Color(0x12aa8c,0x86ffe2)).frame(width:6,height:6)
                Text("Есть назначение")
                Spacer()
                if desk.edit.action(ScoutKey.byCode[224]!)==nil && desk.edit.action(ScoutKey.byCode[44]!)==nil {
                    Text("Ctrl + Пробел  ·  Смена языка")
                } else {
                    Text("Назначения могут изменить работу Ctrl + Пробел")
                }
            }.font(.system(size:12)).foregroundStyle(Color.muted).padding(.top,5).padding(.horizontal,2)
            Surface {
                HStack(spacing:14) {
                    Text(current.name).font(.system(size:13,weight:.semibold)).padding(.horizontal,12)
                        .frame(minWidth:62,minHeight:31).background(Color.rail,in:RoundedRectangle(cornerRadius:7))
                    Image(systemName:"arrow.right").font(.system(size:12)).foregroundStyle(Color.muted)
                    Text(desk.edit.action(current) ?? current.target).font(.system(size:14,weight:.semibold))
                        .foregroundStyle(Color.blueInk).lineLimit(1)
                    Spacer()
                    Button("Изменить"){pick(current)}.buttonStyle(ActionStyle())
                }.padding(.horizontal,16).frame(height:62)
            }
        }
    }
    private var assignments:some View {
        VStack(alignment:.leading,spacing:12) {
            Text("Назначения профиля «\(desk.profile.name)»").font(.headline)
            Surface {
                if assigned.isEmpty {Text("Все клавиши работают как обычно.").padding(20).foregroundStyle(Color.muted)}
                ForEach(assigned){key in
                    Button { pick(key) } label: {
                        HStack(spacing:14) {
                            Text(key.name).frame(width:110,alignment:.leading)
                            Image(systemName:"arrow.right").font(.system(size:11)).foregroundStyle(Color.muted)
                            Text(desk.edit.action(key) ?? "").foregroundStyle(Color.blueInk).lineLimit(1)
                            Spacer()
                            if let p=desk.edit.programs[String(key.id)],p.steps.count>1 {
                                Text(p.preview).lineLimit(1).foregroundStyle(Color.muted).font(.callout)
                            }
                            Image(systemName:"chevron.right").foregroundStyle(Color.muted).font(.caption)
                        }.font(.system(size:13,weight:.medium)).padding(.horizontal,18).frame(height:43).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    if key != assigned.last {Divider().padding(.horizontal,18)}
                }
            }
            HStack {
                Text("Дополнительные коды").foregroundStyle(Color.muted)
                Spacer()
                ForEach(ScoutKey.extra) {k in Button(k.name){pick(k)}.buttonStyle(ActionStyle())}
            }
            Text("Эти назначения действуют, только если клавиатура передаёт такой код.").font(.callout).foregroundStyle(Color.muted)
        }
    }
    private var repeatSettings:some View {
        let freq=Binding<Double>(get:{1e9/Double(desk.edit.interval)},set:{desk.edit.interval=Int((1e9/$0).rounded())})
        let delay=Binding<Double>(get:{Double(desk.edit.delay)/1e6},set:{desk.edit.delay=Int(($0*1e6).rounded())})
        return Surface {
            SliderLine(title:"Частота повтора",icon:"repeat",result:"\(Int(freq.wrappedValue.rounded())) раз/с",low:"Реже",high:"Чаще",value:freq,range:5...40,step:1)
            Divider().padding(.horizontal,22)
            SliderLine(title:"Задержка до повтора",icon:"timer",result:"\(Int(delay.wrappedValue.rounded())) мс",low:"Короче",high:"Дольше",value:delay,range:200...1500,step:10)
        }
    }
    var body:some View {
        VStack(alignment:.leading,spacing:16) {
            bar
            switch page {
            case .board:board
            case .assigned:assignments
            case .repeatKey:repeatSettings
            }
            if !desk.edit.programs.isEmpty && !desk.mouseAccess {
                HStack {
                    Text("Для сочетаний и макросов нужен доступ к выбранным приложениям.").font(.callout)
                    Spacer()
                    Button("Разрешить…"){MouseAccess.request()}.buttonStyle(ActionStyle())
                }.padding(10).background(Color.soft,in:RoundedRectangle(cornerRadius:10))
            }
        }.animation(reduceMotion ? nil:.easeInOut(duration:0.18),value:page)
         .animation(reduceMotion ? nil:.easeInOut(duration:0.18),value:showFn)
    }
}
struct BoardTitle:View {
    @ObservedObject var desk:Desk
    var body:some View {
        let online=desk.hardware.connected(desk.unit)
        HStack(spacing:12){
            VStack(alignment:.leading,spacing:7) {
                Text(desk.unit.model).font(.system(size:25,weight:.semibold)).tracking(-0.65)
                HStack(spacing:7) {
                    Circle().fill(online ? Color.good:Color.muted).frame(width:7,height:7)
                    Text(online ? "Подключена":"Отключена")
                    Text("·  Bluetooth LE   ·")
                    Text(desk.profile.name).foregroundStyle(Color.blueInk).lineLimit(1)
                }.font(.system(size:12,weight:.medium)).foregroundStyle(Color.muted)
            }
            Spacer()
            Button{desk.overlay = .test}label:{Label("Тест",systemImage:"scope")}.buttonStyle(ActionStyle())
            Button{desk.edit.copy(desk.unit,from:desk.library.baseline)}label:{Image(systemName:"arrow.counterclockwise")}
                .buttonStyle(ActionStyle()).help("Вернуть исходные настройки устройства").accessibilityLabel("Вернуть исходные настройки устройства")
        }.padding(.bottom,20)
    }
}
