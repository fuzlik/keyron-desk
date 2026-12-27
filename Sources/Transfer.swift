import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct TransferSheet:View {
    @ObservedObject var desk:Desk
    @State var plan:ImportPlan?
    @State private var hoveringFile=false
    @State private var problem=""
    @State private var message=""
    @State private var saved:URL?
    @State private var hasBackups=FileManager.default.fileExists(atPath:SettingsFile.backups.path)
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    private func reset() {problem="";message="";saved=nil}
    private func present(_ panel:NSSavePanel,chosen:@escaping (URL)->Void) {
        guard let parent=NSApp.mainWindow?.attachedSheet ?? NSApp.keyWindow,
              parent.attachedSheet==nil else {problem="Сначала закрой другое окно выбора файла.";return}
        panel.beginSheetModal(for:parent){response in
            guard response == .OK,let url=panel.url else{return}
            chosen(url)
        }
    }
    private func exportFile() {
        let panel=NSSavePanel()
        panel.allowedContentTypes=[.json]
        panel.nameFieldStringValue="Keyron Desk.json"
        panel.title="Экспорт настроек"
        panel.prompt="Сохранить"
        present(panel,chosen:save)
    }
    private func save(_ url:URL) {
        reset()
        do {
            let copy=try SettingsFile.snapshot()
            try copy.write(url)
            guard try SettingsFile.read(url)==copy else{throw Issue("Не удалось проверить сохранённый файл.")}
            saved=url;message="Файл сохранён и проверен"
        } catch { problem=error.localizedDescription }
    }
    private func chooseFile(backup:Bool=false) {
        let panel=NSOpenPanel()
        panel.title=backup ? "Восстановление из копии":"Импорт настроек"
        panel.allowsMultipleSelection=false
        panel.canChooseDirectories=false
        panel.allowedContentTypes=[.json]
        panel.prompt="Проверить"
        if backup {panel.directoryURL=SettingsFile.backups}
        present(panel,chosen:preview)
    }
    private func preview(_ url:URL) {
        reset()
        do {plan=try desk.previewImport(url)} catch {problem=error.localizedDescription}
    }
    private func apply(_ value:ImportPlan) {
        reset()
        defer {hasBackups=FileManager.default.fileExists(atPath:SettingsFile.backups.path)}
        do {
            saved=try desk.acceptImport(value)
            message="Настройки применены. Копия сохранена"
            plan=nil
        } catch {problem=error.localizedDescription}
    }
    private var blocked:Bool {desk.dirty || desk.mouseEditorOpen}
    private func option(_ title:String,_ icon:String,_ note:String,_ action:@escaping ()->Void)->some View {
        Button(action:action) {
            HStack(spacing:14) {
                Image(systemName:icon).font(.system(size:18,weight:.medium))
                    .foregroundStyle(Color.blueInk).frame(width:40,height:40)
                    .background(Color.soft,in:RoundedRectangle(cornerRadius:11))
                VStack(alignment:.leading,spacing:4){
                    Text(title).font(.system(size:14,weight:.semibold))
                    Text(note).font(.callout).foregroundStyle(Color.muted).fixedSize(horizontal:false,vertical:true)
                }
                Spacer()
                Image(systemName:"chevron.right").font(.caption.bold()).foregroundStyle(Color.muted)
            }.padding(16).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
    private var files:some View {
        VStack(alignment:.leading,spacing:15) {
            Text("Профили — \(desk.library.profiles.count)   ·   Правила — \(desk.rules.items.count)   ·   Активен «\(desk.library.active.name)»")
                .font(.callout).foregroundStyle(Color.muted)
            Surface {
                option("Экспортировать настройки","square.and.arrow.up","Сохранить профили, правила, макросы и настройки меню в JSON.",exportFile)
                Divider().padding(.horizontal,16)
                option("Импортировать настройки","square.and.arrow.down","Выбери JSON или перетащи его сюда для проверки.") {chooseFile()}.disabled(blocked)
                if hasBackups {
                    Divider().padding(.horizontal,16)
                    option("Восстановить из копии","clock.arrow.circlepath","Выбрать копию, созданную перед импортом.") {chooseFile(backup:true)}.disabled(blocked)
                }
            }
            .overlay(RoundedRectangle(cornerRadius:16).strokeBorder(hoveringFile ? Color.accent:Color.clear,lineWidth:2))
            .dropDestination(for:URL.self) {urls,_ in
                guard !blocked,urls.count==1,let url=urls.first,url.isFileURL else{return false}
                preview(url)
                return true
            } isTargeted: { hoveringFile = $0 && !blocked }
            if blocked {
                Text("Экспорт сохранит применённые настройки. Чтобы импортировать файл, сохрани или отмени изменения.").foregroundStyle(Color.orange)
            }
            Text("В файле могут быть сочетания клавиш и макросы. Открывай файлы из проверенных источников. Разрешения macOS остаются на этом Mac.")
                .font(.callout).foregroundStyle(Color.muted).fixedSize(horizontal:false,vertical:true)
        }
    }
    private func entry(_ title:String,_ state:String,_ detail:String="",removed:Bool=false)->some View {
        VStack(alignment:.leading,spacing:4){
            HStack {
                Text(title).fontWeight(.medium)
                Spacer(minLength:12)
                Text(state).font(.callout).foregroundStyle(removed ? Color.red:state=="Без изменений" ? Color.muted:Color.blueInk)
            }
            if !detail.isEmpty {Text(detail).font(.caption).foregroundStyle(Color.muted).fixedSize(horizontal:false,vertical:true)}
        }.padding(.vertical,4)
    }
    private func details(_ p:Profile)->String {
        let keyboard=ScoutKey.all.compactMap{k in p.tuning.action(k).map {k.name+" → "+$0}}
        let mouse=MouseTrigger.allCases.compactMap{t -> String? in
            let b=p.tuning.mouse.binding(t)
            return b.action == .inherit ? nil:t.title+" → "+b.title
        }
        let macros=p.tuning.programs.keys.sorted().compactMap{key in
            p.tuning.programs[key].map{$0.title+"    "+$0.preview}
        }
        return ([keyboard.joined(separator:"   ·   "),mouse.joined(separator:"   ·   ")]+macros).filter{!$0.isEmpty}.joined(separator:"\n")
    }
    private func changes(_ value:ImportPlan)->some View {
        let incoming=value.after.library
        let auto=incoming.automation
        func profile(_ id:UUID)->String {incoming.profiles.first{$0.id==id}?.name ?? "—"}
        func status(_ on:Bool)->String {on ? "Вкл":"Выкл"}
        return VStack(alignment:.leading,spacing:12) {
            Label(value.fileName,systemImage:"doc.text").lineLimit(1).truncationMode(.middle).foregroundStyle(Color.muted)
            ScrollView {
                LazyVStack(alignment:.leading,spacing:6) {
                    Tag(title:"Профили · \(value.oldProfiles.count) → \(value.newProfiles.count)")
                    ForEach(value.newProfiles){p in
                        entry(p.name+(incoming.activeID==p.id ? "  ·  активный":""),value.profileStatus(p),value.profileStatus(p)=="Без изменений" ? "":details(p))
                    }
                    ForEach(value.removed){p in entry(p.name,"Удалится",removed:true)}
                    Divider()
                    Tag(title:"Правила · \(value.oldRules.count) → \(value.newRules.count)")
                    ForEach(value.newRules){rule in
                        entry(rule.name+" → "+profile(rule.profileID),value.ruleStatus(rule),rule.enabled ? rule.effect.title:"Выключено")
                    }
                    ForEach(value.removedRules){r in entry(r.name,"Удалится",removed:true)}
                    Divider()
                    entry("Автопрофили",status(auto?.enabled==true),auto.map{"Основной профиль · "+profile($0.baseID)} ?? "")
                    entry("Цвет интерфейса",incoming.accent.name)
                    entry("Меню macOS",status(incoming.showsMenu))
                    entry("Восстановление при подключении",status(value.after.restoreOnConnect))
                    entry("Сочетания и макросы",String(value.actions))
                }.padding(16)
            }.frame(height:292).background(Color.panel,in:RoundedRectangle(cornerRadius:13))
            if value.unchanged {
                Label("Файл совпадает с текущими настройками.",systemImage:"checkmark.circle.fill").foregroundStyle(Color.good)
            } else {
                Text("Импорт заменит все профили, правила и исходные настройки устройств. Сначала Keyron Desk сохранит резервную копию.").font(.callout).fixedSize(horizontal:false,vertical:true)
            }
        }
    }
    var body:some View {
        VStack(alignment:.leading,spacing:16) {
            SheetTitle(title:plan==nil ? "Перенос настроек":"Проверка настроек")
            if let plan {changes(plan)} else {files}
            if !problem.isEmpty {Text(problem).foregroundStyle(Color.red).fixedSize(horizontal:false,vertical:true)}
            if let saved {
                HStack {
                    Label(message,systemImage:"checkmark.circle").foregroundStyle(Color.good)
                    Spacer()
                    Button("Показать в Finder"){NSWorkspace.shared.activateFileViewerSelecting([saved])}.buttonStyle(.link)
                }.font(.callout)
            }
            HStack {
                Spacer()
                if let plan {
                    Button("Назад"){self.plan=nil;reset()}.keyboardShortcut(.cancelAction).buttonStyle(ActionStyle())
                    Button("Импортировать"){apply(plan)}.buttonStyle(ActionStyle(primary:true)).disabled(plan.unchanged || blocked)
                } else {
                    Button("Закрыть"){desk.overlay=nil}.buttonStyle(ActionStyle()).keyboardShortcut(.cancelAction)
                }
            }
        }.padding(24).frame(width:530).animation(reduceMotion ? nil:.easeInOut(duration:0.18),value:plan != nil)
    }
}
