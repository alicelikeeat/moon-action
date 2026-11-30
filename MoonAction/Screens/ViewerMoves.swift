import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Every move the model viewer can play, grouped by category (Liquid Glass panel).
struct ViewerMove: Identifiable, Hashable {
    let id: String
    let zh: String
    let en: String
    var name: String { L10n.isZH ? zh : en }
}

struct ViewerCategory: Identifiable, Hashable {
    let id: String
    let zh: String
    let en: String
    let symbol: String
    let moves: [ViewerMove]
    var name: String { L10n.isZH ? zh : en }
}

@MainActor
enum ViewerMoves {
    private static func m(_ id: String, _ zh: String, _ en: String) -> ViewerMove { ViewerMove(id: id, zh: zh, en: en) }

    /// Built-in categories plus «Custom» (moves imported from Moon Studio) when there are any.
    static var categories: [ViewerCategory] {
        let custom = CustomMoves.entries.map { e in
            ViewerMove(id: "custom:" + e.file.id, zh: e.file.name, en: e.file.name)
        }
        return builtIn + [ViewerCategory(id: "custom", zh: "自定义", en: "Custom", symbol: "wand.and.stars", moves: custom)]
    }

    static let builtIn: [ViewerCategory] = [
        ViewerCategory(id: "basic", zh: "基础", en: "Basics", symbol: "figure.stand", moves: [
            m("stance", "站姿", "Stance"), m("combo", "连招", "Combo"), m("charge", "聚气", "Charge"), m("beam", "光束", "Beam"),
            m("victory", "胜利", "Victory"), m("ko", "倒地", "KO"),
        ]),
        ViewerCategory(id: "strike", zh: "打击", en: "Strikes", symbol: "figure.boxing", moves: [
            m("clip:jab", "刺拳", "Jab"), m("clip:cross", "直拳", "Cross"), m("clip:hook", "勾拳", "Hook"), m("clip:uppercut", "上勾拳", "Uppercut"),
            m("clip:elbow", "肘击", "Elbow"), m("clip:backfist", "转身反手", "Backfist"), m("clip:palm", "掌击", "Palm"),
            m("clip:bodyBlow", "腹击", "Body blow"), m("clip:knee", "膝撞", "Knee"), m("clip:roundhouse", "回旋踢", "Roundhouse"),
            m("clip:sideKick", "侧踢", "Side kick"), m("clip:spinKick", "旋转踢", "Spin kick"), m("clip:lowSweep", "扫腿", "Sweep"),
            m("clip:axeKick", "下劈", "Axe kick"), m("clip:smash", "双拳砸击", "Smash"), m("clip:flyingKick", "飞踢", "Flying kick"),
            m("clip:tackle", "冲撞", "Tackle"), m("clip:doublePalm", "双掌", "Double palm"), m("clip:flyingPunch", "飞拳", "Flying punch"),
            m("clip:tornadoKick", "旋风踢", "Tornado kick"),
        ]),
        ViewerCategory(id: "dancer", zh: "灵舞", en: "Dancer", symbol: "figure.dance", moves: [
            m("clip:dancerPalm", "掌击轻弹", "Palm flick"), m("clip:crescentKick", "新月踢", "Crescent kick"),
            m("clip:spinHookKick", "转身勾踢", "Spin hook kick"), m("clip:scissorKick", "剪刀腿", "Scissor kick"),
            m("clip:flipKick", "空翻踢", "Flip kick"), m("clip:heelDrop", "旋转下劈", "Heel drop"),
            m("shot:shotFlick", "单手轻弹", "Flick shot"), m("shot:shotTwirl", "旋身甩出", "Twirl shot"),
            m("clip:slideDash", "滑步冲刺", "Slide dash"), m("flip", "侧空翻", "Side flip"),
        ]),
        ViewerCategory(id: "blast", zh: "射击", en: "Blasts", symbol: "sparkles", moves: [
            m("shot:shotR", "右手气弹", "Right shot"), m("shot:shotL", "左手气弹", "Left shot"), m("shot:shotBig", "双手重炮", "Heavy shot"),
            m("shot:shotThrow", "投掷气弹", "Throw"), m("shot:shotDisc", "气盘", "Disc"), m("shot:shotPalm", "掌心炮", "Palm shot"),
        ]),
        ViewerCategory(id: "special", zh: "必杀", en: "Specials", symbol: "bolt.fill", moves: [
            m("special", "蓄力 + 光束", "Charge + beam"), m("clip:specialCharge", "两段蓄力", "Charge-up"),
            m("clip:powerUp", "增益爆发", "Power-up"), m("clip:clashBrace", "拼招顶拳", "Clash brace"),
        ]),
        ViewerCategory(id: "move", zh: "移动", en: "Movement", symbol: "figure.run", moves: [
            m("clip:forwardDash", "前冲", "Forward dash"), m("clip:backDash", "后撤", "Back dash"), m("clip:stepBack", "后跳", "Step back"),
            m("side", "侧移", "Side-step"), m("clip:backflip", "后空翻", "Backflip"), m("clip:airRecover", "空中受身", "Air recovery"),
            m("clip:coverGuard", "援护格挡", "Cover guard"), m("clip:tagDrop", "换人登场", "Tag in"),
        ]),
        ViewerCategory(id: "hurt", zh: "受击", en: "Reactions", symbol: "burst.fill", moves: [
            m("clip:hitHead", "头部受击", "Head hit"), m("clip:hitGut", "腹部受击", "Gut hit"), m("spinHit", "旋转受击", "Spin hit"),
            m("clip:hitBlast", "气弹受击", "Blast hit"), m("clip:launched", "击飞", "Launched"), m("clip:trip", "被扫倒", "Tripped"),
            m("clip:slam", "被砸地", "Slammed"), m("ko", "倒地", "KO"),
        ]),
        ViewerCategory(id: "victory", zh: "胜利", en: "Victory", symbol: "trophy.fill",
                       moves: [ViewerMove(id: "victory", zh: "本角色胜利", en: "This fighter's")]
                           + Moves.victories.map { ViewerMove(id: "victory:\($0.id)", zh: $0.zh, en: $0.en) }),
        ViewerCategory(id: "idle", zh: "待机", en: "Idles", symbol: "figure.cooldown", moves: [
            m("idle", "随机待机", "Random"), m("clip:idleNeckRoll", "扭脖子", "Neck roll"), m("clip:idleFistPound", "拳掌对撞", "Fist pound"),
            m("clip:idleShadowBox", "空挥连拳", "Shadow box"), m("clip:idleBeckon", "勾手挑衅", "Beckon"), m("clip:idlePowerFlex", "蓄力握拳", "Power flex"),
            m("clip:idleHairFlip", "撩发", "Hair flip"), m("clip:idleHandOnHip", "叉腰", "Hand on hip"), m("clip:idleStretch", "伸懒腰", "Stretch"),
            m("clip:idleTwirlPose", "转身摆姿势", "Twirl pose"), m("clip:idleCrossArms", "抱臂", "Arms crossed"),
        ]),
    ]

    /// Named clips the viewer can play directly.
    static let clips: [String: Clip] = {
        var d: [String: Clip] = [:]
        for c in [Moves.jab, Moves.cross, Moves.hook, Moves.uppercut, Moves.elbow, Moves.backfist, Moves.palm, Moves.bodyBlow,
                  Moves.knee, Moves.roundhouse, Moves.sideKick, Moves.spinKick, Moves.lowSweep, Moves.axeKick, Moves.smash,
                  Moves.flyingKick, Moves.tackle, Moves.doublePalm, Moves.flyingPunch, Moves.tornadoKick,
                  Moves.dancerPalm, Moves.crescentKick, Moves.spinHookKick, Moves.scissorKick, Moves.flipKick, Moves.heelDrop,
                  Moves.shotFlick, Moves.shotTwirl, Moves.slideDash,
                  Moves.shotR, Moves.shotL, Moves.shotBig, Moves.shotThrow, Moves.shotDisc, Moves.shotPalm,
                  Moves.specialCharge, Moves.powerUp, Moves.clashBrace,
                  Moves.forwardDash, Moves.backDash, Moves.stepBack, Moves.backflip, Moves.airRecover, Moves.coverGuard, Moves.tagDrop,
                  Moves.hitHead, Moves.hitGut, Moves.hitBlast, Moves.launched, Moves.trip, Moves.slam,
                  Moves.idleNeckRoll, Moves.idleFistPound, Moves.idleShadowBox, Moves.idleBeckon, Moves.idlePowerFlex,
                  Moves.idleHairFlip, Moves.idleHandOnHip, Moves.idleStretch, Moves.idleTwirlPose, Moves.idleCrossArms] {
            d[c.name] = c
        }
        return d
    }()
}

/// Bottom panel of the model viewer: category tabs + a grid of glass move chips.
struct ViewerMovePanel: View {
    var onPlay: (String) -> Void
    @State private var category = ViewerMoves.categories[0].id
    @State private var last: String?
    @State private var importing = false
    @State private var message: String?
    @State private var revision = 0

    var body: some View {
        VStack(spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(ViewerMoves.categories) { c in
                        Button {
                            withAnimation(.snappy(duration: 0.2)) { category = c.id }
                            Haptics.select()
                        } label: {
                            Label(c.name, systemImage: c.symbol)
                                .font(.system(size: 13, weight: .semibold))
                                .padding(.horizontal, 12).frame(height: 34)
                                .foregroundStyle(category == c.id ? Color.black : Color.white)
                                .background(Capsule().fill(category == c.id ? Color(Theme.accent) : Color.clear))
                                .lgCapsule(interactive: true)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 14)
            }
            let _ = revision
            if category == "custom" { customBar }
            let moves = ViewerMoves.categories.first { $0.id == category }?.moves ?? []
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                    ForEach(moves) { mv in
                        Button {
                            last = mv.id
                            onPlay(mv.id)
                        } label: {
                            SwiftUI.Text(mv.name)
                                .font(.system(size: 13, weight: .semibold))
                                .lineLimit(1).minimumScaleFactor(0.7)
                                .frame(maxWidth: .infinity, minHeight: 40)
                                .foregroundStyle(.white)
                                .lg(14, tint: last == mv.id ? Color(Theme.accent).opacity(0.6) : nil, interactive: true)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 6)
            }
            .frame(height: 148)
        }
        .padding(.vertical, 12)
        .lg(26)
        .padding(.horizontal, 10)
        .preferredColorScheme(.dark)
        .sheet(isPresented: $importing) {
            MoveDocumentPicker { urls in
                importing = false
                var names: [String] = []
                var errors: [String] = []
                for u in urls {
                    do { names += try CustomMoves.importFile(u) } catch { errors.append("\(u.lastPathComponent)：\(error.localizedDescription)") }
                }
                message = errors.isEmpty
                    ? (L10n.isZH ? "已导入 \(names.count) 个招式" : "Imported \(names.count) moves")
                    : errors.joined(separator: "\n")
                revision += 1
            } onCancel: { importing = false }
        }
    }

    /// «Custom» tab: import, use in battle, delete.
    @ViewBuilder private var customBar: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Button {
                    importing = true
                } label: {
                    Label(L10n.isZH ? "导入招式" : "Import moves", systemImage: "square.and.arrow.down")
                        .font(.system(size: 13, weight: .semibold)).padding(.horizontal, 12).frame(height: 34)
                        .foregroundStyle(.white).lgCapsule(interactive: true)
                }
                .buttonStyle(.plain)
                if let id = last, id.hasPrefix("custom:"), let e = CustomMoves.entry(String(id.dropFirst(7))) {
                    let moveID = e.file.id
                    let usable = e.file.category == "strike" || e.file.category == "finisher"
                    if usable {
                        Button {
                            var on = CustomMoves.battleIDs
                            if on.contains(moveID) { on.remove(moveID) } else { on.insert(moveID) }
                            CustomMoves.battleIDs = on
                            revision += 1
                        } label: {
                            Label(L10n.isZH ? "用于战斗" : "Use in battle",
                                  systemImage: CustomMoves.battleIDs.contains(moveID) ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 13, weight: .semibold)).padding(.horizontal, 12).frame(height: 34)
                                .foregroundStyle(.white).lgCapsule(interactive: true)
                        }
                        .buttonStyle(.plain)
                    }
                    Button(role: .destructive) {
                        CustomMoves.remove(moveID)
                        last = nil
                        revision += 1
                    } label: {
                        Image(systemName: "trash").font(.system(size: 13, weight: .semibold))
                            .frame(width: 34, height: 34).foregroundStyle(.white).lgCapsule(interactive: true)
                    }
                    .buttonStyle(.plain)
                }
            }
            if let message {
                SwiftUI.Text(message).font(.system(size: 11)).foregroundStyle(.white.opacity(0.8)).lineLimit(3)
            } else if CustomMoves.entries.isEmpty {
                SwiftUI.Text(L10n.isZH ? "在 Moon Studio 里设计打击动作，导出 .moonmove 后在这里导入，或在「文件」App 里用 Moon Action 打开。"
                                       : "Design strikes in Moon Studio, export .moonmove and import here, or open it with Moon Action from Files.")
                    .font(.system(size: 11)).foregroundStyle(.white.opacity(0.7)).lineLimit(3)
            }
        }
        .padding(.horizontal, 14)
    }
}

/// Document picker for .moonmove / .moonmoves files (copies them in, so iCloud files are downloaded first).
struct MoveDocumentPicker: UIViewControllerRepresentable {
    var onPick: ([URL]) -> Void
    var onCancel: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.item], asCopy: true)
        picker.allowsMultipleSelection = true
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIDocumentPickerViewController, context: Context) {}

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let parent: MoveDocumentPicker
        init(_ parent: MoveDocumentPicker) { self.parent = parent }
        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) { parent.onPick(urls) }
        func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) { parent.onCancel() }
    }
}
