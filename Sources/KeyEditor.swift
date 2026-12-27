import SwiftUI

enum KeyMode:String,CaseIterable {
    case key="Клавиша", shortcut="Сочетание", macro="Макрос", media="Медиа"
}

struct ChordLine:View {
    @Binding var stroke:MouseShortcut
    var compact=false
    private var groups:[(String,[(Int,String)])] {
        let keys=MouseShortcut.keys
        return [("Буквы",Array(keys.prefix(26))),("Цифры и знаки",Array(keys.dropFirst(26).prefix(22))),
                ("Навигация",Array(keys.dropFirst(48).dropLast(12))),("F1–F12",Array(keys.suffix(12)))]
    }
    var body:some View {
        HStack(spacing:5) {
            ForEach(ShortcutMod.allCases,id:\.rawValue){m in
                let selected=stroke.mods.contains(m)
                Button {
                    if selected {stroke.mods.remove(m)} else {stroke.mods.insert(m)}
                }label:{
                    Text(compact ? m.glyph:m.glyph+" "+m.titles)
                        .font(.system(size:compact ? 15:12,weight:.medium))
                        .frame(width:compact ? 31:81,height:30)
                        .foregroundStyle(selected ? Color.blueInk:Color.ink)
                        .background(selected ? Color.soft:Color.rail,in:RoundedRectangle(cornerRadius:7))
                        .overlay(RoundedRectangle(cornerRadius:7).strokeBorder(selected ? Color.accent:Color.line))
                        .contentShape(Rectangle())
                }.buttonStyle(.plain).help(m.titles).accessibilityLabel(m.titles).accessibilityAddTraits(selected ? .isSelected:[])
            }
            Text("+").foregroundStyle(Color.muted)
            Menu {
                ForEach(groups,id:\.0) { group in
                    Menu(group.0) {
                        ForEach(group.1,id:\.0){item in
                            Button{stroke.code=item.0}label:{
                                if item.0==stroke.code {Label(item.1,systemImage:"checkmark")}
                                else {Text(item.1)}
                            }
                        }
                    }
                }
            }label:{Text(MouseShortcut.keys.first{$0.0==stroke.code}?.1 ?? "Выбрать")}
                .frame(width:compact ? 92:120).controlSize(.large).accessibilityLabel("Клавиша сочетания")
        }
    }
}

struct KeyEditor:View {
    let key:ScoutKey
    let tuning:Tuning
    let finish:(Tuning?)->Void
    @State private var mode:KeyMode
    @State private var target:Int
    @State private var media:MediaKey
    @State private var chord:MouseShortcut
    @State private var steps:[KeyStep]
    @State private var title:String
    @State private var highlighted:Int?
    @State private var previewTask:Task<Void,Never>?
    init(key:ScoutKey,tuning:Tuning,finish:@escaping(Tuning?)->Void) {
        self.key=key;self.tuning=tuning;self.finish=finish
        let source=String(key.id)
        let code=tuning.mapping[source] ?? key.id
        let current=MediaKey.find(code)
        let program=tuning.programs[source]
        _target=State(initialValue:current == nil ? code:key.id)
        _media=State(initialValue:current ?? .play)
        let isMacro=(program?.steps.count ?? 0)>1
        _mode=State(initialValue:current != nil ? .media:program == nil ? .key:isMacro ? .macro:.shortcut)
        _chord=State(initialValue:program?.steps.first?.chord ?? MouseShortcut())
        _steps=State(initialValue:isMacro ? program!.steps:[KeyStep(chord:MouseShortcut(0)),KeyStep(chord:MouseShortcut(8))])
        _title=State(initialValue:program?.name ?? "")
    }
    var result:Tuning {
        var next=tuning
        switch mode {
        case .key:next.assign(key,to:target)
        case .media:next.assign(key,to:media.usage)
        case .shortcut:next.assign(key,program:KeyProgram(steps:[KeyStep(chord:chord)]))
        case .macro:next.assign(key,program:KeyProgram(name:title.trimmingCharacters(in:.whitespacesAndNewlines),steps:steps))
        }
        return next
    }
    private var keyGroups:[(String,[ScoutKey])] {
        let all=ScoutKey.all
        return [("Модификаторы",all.filter{$0.id>=224}),
                ("Буквы",all.filter{(4...29).contains($0.id)}.sorted{$0.id<$1.id}),
                ("Цифры и знаки",all.filter{(30...39).contains($0.id) || (45...56).contains($0.id)}),
                ("Ввод",all.filter{(40...44).contains($0.id) || $0.id==57}),
                ("Навигация",all.filter{(74...82).contains($0.id)}),
                ("F1–F12",ScoutKey.functions)]
    }
    private var single:some View {
        Surface {
            HStack {
                Text("Действие в macOS").fontWeight(.medium)
                Spacer()
                Menu {
                    Button("По умолчанию"){target=key.id}
                    Divider()
                    ForEach(keyGroups,id:\.0) {group in
                        Menu(group.0){
                            ForEach(group.1){k in
                                Button{target=k.id}label:{
                                    if target==k.id {Label(k.target,systemImage:"checkmark")}
                                    else{Text(k.target)}
                                }
                            }
                        }
                    }
                }label:{Text(ScoutKey.targetName(target))}.frame(width:205).controlSize(.large)
            }.padding(16)
            Divider().padding(.horizontal,16)
            HStack(spacing:6){
                ForEach([227,226,224,41,42,76],id:\.self) {n in
                    Button{target=n}label:{
                        Text(ScoutKey.targetName(n)).font(.system(size:12,weight:.medium))
                             .frame(maxWidth:.infinity,minHeight:31)
                             .background(target==n ? Color.soft:Color.rail,in:RoundedRectangle(cornerRadius:7))
                             .foregroundStyle(target==n ? Color.blueInk:Color.ink)
                             .contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
            }.padding(14)
        }
    }
    private var shortcuts:some View {
        Surface {
            ChordLine(stroke:$chord).padding(.vertical,17)
            Divider().padding(.horizontal,16)
            HStack(spacing:12){
                Menu("Готовые команды"){
                    ForEach(MouseAction.allCases.filter{$0.stroke != nil && $0.stroke?.mods.isEmpty==false},id:\.rawValue){item in
                        Button(item.title+"    "+(item.stroke?.title ?? "")){if let s=item.stroke{chord=s}}
                    }
                }.frame(width:177)
                Spacer()
                Text(chord.title).font(.system(size:18,weight:.semibold)).foregroundStyle(Color.blueInk)
            }.padding(16)
        }
    }
    private var mediaPanel:some View {
        LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:9),count:3),spacing:9){
            ForEach(MediaKey.allCases) {event in
                Button{media=event}label:{
                    VStack(spacing:11){
                        Image(systemName:event.icon).font(.system(size:19,weight:.semibold)).frame(height:22)
                        Text(event.title).font(.system(size:13,weight:.medium))
                    }.frame(maxWidth:.infinity,minHeight:76)
                        .foregroundStyle(media==event ? Color.blueInk:Color.ink)
                        .background(media==event ? Color.soft:Color.panel,in:RoundedRectangle(cornerRadius:12))
                        .overlay(RoundedRectangle(cornerRadius:12).strokeBorder(media==event ? Color.accent:Color.line))
                        .contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityAddTraits(media==event ? .isSelected:[])
            }
        }
    }
    private func stopPreview(){previewTask?.cancel();previewTask=nil;highlighted=nil}
    private func preview(){
        stopPreview()
        let copy=steps
        previewTask=Task { @MainActor in
            for (i,s) in copy.enumerated() {
                if Task.isCancelled {return}
                highlighted=i
                do {try await Task.sleep(for:.milliseconds(i+1==copy.count ? 420:s.pause))}catch{return}
            }
            highlighted=nil;previewTask=nil
        }
    }
    @ViewBuilder private func stepLine(_ i:Int)->some View {
        HStack(spacing:8) {
            Text("\(i+1)").monospacedDigit().foregroundStyle(Color.muted).frame(width:19)
            ChordLine(stroke:Binding(get:{steps.indices.contains(i) ? steps[i].chord:MouseShortcut()},set:{if steps.indices.contains(i){steps[i].chord=$0}}),compact:true)
            Spacer(minLength:2)
            if i+1<steps.count {
                Menu("\(steps[i].pause) мс"){
                    ForEach([50,100,150,250,350,500,750,1000,1500,2000],id:\.self){ms in
                        Button("\(ms) мс"){steps[i].pause=ms}
                    }
                }.frame(width:92).help("Пауза перед следующим шагом")
            }
            Button{steps.swapAt(i,i-1)}label:{Image(systemName:"arrow.up")}.disabled(i==0).help("Выше")
            Button{steps.swapAt(i,i+1)}label:{Image(systemName:"arrow.down")}.disabled(i==steps.count-1).help("Ниже")
            Button{steps.remove(at:i)}label:{Image(systemName:"minus.circle")}.disabled(steps.count<=2).help("Удалить шаг")
        }.padding(.horizontal,11).frame(height:44)
         .background(highlighted == i ? Color.soft:Color.panel,in:RoundedRectangle(cornerRadius:9))
    }
    private var macro:some View {
        VStack(alignment:.leading,spacing:10) {
            TextField("Название макроса",text:$title).textFieldStyle(.roundedBorder).controlSize(.large)
            HStack{
                Text("Шаги и паузы").fontWeight(.medium)
                Spacer()
                Text("\(steps.count) из \(KeyProgram.maxSteps)").foregroundStyle(Color.muted)
            }
            ScrollView {
                VStack(spacing:5) {
                    ForEach(steps.indices,id:\.self){i in stepLine(i)}
                }
            }.frame(height:min(191,CGFloat(steps.count*49-5)))
            HStack {
                Button{steps.append(KeyStep(chord:MouseShortcut(9)))}label:{Label("Добавить шаг",systemImage:"plus")}
                    .disabled(steps.count>=KeyProgram.maxSteps).buttonStyle(ActionStyle())
                Spacer()
                Button{if previewTask != nil {stopPreview()}else{preview()}}label:{
                    Label(previewTask == nil ? "Просмотр шагов":"Остановить",systemImage:previewTask == nil ? "play":"stop")
                }.buttonStyle(ActionStyle()).help("Показать порядок и паузы без отправки команд")
            }
            Text(steps.map{$0.chord.title}.joined(separator:"   →   ")).font(.system(size:14,weight:.medium)).lineLimit(1).foregroundStyle(Color.blueInk)
        }.onChange(of:steps){_,_ in stopPreview()}
    }
    private var help:String {
        if result.programs.count>KeyProgram.maxPrograms {return "В профиле уже 8 сочетаний и макросов. Удали одно назначение или замени его."}
        if mode == .macro && title.count>32 {return "Сократи название до 32 символов."}
        if mode == .shortcut && chord.mods.isEmpty {return "Выбери хотя бы один модификатор. Для одиночной клавиши открой «Клавиша»."}
        switch mode {
        case .key:return "Изменения затронут только эту клавишу на Scout. Чтобы сохранить их в профиле, нажми «Применить» в основном окне."
        case .media:return "Команда заменит обычное действие клавиши. Воспроизведение зависит от активного медиаплеера."
        case .shortcut:return "Нажимай назначенную клавишу без модификаторов. Сочетание сработает в активной программе, если у Keyron Desk есть к ней доступ."
        case .macro:return "Макрос выполняется в активной программе и останавливается при её смене. «Просмотр шагов» показывает порядок без выполнения."
        }
    }
    var body: some View {
        VStack(alignment:.leading,spacing:16){
            HStack {
                SheetTitle(title:key.name)
                Spacer()
                Text(tuning.action(key) ?? "По умолчанию").font(.system(size:13,weight:.medium)).foregroundStyle(Color.muted).lineLimit(1)
            }
            Picker("Действие",selection:$mode){
                ForEach(KeyMode.allCases,id:\.rawValue){part in Text(part.rawValue).tag(part)}
            }.labelsHidden().pickerStyle(.segmented).controlSize(.large)
            switch mode {
            case .key:single
            case .shortcut:shortcuts
            case .media:mediaPanel
            case .macro:macro
            }
            Text(help).font(.system(size:12)).lineSpacing(2).fixedSize(horizontal:false,vertical:true)
                .foregroundStyle(result.keysValid ? Color.muted:Color.red)
            HStack {
                Button("По умолчанию"){var clean=tuning;clean.assign(key);finish(clean)}
                    .buttonStyle(ActionStyle()).disabled(tuning.action(key)==nil)
                Spacer()
                Button("Отмена"){finish(nil)}.buttonStyle(ActionStyle()).keyboardShortcut(.cancelAction)
                Button("Готово"){finish(result)}.buttonStyle(ActionStyle(primary:true))
                    .keyboardShortcut(.defaultAction).disabled(!result.keysValid)
            }
        }.padding(24).frame(width:580)
         .onDisappear{stopPreview()}.onChange(of:mode){_,_ in stopPreview()}
    }
}
