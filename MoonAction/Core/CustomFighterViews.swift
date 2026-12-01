import SwiftUI
import BattleCore

private func zh(_ zh: String, _ en: String) -> String { L10n.isZH ? zh : en }

private extension View {
    func section(_ title: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SwiftUI.Text(title).font(.system(size: 12, weight: .bold)).opacity(0.75)
            self
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .lg(18)
    }
}

/// "Create" tab: the player's own fighters, plus a button to make a new one.
struct CustomFightersView: View {
    @ObservedObject var store: CustomFighterStore
    @ObservedObject var save: CoreSave
    @State private var editing: CustomFighterSpec?
    @State private var isNew = false

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                Button {
                    isNew = true
                    editing = CustomFighterSpec(id: CustomFighterSpec.newID(), nameZH: "", element: .red, rarity: .sp,
                                                role: .balanced, moveStyle: "boxer", lookTemplate: "kai")
                } label: {
                    Label(zh("新建角色", "New fighter"), systemImage: "plus.circle.fill")
                        .font(.system(size: 17, weight: .heavy))
                        .frame(maxWidth: .infinity).padding(.vertical, 6)
                        .foregroundStyle(.black)
                }
                .lgButton(prominent: true, tint: Color(Theme.accent), shape: .rounded(18))

                if store.specs.isEmpty {
                    SwiftUI.Text(zh("还没有自建角色。设定名字、属性、稀有度、定位和动作风格，可以导入自己的 3D 模型（GLB / FBX / zip），创建后能在编队和战斗里使用。",
                                    "No custom fighters yet. Pick a name, element, rarity, role and move style, optionally import your own 3D model (GLB / FBX / zip), then use it in teams and battles."))
                        .font(.system(size: 12)).opacity(0.7).padding(14).lg(16)
                }
                ForEach(store.specs) { s in
                    if let d = FighterRoster.byID(s.id) {
                        Button { isNew = false; editing = s } label: { HStack(spacing: 12) {
                            PortraitImage(def: d, size: 56)
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 6) {
                                    SwiftUI.Text(s.nameZH).font(.system(size: 15, weight: .bold))
                                    RarityBadge(rarity: s.rarity)
                                    ElementBadge(element: s.element)
                                }
                                SwiftUI.Text("\(s.role.nameZH) · \(L("style.\(s.moveStyle)")) · Lv.\(save.data.progress(s.id).level)")
                                    .font(.system(size: 11)).opacity(0.75)
                                SwiftUI.Text(ModelLibrary.ownURL(for: s.id) != nil ? zh("自定义 3D 模型", "Own 3D model") : zh("外观模板", "Look template"))
                                    .font(.system(size: 10)).opacity(0.6)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").opacity(0.5)
                        }
                        .padding(4) }
                        .lgButton(shape: .rounded(16))
                    }
                }
            }
            .padding(.bottom, 30)
        }
        .sheet(item: $editing) { s in
            CustomFighterEditor(spec: s, isNew: isNew, store: store) { editing = nil }
        }
    }
}

/// Create / edit one fighter.
struct CustomFighterEditor: View {
    @State var spec: CustomFighterSpec
    let isNew: Bool
    @ObservedObject var store: CustomFighterStore
    var done: () -> Void
    @State private var modelVersion = 0
    @State private var modelMessage = ""
    @State private var confirmDelete = false

    private let styles = FightStyle.allCases
    private let templates = Roster.all.map(\.id)

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    preview
                    VStack(spacing: 8) {
                        TextField(zh("角色名（必填）", "Name (required)"), text: $spec.nameZH)
                        TextField(zh("英文名（可选）", "English name (optional)"), text: $spec.nameEN)
                        TextField(zh("称号（可选，如「月光剑士」）", "Title (optional)"), text: $spec.title)
                    }
                    .textFieldStyle(.roundedBorder)
                    .section(zh("名字", "Name"))

                    chips(BattleCore.Element.allCases, selected: spec.element, label: { L10n.isZH ? $0.nameZH : $0.nameEN },
                          color: { Color(CoreVisuals.color($0)) }) { spec.element = $0 }
                        .section(zh("属性", "Element"))

                    Picker("", selection: $spec.rarity) {
                        ForEach(Rarity.allCases, id: \.self) { SwiftUI.Text($0.label).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .section(zh("稀有度（LL / UL 带特殊量表，UL 当队长全队 +30%）", "Rarity (LL / UL get a unique gauge; UL leads for +30%)"))

                    chips(CustomFighterSpec.Role.allCases, selected: spec.role, label: { $0.nameZH }, color: { _ in Color(Theme.accent) }) { spec.role = $0 }
                        .section(zh("定位（决定面板、卡组和主能力）", "Role (stats, deck and main ability)"))

                    chips(styles, selected: styles.first { "\($0)" == spec.moveStyle } ?? .boxer, label: { $0.name },
                          color: { _ in Color(red: 0.5, green: 0.8, blue: 1) }) { spec.moveStyle = "\($0)" }
                        .section(zh("动作风格", "Move style"))

                    chips(Moves.victories.map(\.id), selected: spec.victory ?? "",
                          label: { id in Moves.victories.first { $0.id == id }.map { L10n.isZH ? $0.zh : $0.en } ?? id },
                          color: { _ in Color(red: 1, green: 0.8, blue: 0.35) }) { spec.victory = $0 }
                        .section(zh("胜利动作", "Victory animation"))

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(templates, id: \.self) { t in
                                let d = Roster.byID(t)
                                Button { spec.lookTemplate = t; Haptics.select() } label: { VStack(spacing: 3) {
                                    Image(uiImage: Portraits.image(d, .bust, size: CGSize(width: 56, height: 56)) ?? UIImage())
                                        .resizable().scaledToFill().frame(width: 56, height: 56).clipShape(Circle())
                                        .overlay(Circle().stroke(spec.lookTemplate == t ? Color(Theme.accent) : .white.opacity(0.2),
                                                                 lineWidth: spec.lookTemplate == t ? 3 : 1))
                                    SwiftUI.Text(d.name.s).font(.system(size: 9)).lineLimit(1)
                                }
                                .frame(width: 62) }
                                .lgButton(prominent: spec.lookTemplate == t, tint: spec.lookTemplate == t ? .white : nil, shape: .rounded(14))
                            }
                        }
                    }
                    .section(zh("外观模板（没有导入模型时使用）", "Look template (used without an imported model)"))

                    modelSection

                    if !isNew {
                        Button(role: .destructive) { confirmDelete = true } label: {
                            Label(zh("删除这个角色", "Delete fighter"), systemImage: "trash")
                                .frame(maxWidth: .infinity).padding(.vertical, 4)
                        }
                        .lgButton(tint: .red)
                    }
                }
                .padding(14)
            }
            .navigationTitle(isNew ? zh("新建角色", "New fighter") : zh("编辑角色", "Edit fighter"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(zh("取消", "Cancel")) {
                        if isNew { ModelLibrary.remove(spec.id) }
                        done()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(zh("保存", "Save")) {
                        spec.nameZH = spec.nameZH.trimmingCharacters(in: .whitespaces)
                        if spec.nameEN.trimmingCharacters(in: .whitespaces).isEmpty { spec.nameEN = spec.nameZH }
                        store.save(spec)
                        Haptics.success()
                        done()
                    }
                    .disabled(spec.nameZH.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .confirmationDialog(zh("确定删除？", "Delete this fighter?"), isPresented: $confirmDelete, titleVisibility: .visible) {
                Button(zh("删除", "Delete"), role: .destructive) { store.delete(spec.id); done() }
            }
        }
        .preferredColorScheme(.dark)
    }

    /// Live preview: portrait + generated stats and deck.
    private var preview: some View {
        let d = FighterRoster.make(spec)
        return HStack(spacing: 12) {
            let look = Roster.byID(spec.lookTemplate)
            Image(uiImage: Portraits.image(look, .bust, size: CGSize(width: 84, height: 84)) ?? UIImage())
                .resizable().scaledToFill().frame(width: 84, height: 84)
                .clipShape(RoundedRectangle(cornerRadius: 18))
                .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color(CoreVisuals.color(spec.element)), lineWidth: 2))
                .id(modelVersion)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    SwiftUI.Text(spec.nameZH.isEmpty ? zh("未命名", "Unnamed") : spec.nameZH).font(.system(size: 18, weight: .heavy))
                    RarityBadge(rarity: spec.rarity)
                }
                SwiftUI.Text(zh("体力 ", "HP ") + Int(d.benchmark.hp).formatted() + zh("  打击 ", "  STR ") + Int(d.benchmark.strikeAtk).formatted())
                    .font(.system(size: 11, design: .monospaced))
                SwiftUI.Text(zh("射击 ", "BLA ") + Int(d.benchmark.blastAtk).formatted() + zh("  防御 ", "  DEF ") + Int(d.benchmark.defense).formatted())
                    .font(.system(size: 11, design: .monospaced))
                SwiftUI.Text(d.deck.map { L10n.isZH ? $0.nameZH : $0.nameEN }.joined(separator: " · "))
                    .font(.system(size: 10)).opacity(0.7).lineLimit(2)
                if let g = d.gauge {
                    SwiftUI.Text(zh("特殊量表：", "Gauge: ") + g.nameZH).font(.system(size: 10)).opacity(0.8)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(14).lg(20)
    }

    private var modelSection: some View {
        let own = ModelLibrary.ownURL(for: spec.id) != nil
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Button {
                    guard let vc = CustomFighterStore.topViewController() else { return }
                    ModelPicker.present(from: vc, for: spec.id) { result in
                        switch result {
                        case .success: modelMessage = zh("模型已导入", "Model imported"); modelVersion += 1; Sound.play(.ultimate)
                        case .failure(let e): modelMessage = e.localizedDescription
                        }
                    }
                } label: {
                    Label(own ? zh("替换 3D 模型", "Replace model") : zh("导入 3D 模型", "Import 3D model"), systemImage: "cube.transparent")
                        .font(.system(size: 13, weight: .semibold)).padding(.horizontal, 12).frame(height: 36)
                }
                .lgCapsule(interactive: true)
                if own {
                    Button {
                        ModelLibrary.remove(spec.id)
                        modelMessage = zh("已移除，改用外观模板", "Removed — using the look template")
                        modelVersion += 1
                    } label: {
                        Label(zh("移除", "Remove"), systemImage: "trash").font(.system(size: 13, weight: .semibold))
                            .padding(.horizontal, 12).frame(height: 36)
                    }
                    .lgCapsule(interactive: true)
                }
            }
            SwiftUI.Text(modelMessage.isEmpty
                         ? zh("支持 GLB / glTF / FBX / USDZ / zip（Tripo 导出的 zip 可直接选）。Mixamo 等标准骨骼会自动套上全部招式。",
                              "GLB / glTF / FBX / USDZ / zip (Tripo zips work directly). Mixamo-style rigs get every move automatically.")
                         : modelMessage)
                .font(.system(size: 11)).opacity(0.75)
        }
        .id(modelVersion)
        .section(zh("3D 模型", "3D model"))
    }

    private func chips<T: Hashable>(_ items: [T], selected: T, label: @escaping (T) -> String, color: @escaping (T) -> Color,
                                    pick: @escaping (T) -> Void) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 74), spacing: 8)], spacing: 8) {
            ForEach(items, id: \.self) { it in
                // Colour → a glossy sphere; selected → solid white, like a Control Center toggle.
                Button { pick(it); Haptics.select() } label: {
                    HStack(spacing: 5) {
                        LGSphere(color: color(it), size: 10)
                        SwiftUI.Text(label(it)).font(.system(size: 12, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity, minHeight: 22)
                    .foregroundStyle(it == selected ? Color.black : Color.white)
                }
                .lgButton(prominent: it == selected, tint: it == selected ? .white : nil)
            }
        }
    }
}
