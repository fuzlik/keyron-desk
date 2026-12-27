import SwiftUI
import AppKit
import UniformTypeIdentifiers
import ApplicationServices

struct AppRulesSheet: View {
    @ObservedObject var desk:Desk
    @State var draft:AppRules
    @State private var note=""
    @State private var permitted=AXIsProcessTrusted()
    private var needsAccess:Bool {draft.enabled && draft.items.contains{$0.enabled && $0.effect != .none}}
    private func chooseApplication() {
        let picker=NSOpenPanel()
        picker.title="Выбери программу или игру"
        picker.prompt="Добавить"
        picker.allowedContentTypes=[.application]
        picker.canChooseDirectories=false
        picker.allowsMultipleSelection=false
        picker.directoryURL=URL(fileURLWithPath:"/Applications")
        guard picker.runModal() == .OK,let url=picker.url else{return}
        guard let id=Bundle(url:url)?.bundleIdentifier,id != "local.keyron.desk" else {note="У этой программы нет доступного идентификатора.";return}
        guard !draft.items.contains(where:{$0.bundle==id}) else{note="У этой программы уже есть правило.";return}
        let title=url.deletingPathExtension().lastPathComponent
        draft.items.insert(BindingRule(bundle:id,name:title,profileID:draft.baseID),at:0)
        note=""
    }
    private func requestAccess() {
        MouseAccess.request()
        permitted=AXIsProcessTrusted()
    }
    private func applyRules() {
        do {try desk.saveRules(draft);desk.overlay=nil}
        catch {note=error.localizedDescription}
    }
    @ViewBuilder private func menu(_ id:Binding<UUID>)->some View {
        Picker("Профиль",selection:id) {
            ForEach(desk.library.profiles){p in Text(p.name).tag(p.id)}
        }.labelsHidden().frame(width:145)
    }
    private func icon(_ rule:BindingRule) -> Image {
        guard let path=NSWorkspace.shared.urlForApplication(withBundleIdentifier:rule.bundle)?.path else {return Image(systemName:"app.dashed")}
        return Image(nsImage:NSWorkspace.shared.icon(forFile:path))
    }
    var body: some View {
        VStack(alignment:.leading,spacing:15) {
            HStack(spacing:12){
                SheetTitle(title:"Автопрофили")
                Spacer()
                Toggle("Включены",isOn:$draft.enabled).labelsHidden().toggleStyle(.switch).accessibilityLabel("Переключать профиль по приложению")
            }
            Text("Действие мыши работает, если для кнопки или прокрутки выбран вариант «По правилу». Явные назначения в профиле имеют приоритет.").font(.callout).foregroundStyle(Color.muted).fixedSize(horizontal:false,vertical:true)
            HStack {
                Text("Приложение").frame(width:226,alignment:.leading)
                Text("Профиль").frame(width:140,alignment:.leading)
                Text("Действие мыши")
                Spacer()
            }.padding(.horizontal,13).font(.system(size:12,weight:.medium)).foregroundStyle(Color.muted)
            Surface {
                ScrollView {
                    LazyVStack(spacing:0) {
                        ForEach($draft.items){$rule in
                            HStack(spacing:8) {
                                Toggle(rule.name,isOn:$rule.enabled).labelsHidden().toggleStyle(.checkbox).accessibilityLabel("Правило для \(rule.name)")
                                icon(rule).resizable().scaledToFit().frame(width:26,height:26)
                                Text(rule.name).font(.system(size:13,weight:.medium)).lineLimit(1).frame(maxWidth:.infinity,alignment:.leading).help(rule.bundle)
                                menu($rule.profileID).disabled(!rule.enabled)
                                Picker("Действие мыши",selection:$rule.effect){
                                    ForEach(AppEffect.allCases,id:\.rawValue){m in Text(m.title).tag(m)}
                                }.labelsHidden().frame(width:181).disabled(!rule.enabled)
                                Button {
                                    let bundle=rule.bundle
                                    draft.items.removeAll{$0.bundle==bundle}
                                } label:{Image(systemName:"minus.circle").foregroundStyle(Color.muted).frame(width:20,height:30)}
                                .buttonStyle(.plain).help("Удалить правило").accessibilityLabel("Удалить правило \(rule.name)")
                            }.padding(.horizontal,14).frame(height:46)
                            Divider().padding(.horizontal,14)
                        }
                        if draft.items.isEmpty { Text("Добавь приложение и выбери для него профиль.").foregroundStyle(Color.muted).padding(25) }
                    }
                }.frame(height:235)
                Divider()
                HStack {
                    Label("Остальные программы",systemImage:"square.grid.2x2").font(.system(size:13,weight:.medium)).frame(width:209,alignment:.leading)
                    menu($draft.baseID)
                    Spacer()
                    Button {chooseApplication()} label:{Label("Добавить",systemImage:"plus")}
                        .buttonStyle(.plain).foregroundStyle(Color.blueInk).fontWeight(.medium)
                }.padding(.horizontal,14).frame(height:47)
            }
            if needsAccess && !permitted {
                HStack(spacing:12) {
                    Image(systemName:"hand.raised").font(.system(size:17)).foregroundStyle(Color.blueInk)
                    Text("Для колеса и боковых кнопок разреши Keyron Desk управлять нужными приложениями. Автопрофили работают и без этого.").font(.system(size:12)).fixedSize(horizontal:false,vertical:true)
                    Spacer(minLength:0)
                    Button("Открыть настройки"){requestAccess()}.buttonStyle(ActionStyle())
                }.padding(13).background(Color.soft,in:RoundedRectangle(cornerRadius:12))
            } else {
                Text(draft.enabled ? "При переходе в другую программу сработает её правило или общий профиль." : "При отключении будет применён профиль для остальных программ.").font(.callout).foregroundStyle(Color.muted)
            }
            if !note.isEmpty {Text(note).font(.callout).foregroundStyle(Color.red)}
            HStack {
                if desk.autoProblem != nil {Text(desk.autoProblem ?? "").foregroundStyle(Color.red).font(.caption).lineLimit(2)}
                Spacer()
                Button("Отмена"){desk.overlay=nil}.keyboardShortcut(.cancelAction).buttonStyle(ActionStyle())
                Button("Сохранить"){applyRules()}.keyboardShortcut(.defaultAction).buttonStyle(ActionStyle(primary:true))
            }
        }.padding(24).frame(width:665)
         .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)){_ in permitted=AXIsProcessTrusted()}
    }
}
