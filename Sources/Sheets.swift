import SwiftUI
import AppKit

struct SheetTitle:View {
    let title:String
    var body:some View {Text(title).font(.system(size:21,weight:.semibold)).tracking(-0.4)}
}
struct NameSheet:View {
    @ObservedObject var desk:Desk
    var body: some View {
        VStack(alignment:.leading,spacing:18){
            SheetTitle(title:desk.renameID == nil ? "Новый профиль":"Название профиля")
            TextField("Название",text:$desk.proposedName).textFieldStyle(.roundedBorder).controlSize(.large)
            Text(desk.proposedName.count>28 ? "Не больше 28 символов." : !desk.nameOK && !desk.name.isEmpty ? "Это имя уже занято." : desk.renameID==nil ? "Скопируются текущие настройки мыши и клавиатуры.":"Укажите новое имя.").font(.callout).foregroundStyle(Color.muted)
            HStack {Spacer()
                Button("Отмена"){desk.overlay=nil}.keyboardShortcut(.cancelAction).buttonStyle(ActionStyle())
                Button(desk.renameID==nil ? "Создать":"Сохранить"){desk.commitName()}.disabled(!desk.nameOK).keyboardShortcut(.defaultAction).buttonStyle(ActionStyle(primary:true))
            }
        }.padding(26).frame(width:400)
    }
}
struct OptionsSheet:View {
    @State var autoRestore=Disk.automatic
    @State var problem=""
    @ObservedObject var desk:Desk
    var installed:Bool {
        FileManager.default.fileExists(atPath:FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/LaunchAgents/local.keyron.scout.modifiers.plist").path) &&
        FileManager.default.fileExists(atPath:Disk.directory.appendingPathComponent("KeyronProfile").path)
    }
    var body:some View {
        VStack(alignment:.leading,spacing:18) {
            HStack{Brand();SheetTitle(title:"Keyron Desk"); Spacer();Text("2.0").foregroundStyle(Color.muted)}
            Surface {
                ForEach(UnitKind.allCases,id:\.rawValue){unit in
                    HStack {
                        Image(systemName:unit.icon).frame(width:21)
                        Text(unit.model)
                        Spacer()
                        Circle().fill(desk.hardware.connected(unit) ? Color.good:Color.muted).frame(width:7,height:7)
                        Text(desk.hardware.connected(unit) ? "Подключена":"Отключена").foregroundStyle(Color.muted)
                    }.padding(15)
                    if unit == .mouse {Divider()}
                }
            }
            Toggle("Показывать в строке меню",isOn:Binding(
                get:{desk.library.showsMenu},set:{enabled in
                    do {try desk.setMenuEnabled(enabled);problem=""}
                    catch {problem=error.localizedDescription}
                })).toggleStyle(.switch).font(.headline)
            if installed {
                Toggle("Восстанавливать профиль автоматически",isOn:Binding(
                    get:{autoRestore}, set:{enabled in
                        do {try Disk.automatic(enabled);autoRestore=enabled;problem=""}
                        catch {problem=error.localizedDescription}
                    })).toggleStyle(.switch).font(.headline)
            }
            if !problem.isEmpty {Text(problem).foregroundStyle(Color.red)}
            Text(installed ? (autoRestore ? "При входе и подключении по Bluetooth Mac вернёт активный профиль. Закрытие окна сохранит автопрофили в фоне. Для остановки выбери ⌘Q." : "После подключения выберите профиль и нажмите «Применить».") : "Автовосстановление не установлено. Для ручного применения подключите устройства и выберите профиль.").fixedSize(horizontal:false,vertical:true)
            Text("Правила используют только идентификатор активной программы. Профили остаются на Mac. История работы и нажатия не сохраняются.").foregroundStyle(Color.muted).fixedSize(horizontal:false,vertical:true)
            HStack {
                Button("Папка профилей"){NSWorkspace.shared.selectFile(Disk.file.path,inFileViewerRootedAtPath:Disk.directory.path)}.buttonStyle(ActionStyle())
                Button("Обновить"){desk.refresh()}.buttonStyle(ActionStyle())
                Spacer()
                Button("Закрыть"){desk.overlay=nil}.buttonStyle(ActionStyle(primary:true)).keyboardShortcut(.cancelAction)
            }
        }.padding(26).frame(width:472)
    }
}
struct TestSheet:View {
    @ObservedObject var desk:Desk
    @State var sample=""
    @State var hits=0
    @State var last:MouseTrigger?
    let points:[CGPoint]=[.init(x:0.32,y:0.6),.init(x:0.78,y:0.3),.init(x:0.55,y:0.78),.init(x:0.17,y:0.3),.init(x:0.7,y:0.56)]
    var body:some View {
        VStack(alignment:.leading,spacing:15) {
            SheetTitle(title:desk.unit == .mouse ? "Проверка мыши":"Проверка клавиатуры")
            Text(desk.unit == .mouse ? "Кнопки профиля «\(desk.profile.name)». Скорость по профилю «\(desk.library.active.name)»." : "Сейчас действует профиль «\(desk.library.active.name)».").foregroundStyle(Color.muted)
            if desk.unit == .mouse {
                HStack {Text("Нажимай на мишень и прокручивай список.").font(.callout);Spacer();Text("Попаданий: \(hits)").monospacedDigit().foregroundStyle(Color.blueInk)}
                HStack(spacing:12){
                    GeometryReader { geo in
                        ZStack {
                            Canvas { c,s in
                                for i in stride(from:10,to:Int(s.width),by:16) {
                                    for j in stride(from:10,to:Int(s.height),by:16) {
                                        c.fill(Path(ellipseIn:CGRect(x:i,y:j,width:2,height:2)),with:.color(Color.muted.opacity(0.17)))
                                    }
                                }
                            }
                            Button {hits+=1} label:{
                                Circle().strokeBorder(.white,lineWidth:3).background(Circle().fill(Color.accent))
                                    .frame(width:39,height:39).shadow(color:Color.accent.opacity(0.3),radius:5)
                                    .overlay(Circle().fill(Color.white).frame(width:9,height:9))
                            }.buttonStyle(.plain).accessibilityLabel("Мишень").position(x:geo.size.width*points[hits%points.count].x,y:geo.size.height*points[hits%points.count].y)
                        }
                    }.background(Color.panel,in:RoundedRectangle(cornerRadius:12))
                    ScrollView{
                        LazyVStack(spacing:5){ForEach(1...100,id:\.self) {n in
                            Text(String(format:"%02d",n)).monospacedDigit().frame(maxWidth:.infinity).frame(height:36).background(n%5==0 ? Color.soft:Color.panel,in:RoundedRectangle(cornerRadius:8))
                        }}
                    }.frame(width:91)
                }.frame(height:182)
                VStack(spacing:6){
                    if let trigger=last {
                        let binding=desk.edit.mouse.binding(trigger)
                        Text(trigger.title+"   →   "+(binding.action == .inherit && (trigger == .middle || trigger.wheel) ? MouseAction.standard.title:binding.title)).fontWeight(.semibold).foregroundStyle(Color.blueInk)
                    } else {Text("Нажми боковую кнопку или прокрути колесо над этим полем.").fontWeight(.medium)}
                    Text("Проверка кнопок без выполнения команд").font(.caption).foregroundStyle(Color.muted)
                }.frame(maxWidth:.infinity).frame(height:72).background(Color.soft,in:RoundedRectangle(cornerRadius:12))
                  .overlay(MouseProbe{last=$0})
            } else {
                Text("Удерживай клавишу для повтора. Попробуй Ctrl + Пробел для смены языка.").fixedSize(horizontal:false,vertical:true)
                TextEditor(text:$sample).font(.system(size:16)).scrollContentBackground(.hidden).padding(10).background(Color.panel,in:RoundedRectangle(cornerRadius:12)).frame(height:158)
                Text("В Keyron Desk сочетания и макросы приостановлены. Проверь их в нужной программе. При закрытии этого окна текст удалится.")
                    .font(.caption).foregroundStyle(Color.muted).fixedSize(horizontal:false,vertical:true)
            }
            HStack {
                Button("Сбросить"){sample="";hits=0;last=nil}.buttonStyle(ActionStyle());Spacer()
                Button("Закрыть"){desk.overlay=nil}.buttonStyle(ActionStyle(primary:true)).keyboardShortcut(.cancelAction)
            }
        }.padding(24).frame(width:510)
    }
}
