## 技能伤害说明 + 六档 AI · Skill damage sheets + six AI tiers
- 角色详情页的"招式与伤害说明"：每张卡显示气力、整卡预计伤害；点开显示威力倍率与段数（每段倍率）、使用哪项攻击、基础值算式（攻击 × 威力 − 防御 × 0.55）、伤害提升、整卡 / 每段伤害和占目标体力比例、属性克制 / 被克伤害、暴击伤害与概率，以及规则说明（霸体、必杀不能击杀、无法瞬身、究极次数衰减、连击衰减、绿卡效果）。数值直接用战斗同一套公式实时计算，对标同等级同星级的全员平均目标，永远与实战一致
  Character page "Arts & damage": every card shows its Ki cost and expected whole-card damage; tap for power × hits (per-hit multiplier), the attack stat used, the raw formula (ATK × power − DEF × 0.55), damage up, whole-card / per-hit damage and share of the target's HP, element advantage / disadvantage, critical damage and chance, and the rules that apply (super armor, specials can't KO, can't be vanished, ultimate count scaling, combo scaling, green-card effects). Computed live with the battle's own formula against a roster-average target at your level and stars, so it always matches the fight
- AI 从三档扩为六档：新手 / 标准 / 挑战 / 高手 / 传说 / 无尽塔，出战前直接显示完整参数表——瞬身闪避率、反应时间（毫秒）、思考间隔、追击率、拼招目标值、属性倍率、等效装备和行为列表。新行为：新手随机出牌；高手起按属性克制安排先手、保留究极用于收割；传说学习你最常用的卡型并针对性瞬身；无尽塔第 1 层≈高手，第 10 层反应达到传说，属性每层 +10%（复利）。挑战档属性 ×1.2、高手 ×1.5、传说 ×2.0。AI 不作弊：看不到你的手牌
  AI goes from three tiers to six: Novice / Standard / Challenge / Expert / Legend / Tower, each with its full parameter sheet shown before the fight — vanish chance, reaction time (ms), think interval, chain chance, clash target, stat multiplier, gear equivalent and behaviours. New behaviours: Novice plays cards at random; Expert+ counter-picks its lead by element and saves ultimates for the kill; Legend learns the card type you use most and vanishes it more; Tower floor 1 plays like Expert, reaches Legend reflexes by floor 10, stats +10 % per floor (compounding). Stats ×1.2 on Challenge, ×1.5 Expert, ×2.0 Legend. The AI never cheats: it can't see your hand

## 手部修正：不再抖动 + 导入模型握拳 · Hands: no more shaking, imported models make fists
- 修复手腕抖动：手腕甩动的弹簧原来每帧只算一次，在 30 帧（性能档降帧时）下数值不稳定会来回震荡；现在以 ≥240 Hz 分步计算、阻尼加大，并对肘部速度做平滑和死区处理——呼吸、过渡和帧时间波动不再传到手腕，只有真正出拳 / 收拳才会甩腕
  Fixed the shaking wrists: the wrist-whip spring was stepped once per frame and went unstable at 30 fps (when the performance governor lowers the frame rate); it now runs sub-stepped at ≥ 240 Hz with more damping, and the elbow speed driving it is smoothed with a dead zone, so breathing, blends and frame-time noise never reach the wrist — only a real punch or retraction whips it
- 导入模型的手指会握拳：自动识别拇指 / 食指 / 中指 / 无名指 / 小指骨骼，根据绑定姿势算出每节手指朝掌心弯曲的方向；战斗中握拳，掌击、气功波、蓄力、胜利姿势时张开，平滑过渡。程序化角色本来就是拳头造型
  Imported models make fists: thumb / index / middle / ring / pinky bones are found automatically and each joint's curl direction into the palm is worked out from the bind pose; hands close while fighting and open for palm strikes, energy shots / beams, charging and victory poses, blending smoothly. Procedural fighters already have fist-shaped hands

## 更多骨骼：头发 / 服装物理骨 + 颈椎 + 锁骨 · More bones: hair / cloth physics bones, neck, collarbones
- 头发、马尾、双马尾、外套下摆、披风、围巾尾、头带飘带都挂上了物理弹簧骨（每条两节）：冲刺时向后飘、受击时甩动、转身后回摆再稳定；每个角色按发型和服装生成 2–16 根物理骨。蒙皮在发根 / 接缝处从父骨平滑过渡，不会裂开
  Hair locks, ponytails, twin tails, coat tails, capes, scarf ends and headband ribbons hang on physics spring bones (two per chain): they trail behind dashes, whip on hits and swing back and settle after a spin; each fighter gets 2–16 depending on hair and outfit. Skinning blends from the parent bone at the root / seam, so nothing splits
- 新增颈椎（分担头部转动和点头）与左右锁骨（举手过头时耸肩、直拳打出时前伸增加打击距离）；骨骼总数：程序化角色 21 根动画骨 + 物理骨
  New neck (shares the head's turn and nod) and collarbones (shrug on overhead moves, reach forward on straight punches); procedural fighters now have 21 animated bones plus the physics bones

- 导入模型同样支持物理骨：自动识别模型自带的头发、马尾 / 辫子、裙摆、披风、外套、飘带、围巾、尾巴以及 VRM 的 J_Sec_ 摇摆骨（不含胸部骨），在身体姿势同步之后用同一套弹簧物理驱动，以模型自身的绑定姿势为静止位置；没有可映射身体骨的模型也会运行物理骨
  Imported models get physics bones too: their own hair, ponytail / braid, skirt, cape, coat, ribbon, scarf, tail and VRM "J_Sec_" spring bones (bust bones excluded) are found by name and driven by the same springs after the body pose is copied, resting at the model's own bind pose; models without a mappable body still run them
## 30 帧动作推广到全部角色 · 30 fps animation for every fighter
- 所有角色、全部 5 种流派（拳击 / 腿技 / 蛮力 / 武术 / 灵舞）的打击和终结技都换成 30 帧版本：凯试点里手 K 的 10 招（刺拳、直拳、勾拳、腹击、回旋踢、背拳、膝撞、侧踹、升龙上勾拳、转身勾踢）现在所有使用这些招式的角色都用；其余 21 招按同一套动画规则加密为 7–8 个关键姿势——预备反向小动作 → 蓄力 → 发力（加速）→ 命中（姿势和帧位不变，与判定同步）→ 定格 → 回收 → 收招
  Every fighter's strikes and finishers in all five styles now play 30 fps versions: Kai's 10 hand-keyed moves are used by everyone who throws those moves, and the other 21 are densified to 7–8 poses with the same rules — anticipation counter-move → wind-up → accelerating drive → impact (pose and frame unchanged, so hits stay in sync) → hold → recoil → settle
- 15 关节骨骼、样条插值和二级动作（胸椎、手腕甩动、脚踝）本来就对所有角色生效
  The 15-joint skeleton, spline interpolation and secondary motion (chest, wrist whip, feet) already apply to everyone
- 分镜：瞬移 / 跳跃类必杀（尼克斯、洛克）改为施放者特写后接一个以目标为中心、缓慢环绕的高位大远景；究极爆气环绕拉远
  Storyboards: blink / leap specials (Nyx, Rook) go from the caster close-up to one high, wide, slowly orbiting shot centred on the target; the ultimate power-up orbit is pulled back
- CI 新增全流派动作录像（每个流派一名角色，4 招打击 + 1 招终结）
  CI records a video of every style (one fighter each: four strikes and a finisher)

## 动作系统升级（试点：凯）· Animation upgrade (pilot: Kai)
- 骨骼从 10 个关节升级到 15 个：新增胸椎、左右手腕、左右脚踝（模型蒙皮同步重新绑定，导入模型也映射到手 / 脚骨）
  Skeleton goes from 10 to 15 joints: chest, both wrists and both ankles (procedural skins rebound; imported models map them to their hand / foot bones)
- 关键帧之间改用单调三次样条插值：同方向运动的关节在关键帧处保持速度，不再每个关键帧"停顿一下"；反向处自然停住，不会冲过设定姿势
  Monotone cubic interpolation between keys: joints moving the same way keep their speed through a key instead of stopping at every pose; at a turn-around they stop cleanly with no overshoot
- 程序化二级动作（所有角色）：胸椎分担脊柱扭转和弯曲，躯干是弧线而不是整块转动；手腕随前臂速度滞后再甩出（出拳末端的"抖腕"）；悬浮时双脚自然下垂，踢腿和腾空时绷直脚尖
  Procedural secondary motion (every fighter): the chest carries part of the spine's twist and arch so the torso curves instead of turning as a block; wrists lag the forearm and whip through on punches; hovering feet hang relaxed and point on kicks and in the air
- 凯的整套动作按 30 帧网格重新手 K，每招 7–8 个关键姿势：预备 → 蓄力 → 发力 → 命中 → 定格 → 回收 → 收招（刺拳、直拳、勾拳、腹击、回旋踢、背拳、膝撞、侧踹，终结技：升龙上勾拳、转身勾踢）；重心从脚经过髋、躯干传到拳脚
  Kai's whole set re-keyed on a 30 fps grid, 7–8 poses per move: anticipation → load → drive → impact → hold → recoil → settle (jab, cross, hook, body blow, roundhouse, backfist, knee, side kick; finishers: rising uppercut, spinning hook kick), weight travelling from the feet through hips and torso into the blow
- CI 新增凯的动作录像（全速一遍 + 0.4 倍慢放一遍），随版本发布
  CI now records a video of Kai's moves (full speed, then 0.4×), attached to each release

## 大招分镜 · Special & ultimate storyboards
- 锁定主角视角下，必杀和究极不再是同一个镜头，而是围绕施放者的分镜（参考动画格斗游戏的大招演出：几个固定机位 + 硬切，每个镜头内缓慢推拉，结束后 0.45 秒平滑回到锁定视角，不会甩镜头）：
  - 必杀：① 横幅时低角度 3/4 正面特写施放者面部并推近 → ② 越肩瞄准（施放者肩后看向对手）→ ③ 侧面双人镜头，随连击向对手跟移 → ④ 最后一击时对手面部特写（带倾斜）
  - 究极：① 仰角环绕施放者爆气 → ② 摇臂升高的大远景（体现规模）→ ③ 侧面突进 → ④ 对手受击反应特写 → ⑤ 施放者身后低机位看终结一击射向对手 → ⑥ 对手被炸的大远景
  - 对手放大招时同样围绕对手拍摄；镜头始终在连线同一侧，切换时画面左右方向不会颠倒
  On the hero-lock camera, specials and ultimates are now storyboarded around the fighter casting them (like anime fighting-game supers: a few set-ups joined by hard cuts, a slow dolly inside each, then a 0.45 s ease back to the lock — no swinging):
  - Special: ① low ¾-front close-up on the caster's face pushing in under the banner → ② over-the-shoulder aim at the target → ③ side-on two-shot tracking with the hits → ④ tight Dutch-tilted shot of the target's face on the last blow
  - Ultimate: ① worm's-eye orbit around the power-up → ② crane up high and wide to show the scale → ③ side-on rush → ④ the target's reaction → ⑤ low behind the caster as the finisher fires → ⑥ wide aftermath on the target
  - The opponent's big moves are staged around the opponent the same way; every shot stays on one side of the line, so cuts never flip left / right

## 锁定主角视角 · Hero lock camera
- 新的默认视角"锁定主角"：你的角色始终固定在屏幕正中心，镜头在她身后、沿着朝向对手的方向缓慢转动（限速转向，瞬身、闪现、击飞不会甩镜头），跳跃 / 击飞时高度柔和跟随；必杀、究极、拼招、升龙冲击都在同一个镜头里完成，不再切到侧面 / 远景特写；震屏减半且只晃背景不晃主角，冲刺 / 重击的视野变化减弱；距离、高度、左右、视野滑杆仍然有效。暂停 → 自定义视角里可切换：锁定主角 / 固定 / 跟随我方 / 跟随对手
  New default camera "Hero lock": your fighter is pinned to the exact centre of the screen; the camera sits behind her and turns slowly towards the opponent (rate-limited, so vanishes, blinks and knockbacks never whip the view), easing vertically with jumps and launches. Specials, ultimates, clashes and Rising Rush all play out in this same shot — no more cuts to side or wide close-ups. Shake is halved and only moves the background, never your fighter; dash / heavy-hit FOV punches are softened; the distance / height / side / FOV sliders still apply. Switch modes in Pause → Camera view: Hero lock / Fixed / Follow me / Follow foe

## 角色配音 · Fighter voices
- 每个角色都有自己专属的英文女声和台词（自制：台词为本作原创，用开源可商用的 Kokoro 神经语音模型生成，10 位角色 10 种不同声线）：开场白、换人登场、瞬身嘲讽（"Too slow."）、强化卡、必杀和究极时喊出真正的招式名（"Burst Dragon Fang!"、"Blazing Meteor Slash!"…）、升龙冲击、终结一击（"Take that!"）、倒下、胜利台词。出拳喝声、受击痛呼、冲刺发力仍用真人录制的 CC0 女声，连招中按节奏触发
  Every fighter has her own English female voice and script (made in-house: original lines rendered with the open, commercial-use Kokoro neural TTS, ten distinct voices for ten fighters): intro, tag-in, vanish taunt ("Too slow."), power-up, the real move names on specials and ultimates ("Burst Dragon Fang!", "Blazing Meteor Slash!"…), Rising Rush, finisher shouts ("Take that!"), K.O. and victory lines. Wordless attack shouts, pain cries and dash efforts stay recorded CC0 female performances, throttled during combos
- 女声播报员：开场 "Go!"、只剩最后一人 "Final round"、获得究极 "Power up"、结算 "You win / You lose / It's a tie"，随后胜者说胜利台词
  Female announcer: "Go!" at the start, "Final round", "Power up", "You win / You lose / It's a tie", then the winner's victory line

## 属性打击特效 · Element hit effects
- 每个角色的打击都带有自己属性的专属特效和音效（全部自制，程序化生成）：火——火舌沿打击方向喷出、余烬上飘；雷——分叉闪电闪烁劈开；暗——黑环向内坍缩后紫色脉冲；风——新月风刃交错斩过；冰——冰晶碎片旋转飞散下落 + 霜环；光——十字星芒 + 闪烁星屑。对应的音效层：火焰噼啪、电流爆鸣、虚空下沉低频、风刃呼啸、冰晶碎裂、星辉钟音，叠加在原有拳脚打击声下
  Every fighter's blows land with her element's own effect and sound (all made in-house, procedurally): fire — flame tongues along the blow and rising embers; thunder — flickering forked lightning; void — a dark ring implodes, then a violet pulse; wind — crossing crescent slashes; ice — spinning crystal shards and a frost ring; light — a cross flare and twinkling stardust. Matching synthesized layers (fire crackle, electric zap, void sub-drop, wind swish, ice shatter, star chime) sit under the punch sounds

## 跟随视角 · Follow camera
- 暂停菜单 → 自定义视角新增"视角模式"：固定（原来的视角）/ 跟随我方 / 跟随对手。跟随模式下镜头锁定所选角色，骑在其身后、沿着双方连线随战斗转动，跟随冲刺、击飞、侧移；距离、高度、左右、视野滑杆同样生效；必杀 / 究极等演出镜头不受影响；设置会保存
  Pause menu → Camera view adds a mode: Fixed (the original rig) / Follow me / Follow foe. In follow mode the camera locks onto the chosen fighter and rides behind them along the line to the opponent, turning with the fight and following dashes, knockbacks and side-steps; the distance / height / side / FOV sliders still apply; special / ultimate shots are unaffected; the setting is saved

## 格斗音效更换 · Fighting sound effects
- 拳脚打击换成专门的格斗打击录音（OpenGameArt 上的 CC0 "37 hits/punches"）：轻拳 5 种、关节脆响 4 种、拍击 4 种、重拳 5 种、闷击 5 种，按音色分析分组并去掉开头静音；挥拳风声换成真实录音（3 种）；能量重击换成 lentikula 的法术冲击音（3 种）。全部为 CC0，可商用无需署名
  Punches and kicks now use a dedicated fighting-hit recording set (CC0 "37 hits/punches" on OpenGameArt): 5 light, 4 snap, 4 slap, 5 heavy and 5 thud takes, grouped by measured tone with the leading silence trimmed; swings use real recorded swishes (3); big energy impacts use lentikula's spell impacts (3). All CC0, commercial use without attribution

## 同时释放的判定 · Simultaneous releases
- 双方同时打出气弹卡：气弹在空中一发对一发互相抵消（爆炸），多出来的气弹继续飞
  Both sides firing blast cards at the same time: the shots cancel one for one in mid-air (with a burst); any extra shots fly on
- 究极 / 必杀 / 升龙同时释放（0.3 秒内）：本场第 1、3、5……次随机决定胜者；第 2、4、6……次比拼双方手牌——必杀 4 分、特殊（辅助）3 分、拳卡 2 分、射卡 1 分，总分高者胜（平分随机）；胜者的招式继续，败者的招式被取消，画面显示比拼结果
  Ultimate / special / Rising Rush released together (within 0.3 s): the 1st, 3rd, 5th… clash of the match is random; the 2nd, 4th, 6th… compares the hands — special 4, support 3, strike 2, blast 1 points, higher total wins (ties random); the winner's move goes through, the loser's is cancelled, and the result is shown

## 究极动画重做 · 必杀动作加强 · Ultimates choreographed, specials strengthened
- 究极改为专属演出（约 3 秒，所有角色）：横幅 → 蓄力（双臂交叉下蹲颤抖，然后猛然张开仰头怒吼，气场爆发、光柱、碎石浮起、画面压暗）→ 冲刺连打（全身力量的重拳）→ 上勾拳把对手打上天 → 瞬移到上方双拳下砸，把对手砸进地面（陨坑、碎石、冲击波）→ 后跳蓄力（双手合于腰间）→ 按角色风格终结（光束型发射巨型光束；突进 / 幻影型冲拳；陨石型下砸；星雨 / 花型连续光柱）→ 慢放大爆炸；全程一个稳定的远景镜头，伤害数字和动作节拍对齐
  Ultimates are a dedicated ~3 s sequence for every character: cut-in → power-up (crouch with crossed arms trembling, then burst open in a roar; aura explosion, pillar, rising rocks, darkened screen) → dash and full-body rush blows → launching uppercut → teleport above and hammer the target into the ground (crater, rocks, shockwave) → jump back and charge with cupped hands → a finisher in the fighter's style (beam fighters fire a giant beam; rush / phantom fighters a flying punch; meteor a slam; star rain / bloom a volley of pillars) → slow-motion explosion. One steady wide shot throughout; damage lands on the matching beats
- 新动作：究极蓄力怒吼、全身重拳、上勾拳击飞、双拳下砸、腰间蓄力、双掌推出
  New moves: power-up roar, full-body rush blow, launching uppercut, double-fist hammer, hip charge, two-palm thrust
- 光束型必杀加强：后撤下沉、双手在腰间合拢蓄力（能量火花不断迸出、姿势越压越低）→ 推出光束时地面冲击波、尘土、碎石飞溅，视野一冲
  Beam specials strengthened: step back and sink with hands cupped at the hip (energy crackling, stance deepening) → on release a ground shockwave, dust and flying rocks, with an FOV punch
- 新增 CI 截图：光束型与突进型究极的完整过程
  New CI screenshot sequences of a beam and a rush fighter's ultimate

## 究极规则完善 · Ultimate rules
- 主能力也会抽一张究极卡（不消耗究极次数）；加上究极按钮的次数（开局 1、每阵亡一名队友 +1，最多 3），每个角色最多 4 次究极
  The main ability also draws an ultimate card (doesn't spend a charge); with the button's charges (1 at the start, +1 per teammate KO, max 3) a fighter can use up to 4 ultimates
- 究极次数削弱（按全队本场已用究极计数，两种来源都算，释放时按当前存活人数判断）：3 人存活时第 4 次起伤害减半；有人阵亡后恢复正常，2 人存活时第 7 次起才减半；只剩 1 人时不削弱
  Ultimate-count scaling (team total this match, both sources, judged at cast time by who is alive): with 3 alive the 4th ultimate onwards deals half damage; after a KO it's back to normal and with 2 alive halving starts at the 7th; the last fighter is never scaled
- 究极、必杀、升龙都受连击削弱；究极同时受连击削弱和次数削弱（叠加）
  Ultimates, specials and the Rising Rush all take combo scaling; ultimates stack combo scaling with the count scaling
- 必杀无法击杀角色：最高伤害也会保留 1 点体力
  Specials can't KO: at most they leave the target at 1 HP

## 究极次数随队友阵亡增加 · 必杀 / 究极无法闪避 · 升龙可闪但锁瞬移 · Ultimate charges, undodgeable specials, dodgeable Rush
- 究极改为每个角色独立次数：开局每人 1 次；一名队友阵亡时，剩下两人各 +1；两名队友阵亡时，最后一人再 +1（最多 3 次）。究极有专用按钮（紫色球，显示次数），不再由主能力抽出
  Ultimates are per-fighter charges: everyone starts with 1; when a teammate falls each survivor gains 1; when two have fallen the last fighter gains another (max 3). Ultimates have their own button (purple sphere with the count) instead of being drawn by the main ability
- 必杀和究极无法被躲掉：瞬移和自动闪避对它们无效，瞬移的无敌也挡不住（倒地时的无敌仍然有效）
  Specials and ultimates can't be dodged: vanish and auto-evade don't work against them and they hit through a vanish's invulnerability (being down on the ground still protects)
- 升龙可以用瞬移闪掉（命中前滑动），但闪掉后 3 秒内无法再瞬移；AI 也会尝试闪升龙
  The Rising Rush can be dodged with a vanish before it lands, but the dodger can't vanish again for 3 s; the AI tries it too

## 必杀 / 究极 / 特殊量表专属演出 · 每场次数上限 · 连击伤害再削弱 · Cut-ins, per-match limits, steeper combo scaling
- 必杀、究极、特殊量表触发时先出现横幅：斜切的液态玻璃横条从己方一侧滑入，带角色头像、招式名和"必杀技 / 究极技 / 特殊量表 · 剩余 x/3"，再滑出；究极技额外压暗画面并加一条金色横条。横幅出现时招式起手顿住（必杀 0.8 秒、究极 1.15 秒），横幅之后才是招式动画
  Specials, ultimates and unique-gauge triggers open with a cut-in banner: a slanted Liquid Glass band slides in from the user's side with the portrait, the move name and "Special / Ultimate / Unique gauge · x/3 left", then slides out; ultimates also dim the screen and add a gold band. The move's startup waits for the banner (special 0.8 s, ultimate 1.15 s) before its animation plays
- 特殊量表各有专属触发动画：攻击爆发——蓄力怒吼、火焰气场、光柱、地面冲击波；受击反制——接住攻击上勾拳反击，把对手打飞；形态解放——短暂慢放、怒吼、能量爆炸、光柱，之后持续发光；自动闪避——残影瞬移
  Each unique gauge has its own trigger animation: attack burst — power-up roar, flame aura, pillar, ground shock; counter — catch the blow and launch the attacker with a rising strike; overload — brief slow-mo, roar, energy explosion, pillar, then a lasting glow; auto-evade — afterimage blink
- 每场比赛上限，所有角色一致：究极最多 3 次、特殊量表触发最多 3 次（每方）；所有角色的主能力都会抽出究极（还有次数时）；所有角色都有特殊量表（原来没有的角色使用"攻击爆发"）；界面显示剩余次数
  Per-match limits, the same for every character: at most 3 ultimates and 3 unique-gauge triggers per side; every character's main ability draws their ultimate (while uses remain); every character has a unique gauge (those without one get attack burst); the HUD shows the uses left
- 连击伤害再削弱（按连击数分段，叠加原有的按卡顺序衰减）：1–9 击 100%，10–19 击 70%，20–29 击 60%，30 击以上 30%
  Combo damage scaled harder (by hit count, stacked with the card-order table): hits 1–9 100 %, 10–19 70 %, 20–29 60 %, 30+ 30 %

## 必杀动画修正 · Special-move fixes
- 镜头不再穿进人物：必杀镜头离施法者较近，双方贴身时镜头会进到人物体内（整屏黑色剪影）或被手臂挡住；现在镜头与每个角色至少保持 1.9 米水平距离，会自动向外推开
  The camera no longer goes inside fighters: the special shot sits close to the attacker and, at close range, could end up inside a body (a black silhouette filling the screen) or behind an arm; it now keeps at least 1.9 m horizontally from each fighter and is pushed out automatically
- 不再整屏发白：必杀期间泛光强度自动降低；必杀的打击白闪只在最后一击出现且更弱（以前每一击都闪，叠加成整屏白），普通 / 终结一击的白闪也减弱
  No more white-outs: bloom eases down while a special plays; specials flash only on their last hit and more gently (every hit flashing used to stack into a white screen); normal / finisher flashes toned down too
- CI 必杀截图修正：开场动画变长后，演示要等战斗 1.2 秒才放必杀，截图在那之前就拍了，所以看不到必杀；现在开场后立即释放并延后截图
  CI special screenshots fixed: with the longer intro, the demo fired the special after 1.2 s of battle and the shots were taken before that, so no special was visible; it now fires right after the intro and the shots wait for it

## 倒地起身 · 冲刺真正冲过去 · 专属换人动画 · Knockdowns, real dash-ins, signature tag-ins
- 倒地不再瞬间站起：连招打完对手没被接上时，会背部着地、弹一下、躺在地上（约 0.55 秒，期间无敌、不能行动），然后坐起 → 单膝跪地 → 站回架势；连招在倒地时结束
  No more instant stand-up: when a knockback isn't chained, the fighter lands on their back, bounces, lies there (~0.55 s, invulnerable, no actions), then sits up → kneels → rises into guard; the combo ends at the knockdown
- 前冲真正冲过去：以前双方距离的变化在画面上平分给两人，冲刺的人只走一半、对手原地滑过来；现在距离变化归于移动的一方——冲刺者冲完全程，被击飞者飞完全程，另一方原地不动，没人移动时整体缓慢回到场地中央
  Dashes actually travel: distance changes used to be split between both fighters (the dasher covered half while the opponent slid in); now the mover gets all of it — the dasher closes the whole gap, the knocked-back fighter flies the whole way, the other stays put; the pair drifts back to centre when nobody moves
- 专属换人动画（按角色招牌必杀）：陨石型从天而降砸出碎石；幻影型瞬移现身；星雨型带星光缓缓降落；花型在花瓣中飘落；突进型从身后冲刺入场；光束型原地气柱爆发；下场的角色不再淡出，而是带气流一跃离场
  Signature tag-ins (by each fighter's special): meteor drops from the sky in a rock burst; phantom blinks in; star rain descends in starlight; bloom floats down in petals; rush fighters dash in from behind; beam fighters power up in an aura pillar; the outgoing fighter leaps away in an aura trail instead of fading

## 拳头真正打到身上 · Fists actually connect
- 找到"打击不实"的根本原因：规则上双方在出拳时中心相距 1.6 米，而拳头加前冲只能伸出约 0.85 米，每一拳在画面上都离身体还差约半米——看起来像打空
  Root cause of "hits don't feel solid": the rules keep fighters 1.6 m apart (centre to centre) while trading blows, but a fist plus lunge reaches only ~0.85 m — on screen every punch stopped about half a metre short, reading as a whiff
- 近身连打时攻击方在画面上贴近到拳头距离（约 1 米），连打结束后回位；规则距离不变
  During a close-range strike / tap string the attacker closes to fist range (~1 m) on screen and steps back afterwards; the rule distance is unchanged
- 打击瞬间加入一帧白闪（日漫"打击帧"），终结一击加速度线；打击火花放大
  A one-frame white flash on impact (anime "hit frame"), speed lines on finishers, bigger hit sparks
- 新增 CI 截图：定格在第一拳并标出拳头到身体的实测距离，用于验证
  New CI screenshot: frozen on the first blow with the measured fist → body distance printed, to verify contact

## 打击更实、连招更快 · Solid hits, faster combos
- 连招加快：拳卡每击间隔 8–12 帧 → 6–8 帧，终结前停顿 6 → 4 帧，前摇 7 → 6 帧；一张 6 击拳卡约 1.2 秒 → 0.8 秒；气弹连发 7 → 5 帧
  Faster combos: strike blows 8–12 → 6–8 frames apart, finisher beat 6 → 4, startup 7 → 6; a 6-hit card ≈ 1.2 s → 0.8 s; blasts 7 → 5 frames apart
- 拳卡每一击的顿帧 2 帧 → 4 帧（新增"中"档），终结一击 5 → 6 帧，打中的瞬间能"停住"
  Strike blows freeze 2 → 4 frames (new medium tier), finishers 5 → 6 frames — each hit visibly lands
- 顿帧期间被打的一方沿受力方向快速震动（格斗游戏"打中了"的标志），随顿帧结束衰减
  During the hit stop the struck fighter vibrates along the blow (the fighting-game "it connected" cue), fading with the stop
- 每一击镜头冲击加强，并轻微推近视野；重击视野收缩更明显
  Stronger camera kick on every blow plus a small FOV push-in; heavy hits punch harder
- 每一击叠加一层低沉的肉体打击声，终结一击更重；震动反馈分 4 档（轻 / 拳击 / 终结 / 必杀）
  Every strike blow layers a low body thump under the punch (heavier on the finisher); haptics in 4 tiers (light / blow / finisher / special)

## 手感：输入延迟与帧率 · Feel: input latency and frame pacing
- 卡牌改为按下即出（以前是松手才出，每张卡多了 80–150 毫秒延迟），按下时球体有回弹反馈
  Cards fire on touch-down (they used to fire on release, adding 80–150 ms to every card), with a squash on press
- 连招中提前按下一张卡不再被吞：当前卡打出第一击后按下就会排队，在可衔接的第一帧自动出卡
  Pressing the next card early in a combo is never swallowed: once the current card's first hit lands, it queues and fires on the first chainable frame
- 滑动判定距离 30 → 22 点（瞬移时机更准）；蓄气判定 22 → 18 点
  Swipe threshold 30 → 22 pt (tighter vanish timing); charge slop 22 → 18 pt
- 发热降级不再使用 45 帧（45 帧在 60/120 Hz 屏幕上会抖动、手感发飘），改为保持 60 帧并降低分辨率 / 抗锯齿 / 特效
  The thermal tiers no longer drop to 45 fps (uneven frame pacing on 60 / 120 Hz screens reads as judder); they keep 60 and shed resolution / MSAA / effects instead

## 瞬移成功的奖励与博弈 · Vanish rewards and mind-games
- 普通瞬移（命中前 0.11–0.5 秒）：自己 +8 气、回复 2% 体力、反击量表 +1；对手出牌锁 0.45 秒（仍可轻击或反瞬移）
  Normal vanish (0.11–0.5 s before impact): +8 Ki, +2 % HP, +1 counter pip; the attacker's cards lock for 0.45 s (they can still tap or vanish back)
- 完美瞬移（命中前 0.11 秒内）：自己 +15 气、回复 4% 体力、返还 25 点瞬移量表、反击量表 +2；对手出牌和瞬移都被锁 0.8 秒并踉跄 0.35 秒（可以白打）
  Perfect vanish (within 0.11 s): +15 Ki, +4 % HP, 25 vanish refunded, +2 counter pips; the attacker's cards and vanish lock for 0.8 s and they reel for 0.35 s (a free punish)
- 反击量表（瞬移球下方 3 颗玻璃珠）：集满后下一次成功瞬移会自动绕到身后反击——重击打飞对手并开启自己的连击，量表清空
  Counter gauge (3 glass pips under the vanish sphere): when full, the next successful vanish counter-attacks automatically from behind — a heavy hit that knocks the opponent away and starts your combo; the gauge empties
- AI 瞬移成功后不再马上出卡：先停 0.3–0.7 秒博弈，再选择轻击 / 等待 / 延迟出卡 / 后撤；对手被反击或踉跄时才会快速追击。AI 自己挥空后也会先观察，再决定轻击或等待（或反瞬移）
  The AI no longer fires a card right after vanishing: it holds 0.3–0.7 s, then taps, waits, plays a delayed card or back-dashes; it punishes fast only when you're staggered or countered. After whiffing into your vanish it reads first, then taps, waits or vanishes back

## 真实录音音效 · Recorded sound effects
- 打击、气弹、光束、爆炸、蓄气、界面音效全部换成真实录音：来自 Kenney 的 Impact / Sci-fi / Interface 音效包（CC0 公共领域授权，可商用），每种音效 2–5 个不同录音轮流播放
  Hits, ki blasts, beams, explosions, charging and UI now use real recordings from Kenney's Impact / Sci-fi / Interface sound packs (CC0 public domain, commercial use OK), 2–5 different takes per effect in rotation
  - 轻拳 / 重拳：真实拳击打击声；腹击 / 掌击：闷沉的肉体打击声；气弹：大型能量射击声；电击：小型能量声；光束：持续的推进器轰鸣；爆炸：碎裂爆炸声；终极 / 击倒：低频爆炸；蓄气：能量场嗡鸣；卡牌 / 界面：清脆点击声
    Punches: real punch impacts; body blows / palms: muffled body hits; ki blasts: large energy shots; zaps: small energy shots; beams: sustained thruster roar; explosions: crunchy blasts; ultimate / KO: low-frequency explosions; charging: force-field hum; cards / UI: crisp clicks
- 挥拳风声和瞬移仍为合成（音效包里没有挥空声，滤波噪声的风声效果更自然）
  Swing whooshes and vanishes stay synthesized (the packs have no swing sounds; filtered noise reads naturally as air)

## 音效重做 · 必杀镜头稳定 · Sound redesign; steady special camera
- 音效全部重新合成（44.1 kHz）：每个音效由多层组成——瞬态咔哒声、音高下坠的主体、经过滤波的噪声尾音、低频冲击；使用带通 / 低通 / 高通滤波的白、粉、棕噪声和扫频振荡器，加软饱和让声音更有分量；每个音效生成 3 个变体轮流播放并带轻微随机音高，连击不再像机关枪
  All sound effects re-synthesised at 44.1 kHz from layers — transient click, pitch-dropping body, filtered-noise tail, sub thump — using filtered white / pink / brown noise, swept oscillators and soft saturation; 3 variants per sound, round-robined with a little random pitch so combos don't machine-gun
- 混音：短混响 + 压缩限幅，多个打击声叠加不再破音；16 个发声通道，满了才替换最早的声音，不会把刚响起的声音切掉
  Mix: short room reverb + compression / limiting so stacked hits don't clip; 16 voices, stealing only the oldest so fresh sounds are never cut
- 必杀 / 究极镜头：整个招式只用一个稳定的侧面镜头，从靠近施法者缓慢拉远到能看到目标，进出都用柔和的弹簧过渡；不再在特写、远景、受击方之间来回切换，也不再慢放跳变
  Special / ultimate camera: one steady side shot for the whole move that slowly dollies out from the attacker to include the target, with soft spring in / out — no more cutting between close-up, wide and defender shots, no time-scale jumps
- 位移类必杀（瞬身连打、陨石冲击）从一开始就用远景，不再中途切换；距离区间变化时镜头要稳定 0.6 秒才切换机位，必杀期间和结束后不切换
  Moving specials (phantom flurry, meteor leap) use the wide shot from the first frame; the rig changes distance zone only after the zone has held 0.6 s, never during or right after a special

## 动作手感：放慢出招、加入节奏与跟随 · Move feel: slower blows, rhythm and follow-through
- 分析：拳卡每击间隔只有 6 帧（0.1 秒），每个出招动画被压缩 1.2–1.5 倍，蓄力只剩约 3 帧，上一招还没收势下一招就开始；收招回到架势只有 0.06–0.10 秒；连击中每一下受击都在 0.02 秒内硬切；全身关节同一时刻到位；击打间隔完全均匀——这些叠加起来就是"太快、僵硬"
  Analysis: strike blows were only 6 frames (0.1 s) apart, so every blow clip was squeezed 1.2–1.5× (wind-up ≈ 3 frames) and cut before its follow-through; the return to guard took only 0.06–0.10 s; every inner hit reaction cut in within 0.02 s; all joints arrived at once; and the spacing was perfectly even — together: "too fast and stiff"
- 拳卡改为有节奏的间隔（8–12 帧交替），终结一击前多停 6 帧蓄势；出招前摇 7 帧；气弹连发间隔 7 帧
  Strike cards now follow a rhythm (8–12 frames, uneven) with a 6-frame beat before the finisher; 7-frame startup; blasts 7 frames apart
- 出招动画最多加速 1.5 倍，大多数招式按原速播放，蓄力和收势都完整
  Blow clips are sped up at most 1.5×; most play at normal speed with their full wind-up and follow-through
- 收招回架势改为 0.12–0.20 秒；连击中的普通受击切入放缓到 0.045 秒，击飞 / 倒地类仍然 0.02 秒硬切
  Settling back to guard takes 0.12–0.20 s; inner combo reactions cut in over 0.045 s, knockbacks / knockdowns stay a 0.02 s hard cut
- 加入跟随动作：头部、前臂、小腿比躯干和上臂稍晚到位，动作更连贯有弹性
  Follow-through: head, forearms and shins arrive a little after the torso and upper limbs, so poses flow

## 受击动作与打击一一对应 · 卡牌星辰碎裂 · Hit reactions that answer each blow; star-shatter cards
- 一张拳卡由多种打击组成，受击方现在用对应的多种受击动作接招：刺拳 / 直拳——头部从出拳一侧被打偏后仰；勾拳 / 回旋踢——身体被打得扭转；腹击 / 膝撞——弯腰护腹、膝盖发软；上勾拳 / 飞膝——下巴上扬、被打得踮起脚尖；劈拳 / 下劈腿——被砸得蹲伏下去；正蹬 / 掌击 / 冲撞——身体对折、踉跄后退两步
  A strike card is a string of different blows, and the defender now answers each with the matching reaction: jab / cross — head snapped back away from the fist's side; hook / roundhouse — twisted round; body blow / knee — doubled over, knees buckling; uppercut / flying knee — chin snapped up, lifted onto the toes; hammer fist / axe kick — crumpled down; push kick / palm / tackle — folded and staggering back two steps
- 受击方向跟随出拳 / 出腿的一侧，连击越长受击越猛烈；终结技按招式决定结局：下劈类砸倒在地、扫腿绊倒、直线类整个人被打飞、上挑类被击飞翻滚
  The reaction follows the side the blow came from and grows stronger through a long string; finishers decide the ending — downward blows slam to the ground, sweeps trip, straight blows blow the defender away flat, rising blows launch into a tumble
- 卡牌特效加强：可用的卡周围有星光环绕、球体发出呼吸光
  Stronger card effects: playable cards have stars orbiting them and a breathing glow
- 用完一张卡，液态玻璃球会星辰碎裂：白光一闪、冲击光环扩散、球体碎成带颜色的玻璃碎片和星星向外飞散、旋转、下落并消失
  Using a card shatters its Liquid Glass sphere into stars: a white flash, a spreading shock ring, and the sphere breaking into tinted glass shards and stars that fly out, spin, fall and fade

## 飞行与冲刺时整个人物倾斜 · Whole-body lean in flight and dashes
- 新增程序化倾斜：根据人物移动速度自动倾斜整个模型（以腰部为轴）——前冲 / 飞行时身体大幅前倾，横移时向移动方向侧倾，被击飞时上身后仰；进入动作时快速倾斜，结束后平缓回正。导入的模型同样生效
  Procedural lean: the whole model tilts from its speed (pivoting at the hips) — far forward when dashing / flying, banking into sideways moves, thrown back when knocked away; it leans in fast and settles smoothly. Works on imported models too
- 冲刺 / 爆冲期间强制保持各流派的飞行倾角（拳击 54°、踢技 60°、力量型 34°、武术 46°、舞者 63°）
  During lunges and bursts each style holds its flight tilt (boxer 54°, kicker 60°, brawler 34°, artist 46°, dancer 63°)
- 重新设计五种飞行姿势：一条贯穿头—脊—脚的动作线、左右肢体不对称、头部反向转动保持看向对手、四肢像受风阻一样拖在身后
  Five flight poses redesigned: one line of action from head through spine to trailing feet, asymmetric limbs, the head counter-rotated to keep eyes on the target, limbs trailing like drag

## 每张卡都有前冲 · 各流派的飞行 / 前冲 / 爆冲动作 · Every card lunges; per-style flight, lunge and burst
- 每打出一张卡都会先前冲：拳卡、气弹、必杀、究极、辅助卡都会向前冲出一段再回位，同时燃起气场、扬起冲击环
  Every card now opens with a forward lunge — strike, blast, special, ultimate and support — with an aura flare and a shock ring
- 按龙珠动画的"有限动画"做法制作动作：先下蹲蓄力（重心下沉、双拳收在胸前），再瞬间弹出到关键姿势，冲刺途中保持姿势不动，由气场和速度线表现速度
  Moves follow anime "limited animation": a coiled anticipation (centre of gravity down, fists at the chest), an explosive snap into the key pose, then the pose is held while the aura and speed lines carry the motion
- 五种流派各有专属飞行姿势：拳击——超人式单拳前伸；踢技——双臂后掠滑翔；力量型——双臂交叉护脸的肩撞冲锋；武术——忍者式前倾；舞者——双臂过头的螺旋俯冲
  Each of the five styles has its own flight pose: boxer — Superman fist forward; kicker — arms-swept glide; brawler — cross-guard shoulder charge; artist — ninja lean; dancer — arms-overhead corkscrew dive
- 远距离追击用"爆冲"：蓄力 → 爆发 → 保持飞行姿势冲到对手面前；近距离用"前冲"
  Long chases use the burst (coil → launch → held flight pose into the opponent); short ones use the lunge

## 击飞与追击冲刺 · Knockback and chase dash
- 参照龙珠的打击节奏：每张卡的最后一击把对手击飞——先高速飞出（带弧线和残光拖尾），落地时双脚擦地扬起尘土和碎石，再滑行恢复；必杀 / 究极击飞到远距离，拳卡 / 气弹到中距离
  Dragon Ball-style rhythm: the last hit of every card blows the opponent away — a fast launch on an arc with a streak trail, feet digging in on landing with dust and gravel, then a slide to recovery; specials / ultimates send them to long range, strikes / blasts to mid
- 击飞改为"快速弹出、缓慢停下"的曲线，距离感更强；画面上的距离压缩减轻，远近差别更明显
  Knockback now launches fast and slides to a stop; on-screen distance is less compressed so near and far read clearly
- 追击冲刺带气场：下一张拳卡会冲过去追击，角色全身燃起气焰，前方有破风罩，身后拖出气流和长速度线，地面掀起尘土，出发点爆开冲击环并照亮周围；前滑冲刺同样有气场
  Chase dash with an aura: the next strike card dashes in after the knockback — the fighter flares with aura, a bow shock in front, streams and long speed lines trailing behind, a dust wake on the ground, and a shock ring with a flash of light at the start; the swipe-forward dash gets the aura too
- 旧版战斗界面的连击点也改成小圆点 / Classic screen combo pips are round dots

## 横条全部换成液态玻璃球体 · Horizontal bars and cards become Liquid Glass spheres
- 取消所有横向长条（包括血条）：双方血量、气、瞬移量表、特殊量表、炸裂冲击、升龙倒计时、等级、旧版战斗界面的血量 / 魂量、结算等级，全部改为装着彩色液体的玻璃球
  Every horizontal bar is gone, HP included: both fighters' HP, Ki, vanish, unique gauges, Clash, Rising Rush timer, level, the classic battle screen's HP / soul and the results level are all glass spheres filled with coloured liquid
- 球体特效加强：前后两层流动液面、受伤时液体晃动、上升气泡、内发光与高光、受伤残留（白色液体缓慢下降）、低血量红色脉冲光环、满值发光
  Stronger sphere effects: two flowing liquid layers, the liquid sloshes on hits, rising bubbles, inner glow and specular highlights, a pale damage trail that drains slowly, a pulsing red ring when low, a glow when full
- 所有卡牌（拳卡、气弹、必杀、辅助、究极、组队）都换成带高光的彩色球体按钮：球体颜色 = 卡牌类型，中间是类型图标，左上玻璃小球显示气消耗，龙珠卡带星标，名字在球下方；不可用时变暗缩小
  All cards (strike, blast, special, support, ultimate, team) are glossy sphere buttons: colour = card type, type icon inside, Ki cost on a small glass badge, a star for orb cards, name below; unplayable cards dim and shrink
- 升龙的选择也是球体按钮 / Rising Rush choices are sphere buttons too

## 全面原生液态玻璃 · Native Liquid Glass everywhere
- 所有按钮改用系统原生液态玻璃按钮（`.glass` / `.glassProminent`）：战斗里的暂停、自动、主能力、升龙、援护、出牌，暂停菜单、养成、编辑器、模型鉴赏；原来点图块的地方都改成玻璃按钮；开启状态为纯白（像控制中心的开关）
  Every button is a native Liquid Glass button (`.glass` / `.glassProminent`): pause, auto, main ability, Rising Rush, tag-in, cards, pause menu, hub, editor, viewer; tappable tiles are glass buttons now; "on" states turn solid white like Control Center toggles
- 量表按控制中心滑块的样式：玻璃槽 + 白色填充（瞬移量表、炸裂冲击、升龙倒计时、援护头像血量环、等级条）
  Gauges follow Control Center sliders: glass track with a white fill (vanish, Clash, Rising Rush timer, bench HP rings, level bar)
- 需要颜色的地方都用球体：气（Ki）和特殊量表是装着彩色液体的玻璃球；血条末端的球体显示血量状态色；属性、颜色选择都是带高光的彩色球体；升龙的 7 颗龙珠充能后是金色高光球体
  Where colour is needed, spheres: Ki and unique gauges are glass spheres filled with coloured liquid; a sphere at the end of each HP bar shows its state colour; elements and colour swatches are glossy spheres; the 7 Rising Rush orbs become glossy gold spheres when charged
- 炸裂冲击、升龙选择面板都在原生玻璃上，选择项为原生玻璃按钮
  The Clash and Rising Rush panels sit on native glass, with native glass buttons for the choices

## 发热优化 · Keeping the phone cool
- 3D 渲染分辨率上限 2 倍（3 倍屏上像素减少约 55%，配合抗锯齿肉眼无差别）
  3D render resolution capped at 2× (about 55% fewer pixels on 3× screens, visually identical with anti-aliasing)
- 菜单界面（主页、编队、养成、编辑器）的 3D 背景改为 30 帧、轻量抗锯齿；战斗保持 60 帧
  Menus (home, team, hub, editor) render their 3D backdrop at 30 fps with lighter anti-aliasing; battles stay at 60
- 温控分级：根据系统温度状态和低电量模式自动降级——依次降低分辨率、抗锯齿、帧率（60→45→30）、动态模糊与泛光、天气粒子密度、特效光源数量；手机降温后自动恢复
  Thermal tiers: from the system thermal state and Low Power Mode, quality steps down automatically — resolution, anti-aliasing, frame rate (60→45→30), motion blur and bloom, weather particle density, number of effect lights — and recovers when the phone cools
- 天气粒子更省：雪、雨、火山灰、水花数量下调 / Leaner weather: fewer snow, rain, ash and splash particles

## 8 个战斗场景与更真实的背景 · 8 battle stages, more realistic backgrounds
- 新增 4 个场景：熔岩火山（发光熔岩裂缝、冒烟火山口、余烬与火山灰）、雪原山峰（雪松、雪顶山脉、飘雪）、雨夜废都（亮窗高楼、霓虹灯带、湿地面霓虹倒影、雨丝与地面水花）、云海神殿（大理石平台、云海、浮空岛、晨光与花瓣）
  4 new stages: Volcano (glowing lava cracks, smoking crater, embers and ash), Snowfield (pines, snow-capped peaks, snowfall), Rainy Neon City (towers with lit windows, neon strips, neon reflections on the wet ground, rain and splashes), Sky Temple (marble platform, sea of clouds, floating islands, sunrise and petals)
- 原有 4 个场景全面升级：月夜荒原（银河、月面纹理）、落日峡谷（低垂夕阳、层叠岩柱）、晶石湖岸（发光水晶柱、低雾）、古代遗迹（断柱、残墙、地面薄雾）
  The original 4 upgraded: Moonlit Wastes (milky way, textured moon), Sunset Canyon (low sun, layered buttes), Crystal Shore (glowing crystal spires, low mist), Ancient Ruins (broken columns and walls, ground mist)
- 每个场景：程序生成的天空（渐变、受光的噪声云层、太阳光晕 / 星空）、按地平线色调的远景雾（空气透视）、带大尺度色调变化的细节地面（不再看出重复贴图）、各自的光照与天气
  Every stage: a painted sky (gradient, sun-lit noise clouds, sun glow / stars), horizon-tinted depth fog (aerial perspective), detailed ground with large-scale tint variation (no visible tiling), its own lighting and weather
- 每场战斗随机一个场景 / Each battle picks a stage

## 必杀 / 究极光束重做 · Beam special & ultimate reworked
- 蓄力：手中能量球照亮角色，能量汇聚；究极技时周围碎石浮空环绕并带电颤动
  Charge: the energy ball lights the fighter as energy gathers; for ultimates the rocks around lift off and orbit, crackling
- 发射：冲击环沿光束飞向目标，两道光点螺旋缠绕光束留下拖尾，浮石被冲飞，光束下方的地面被掀起尘土与火花；究极技外层有脉动的能量鞘
  Fire: shockwave rings race down the beam, two motes spiral around it leaving trails, the floating rocks are blasted away and the ground under the beam is torn up; ultimates get a pulsing outer sheath
- 结束：光束收束消失，沿途留下焦痕；究极技在第一次爆炸后再来一次更大的爆炸和光柱
  End: the beam collapses and leaves scorch marks along its path; ultimates follow the first explosion with a second, bigger one and a pillar of light

## 更真实的特效与光效 · More realistic effects and lighting
- 特效会照亮世界：爆炸、命中、光束、能量弹、瞬移、必杀终结都会用自身颜色短暂照亮角色和地面，火光会闪烁着熄灭；光束持续照亮发射者和目标
  Effects light the world: explosions, hits, beams, ki blasts, teleports and special finishers briefly light the fighters and the ground in their colour (fire flickers as it dies); beams keep lighting the shooter and the target
- 真实的火与烟：程序生成的湍流噪声序列帧代替平滑光球——火球翻滚上升、由白热冷却成颜色再到暗红；烟雾受光照、缓慢翻卷上升并滞留
  Real fire and smoke: procedurally generated turbulent noise flipbooks instead of smooth glow balls — fireballs boil and rise, cooling from white-hot to colour to dark red; lit smoke rolls up and lingers
- 物理感：火花受重力下落并由白热冷却成余烬，爆炸抛出会弹跳的碎石，地面留下逐渐消退的焦痕
  Physicality: sparks fall under gravity and cool into embers, explosions throw bouncing rock debris and leave a fading scorch mark
- 光束内部能量沿光束流动，白热核心；接触点持续喷溅火花并冒烟
  Beams have energy flowing along them and a white-hot core; the contact point keeps spraying sparks and smoke
- 镜头：HDR 泛光只作用于真正过曝的光（能量核心、火花、被特效照亮的高光），不再让衣服发光；快速动作带轻微动态模糊
  Camera: HDR bloom only on truly over-exposed light (energy cores, sparks, effect-lit highlights), not on bright clothing; light motion blur on fast moves

## 新角色 ×4 与全新必杀演出 · 4 new fighters with brand-new specials
- 虚空·尼克斯（LL·紫）瞬影刺客：必杀「幻影镇魂曲」——在对手身边瞬移闪现，每一击都从不同方向（侧面、背后）切入，最后从空中踵落；成功瞬移后必定暴击，特殊量表自动闪避
  Void Nyx (LL · PUR), teleporting assassin: "Phantom Requiem" blinks around the opponent and strikes from a new angle every hit (side, behind), finishing with a heel drop from above; a successful vanish guarantees a crit, auto-evade gauge
- 风暴·洛克（UL·黄）雷霆重拳：必杀「陨星坠击」——蓄力后一跃冲出画面，如陨石般拳头朝下砸回对手，地面炸出陨坑与冲击环，随后连续重锤；霸体打击、反击量表、首次致命伤保留 1 HP
  Storm Rook (UL · YEL), thunder brawler: "Meteor Drop" leaps out of the arena and crashes back fist-first like a meteor (crater, shock rings), then hammers the opponent into the ground; super-armour strikes, counter gauge, survives one lethal hit
- 星枪·奥利安（LL·蓝）星辰远射：必杀「星陨枪雨」——举手召唤光之长枪环绕在对手上空，一挥手长枪依次坠落，最后一支巨枪终结；射击卡减耗、主能力把手牌全部变为射击卡
  Star Lancer Orion (LL · BLU), ranged: "Starfall Lances" raises a hand to summon a ring of light lances above the opponent; on the command they dive one per hit and a giant lance finishes; cheaper blasts, main ability turns the hand into blasts
- 翠林·艾薇（SP·绿）森灵治愈：必杀「繁花灵球」——双手高举凝聚越来越大的花之灵球，掷出后吞没对手连续爆发，最后绽放成大爆炸；全队治疗、全队增伤、换下时给队友气
  Verdant Ivy (SP · GRN), healer: "Bloom Sphere" gathers a swelling sphere of light and petals overhead, hurls it to engulf the opponent and blooms into an explosion; team heal, team damage boost, gives Ki when switching out
- 瞬移动画重做（尼克斯必杀、瞬身闪避、连打中段换位共用）：身体先收缩成一道竖线并闪白消失，原地留下发光残影向上拉伸消散，伴随内收光环与吸入火花；移动途中一道能量轨迹划过；在目标处光缝张开，身体从光缝中弹出（细线 → 过冲 → 回弹），同时闪光、地面冲击环、放射火花与轻微震屏。尼克斯的必杀连打改为慢动作，每一次瞬移都看得清
  Teleport animation rebuilt (shared by Nyx's special, the vanish dodge and mid-combo relocations): the body pinches into a vertical line and flashes out, leaving a glowing silhouette that stretches up and fades with an imploding ring and inward sparks; an energy trail flashes along the path; at the destination a slit of light opens and the body springs out (line → overshoot → settle) with a flash, ground shock ring, radial sparks and a small camera kick. Nyx's flurry now plays in slow motion so every teleport reads
- 每人都有专属究极技演出（同风格加强版）、动作风格与胜利动作；已有存档会自动解锁新角色，关卡敌人也会出现他们
  Each has an ultimate in the same style (bigger), their own move style and victory pose; existing saves unlock them automatically and they appear as stage enemies
- 新增 6 个动作：召唤举手、挥手号令、举球、掷球、陨石俯冲、陨坑重拳 / 6 new moves: sky summon, command, sphere lift, sphere throw, meteor dive, crater punch

## 打击卡：一击一个动作 · Strike cards: one move per hit
- 新增 5 个打击动作：锤拳、转身肘击、飞膝、转身后踢、低扫踢；每种动作风格都有 8 个以上不同招式，一张 6–8 段的打击卡每一击都是不同动作、绝不重复，最后一击为终结技
  5 new strikes (hammer fist, spinning elbow, jumping knee, spinning back kick, low kick); every style has 8+ distinct blows, so each hit of a 6–8 hit card is a different move, ending in a finisher
- 连打逐段加强：挥击残影、击退和震屏一击比一击大，终结前一拍顿帧 / The rush builds: each hit's smear, shove and shake grow; a beat of hit-stop before the finisher
- 新招式各有对应的受击反应（腹部、旋转、砸地）/ New strikes have matching hit reactions

## 每个角色不同的胜利动画 · A victory animation per fighter
- 新增 11 种胜利动作：举拳、气爆、抱臂、指向镜头、转身回眸、抱拳行礼、升空上勾拳、悬浮冥想、撩发叉腰、旋转摆姿势、高踢收势
  11 victory animations: fist raise, ki burst, arms crossed, point, turn away, salute, sky punch, meditate, hair flip, twirl, kick finish
- 克洛斯气爆、瑟菲悬浮冥想、凯升空上勾拳、诺瓦指向镜头、岚旋转摆姿势、塞拉撩发叉腰；其他角色按自身自动分配不同动作
  Kross ki burst, Sephi meditate, Kai sky punch, Nova point, Lan twirl, Sera hair flip; every other fighter gets its own automatically
- 自建角色可在编辑器里选胜利动作；模型鉴赏新增「胜利」分类可逐个预览 / Custom fighters pick theirs in the editor; the viewer has a Victory category

## 新建角色 · Create your own fighter
- 养成中心新增「新建」页：设定名字、称号、属性、稀有度（SP / LL / UL）、定位（均衡 / 近战 / 远程 / 坚韧 / 辅助）、动作风格（含灵舞系）、外观模板，实时预览面板与卡组
  New "Create" tab: name, title, element, rarity, role, move style (incl. Dancer) and look template, with a live stats & deck preview
- 每个自建角色都能导入自己的 3D 模型（GLB / FBX / USDZ / Tripo zip），没导入时用外观模板；自动生成平衡的卡组、必杀、究极技、主能力、特殊量表
  Import your own 3D model per fighter (or use the look template); a balanced deck, special, ultimate, main ability and gauge are generated automatically
- 创建后可以加入编队出战、升级升星、佩戴装备；可编辑、删除 / Use them in teams and battles, level them up, equip them; edit or delete anytime

## 模型鉴赏 · Model viewer
- 动作面板重做为液态玻璃分类面板：基础 / 打击 / 灵舞 / 射击 / 必杀 / 移动 / 受击 / 待机，共约 80 个动作，包含所有新动作
  Rebuilt move panel in Liquid Glass with 8 categories and ~80 moves, including every new one

## 所有角色都能自定义模型 · Custom models for every fighter
- 修复：用 zip 导入的模型被误判为「内置模型」、不能移除的问题（系统路径 /private/var 与 /var 不一致）
  Fixed: zip-imported models were mistaken for built-in ones and couldn't be removed (/private/var vs /var path mismatch)
- 内置模型（塞拉、岚）现在也能移除，移除后变回程序化模型，并可一键「恢复内置模型」
  Built-in models (Sera, Lan) can now be removed too, falling back to the procedural fighter, with a one-tap "Restore built-in"
- 每个角色都可以导入 / 替换 / 移除模型 / Every fighter can import, replace or remove a model

## 待机动作 · Idle flourishes
- 站着不动几秒后随机播放待机动作（主页、模型鉴赏、战斗间隙），任何出招都会立刻打断
  After a few seconds in guard a random idle flourish plays (home, viewer, battle lulls); any move interrupts it
- 通用帅气组：扭脖子、拳掌对撞、空挥连拳、勾手挑衅「来啊」、蓄力握拳 / Cool set: neck roll, fist-into-palm, shadow-boxing burst, "come on" beckon, power flex
- 塞拉、瑟菲另有魅力组：撩发、单手叉腰摆胯、伸懒腰、转身摆姿势、抱臂抬下巴（岚的 Q 版模型只用通用组）
  Sera and Sephi also get a confident set: hair flip, hand-on-hip sway, stretch, twirl into a pose, arms crossed (Lan's chibi model keeps the cool set)
- 模型鉴赏新增「待机动作」按钮；每个角色用哪组在 MoveSets.swift 里配置 / Viewer has an "Idle pose" button; sets are configured in MoveSets.swift

## 直接导入 zip · Import zip directly
- 「角色」页导入模型时可直接选 Tripo 等导出的 .zip：自动解压，找到里面的 .fbx / .glb / .gltf / .usdz，并把贴图一起放进该角色的模型文件夹，贴图能正确显示
  The Fighters screen import now accepts .zip (e.g. Tripo FBX exports): unpacked automatically, the model (.fbx / .glb / .gltf / .usdz) and its textures are kept together so textures show up
- 自带 zip 解压（支持普通压缩和不压缩），跳过 Mac 生成的 __MACOSX 文件；zip 里没有模型或文件损坏会给出提示，不会闪退
  Built-in unzip (deflate and stored), skips __MACOSX; a zip without a model or a corrupt file shows an error instead of crashing

## 灵舞系动作 · Dancer move set
- 新动作风格「灵舞系」：侧身轻盈站姿；掌击、新月踢、转身勾踢、剪刀腿；空翻踢击飞、旋转下劈终结；单手轻弹 / 旋身甩出射击；低身滑步冲刺、侧空翻闪避（参考跆拳道、武术、卡波耶拉的运动风格）
  New "Dancer" style: side-on light stance; palm flicks, crescent / spinning hook / scissor kicks; flip-kick and heel-drop finishers; flick and twirl blasts; slide dash and side-flip dodge
- 专门的动作配置文件 MoveSets.swift：按角色指定动作风格与站姿，改一行即可给任何角色换套动作；默认塞拉、岚、瑟菲使用灵舞系
  Dedicated move configuration (MoveSets.swift): assign a style and stance per fighter in one line; Sera, Lan and Sephi use Dancer by default

## 支持 FBX 模型导入 · FBX model import
- 新增 FBX（二进制 / ASCII）导入：骨骼层级、蒙皮权重、材质与贴图（内嵌或放在同目录）都会转换，Mixamo / AccuRIG 骨骼自动套用全部招式
  FBX (binary / ASCII) import: hierarchy, skin weights, materials and textures (embedded or next to the file); Mixamo / AccuRIG rigs get every move automatically
- 「角色」页导入模型时可直接选 .fbx；随包模型也可以放 `<角色id>.fbx` / In-app import accepts .fbx; bundled models can be `<fighter id>.fbx`
- 使用开源 ufbx 库（MIT）在手机上直接解析，无需联网转换 / Parsed on device by the open-source ufbx library (MIT), no conversion service

## iOS 原生液态玻璃 · Native Liquid Glass HUD
- 战斗 HUD 全部改用 iOS 26 原生液态玻璃：卡牌（按卡种着色、按下有原生回弹）、血条面板、气力环、暂停菜单、视角面板、养成界面；iOS 26 以下自动用毛玻璃
  The whole battle HUD now uses native iOS 26 Liquid Glass (cards tinted by kind with native press response, panels, Ki ring, pause menu, camera panel, progression); frosted glass below iOS 26
- 瞬移能量槽：卡牌上方一整条显眼的玻璃槽，满槽发光并显示「可瞬移」/ Vanish gauge: a full-width glass bar above the cards that glows and reads READY when full
- 炸裂冲击 / 升龙冲击：电影黑边、白闪、速度线；拼招能量条和升龙四选一改为液态玻璃大浮层（四张玻璃卡 + 倒计时）
  Clash / Rising Rush: letterbox bars, white flash, speed lines; the clash bar and the Rush 4-card choice are large Liquid Glass overlays with a countdown

## 瞬移后的攻防 · Post-vanish reads
- 被瞬移闪开的一方不再被定住：约 0.45 秒内不能出卡，但可以点击普攻或再次瞬移，接下来看双方反应
  The attacker who whiffs into a vanish is no longer frozen: no cards for ~0.45 s, but taps and vanishes still work
- 克制关系：点拳打断拳卡起手；拳卡近身打断射击起手；射击霸体拳卡不怕气弹、但仍会被点拳打断；瞬移闪开一切；双方同时出拳卡 → 炸裂冲击
  Reads: a tap beats a strike card's startup; a strike card up close beats a blast startup; blast-armored strikes ignore ki blasts but a tap still stops them; a vanish beats everything; two strike cards → clash
- 打断时弹出「点拳打断！」「拳卡打断！」提示 / "TAP INTERRUPT!" / "STRIKE INTERRUPT!" callouts

## 连招节奏（按原作）· Combo rhythm (as in the source game)
- 打击卡每张 6 / 7 / 8 段不等；每张卡打完双方被击退分开到中距离
  Strike cards are 6, 7 or 8 hits; every card ends with the fighters knocked apart to mid range
- 0.5 秒内按下一张卡：冲刺回去继续连击（连击修正累计）；超过 0.5 秒对手恢复，算新连招
  Press the next card within 0.5 s to dash back in and continue the combo; later it starts a new combo

## 炸裂冲击 · 升龙冲击 · 进攻提示 · Clash, Rising Rush, attack warning
- 炸裂冲击：双方拳头相抵、低角度环绕镜头，撞击点能量球脉动并不断扩散冲击环；结算时能量球爆炸，胜者上勾拳击飞败者
  Clash: fists locked, low orbiting camera, a pulsing energy sphere pumping shock rings; it detonates and the winner uppercuts the loser away
- 升龙冲击：蓄力光柱 → 飞踢突进 → 猜卡期间持续乱打（残影弧 + 火花）→ 两名队友现身三人齐射光束 → 爆炸；猜中则防守方架住并双掌弹飞对手
  Rising Rush: power-up pillar → flying-kick dash → nonstop flurry while guessing → both teammates appear and all three fire → explosion; a correct guess catches and palms the attacker away
- 敌方进攻提示：更大的「!」、屏幕边缘红色闪烁，并提示「左右滑动 瞬移闪避」或「闪避槽不足 · 点头像援护」
  Incoming attack: bigger "!", pulsing red screen edges and a hint (swipe to vanish / tap a teammate to cover)

## 必杀技连击修正 · Specials in combo scaling
- 必杀技、究极技在连招中使用时同样按卡序 + 连击数修正（已加测试验证）；升龙冲击的终结一击现在也算作连招的下一张卡
  Specials and ultimates used mid-combo take both scaling layers (now covered by tests); the Rising Rush finish also counts as the combo's next card

## 长连击伤害衰减 · Long-combo falloff
- 第二层修正：连击前 10 击不衰减，之后每多 1 击伤害再 ×0.975（最低 3%），与卡序修正叠加：99 连击时每击只剩约 5% 伤害
  Second layer: after 10 hits each extra hit deals ×0.975 more (floor 3%), on top of the card table — about 5% per hit at 99 hits
- 连击数下方的「伤害修正」显示两层叠加后的实际百分比 / The DMG % under the combo counter shows both layers combined

## 连击伤害修正 · Combo damage scaling (shown)
- 同一套连招里每张卡的伤害按出卡顺序递减：第 1 张 100% → 95% → 85% → 75% → 65% → 第 6 张起 50%；对手脱离硬直后重置
  Damage per card in one combo: 100% → 95% → 85% → 75% → 65% → 50% from the 6th card; resets when the opponent recovers
- 连击数下方实时显示当前「伤害修正 xx%」，越低越红 / The current "DMG xx%" is shown under the combo counter, turning red as it drops

## 粒子特效开关 · Particle effects toggle
- 主页右上角（✨ 按钮）和战斗暂停菜单新增「粒子特效：开 / 关」：关闭后不再生成火花、烟尘、气焰、场地余烬等全部粒子，光束、气弹等招式本体保留；设置自动保存
  New "Particles: On / Off" switch (home ✨ button and battle pause menu): turns off every particle effect (sparks, smoke, dust, auras, embers) while keeping beams and ki blasts; saved

## 卡牌动作再升级 · Card moves, round 2
- **打击卡**：每一击都有挥击残影弧，对手被一拳拳打退、己方步步逼近；第 3 击后瞬身换到对手另一侧继续连打；最后一击残影更大并把对手打飞
  Strike cards: swing smear on every hit, momentum (defender driven back, attacker steps in), a vanish to the other side mid-rush, bigger finisher smear
- **射击卡**：左右手交替连射，最后双手重炮；气弹向两侧划弧再追踪命中，不再直线飞
  Blast cards: alternating left/right volleys with a two-handed heavy finale; ki blasts curve out to the sides and home in
- **特殊卡（绿卡）**：下蹲握拳→展臂爆发的蓄力动作，配光柱、地面冲击环和拉伸
  Support cards: crouch-and-flex power-up with a light pillar, ground ring and stretch

## 自定义视角 · Custom camera view
- 战斗中点「暂停 → 自定义视角」：距离、高度、左右、视野四个滑杆，拖动时实时预览战斗画面 / Pause → Camera view: distance, height, side and FOV sliders with live preview
- 预设：默认 / 近景 / 远景 / 越肩 / 俯视，一键恢复默认；可关闭命中震屏；设置自动保存 / Presets (Default, Close, Wide, Shoulder, High), reset, screen-shake toggle; saved automatically

## 人物居中 · Player centered
- 己方人物站在屏幕正中（全身、卡牌上方），敌人在中央略偏右的后方 / Your fighter now stands at screen center (full body, above the cards); the opponent sits just right of center behind

## Q 版模型缩小 · Chibi model smaller
- 岚（Q 版模型）在战斗中缩小到 72%，站在前面不再挡住敌人 / Lan's chibi model is drawn at 72% in battle so it no longer blocks the opponent

## 必杀技加强 · Specials punched up
- 光束型必杀（瑟菲、诺瓦、塞拉）：两段蓄力（下沉收手 → 蓄紧抬身），能量球变大，地面两圈冲击波；双掌爆发推出带后坐滑退；光束先冲出再变粗并持续脉动，结束时命中点爆炸
  Beam specials: two-stage charge, growing energy orb, ground shock rings; explosive two-palm release with recoil; beam shoots out, swells and pulses; explosion at the end
- 突进型必杀（克洛斯、凯、岚）：蓄力后瞬身冲到对手面前，每段命中一个加速打击动作并留残影，最后上勾拳击飞（究极技为双拳砸击）加爆炸
  Rush specials (Kross, Kai, Lan): power-up, vanish-dash in, a blurred flurry with afterimages, launching finisher + explosion
- 必杀特写改为侧面机位，双方都不会挡住镜头 / Special close-up is now side-on so neither fighter blocks the lens
- 究极技：更大的能量球、更粗的光束、更强的震屏 / Ultimates: bigger orb, thicker beam, stronger shake

## 打击卡 6 段连打 · 6-hit strike cards
- 参照龙珠激战传说录屏：每张打击卡改为 6 段快速连打（间隔约 0.1 秒），最后一段为终结技击飞
  Per the DBL footage: every strike card is now a 6-hit rush (~0.1 s apart), the last hit a launching finisher
- 每段动作自动加速对齐命中帧，保证每一拳都打到位 / Each hit's animation is sped up to land exactly on its impact frame

## 动作全面加强 · Every move punched up
- 所有出招自动加三层处理：蓄力更深（拉开幅度 +30%、重心下沉后撤）→ 命中帧过冲（姿势再推 18%、身体前冲）→ 回落到收招并延长随势动作
  Every attack: deeper anticipation (+30% wind-up, weight sinks back) → impact overshoot (+18% past the pose, body lunges) → settle + longer follow-through
- 命中瞬间加挤压拉伸（沿出招方向拉长 12%）/ Squash & stretch on the impact frame
- 所有受击动作首帧更猛并被打退 / Every hit reaction snaps harder and is shoved back

## 己方人物完整显示 · Full-body player view
- 镜头后退到 7.2 米、抬高到 3.2 米向下俯视：己方全身站在画面中间偏左、四张卡牌上方，敌人在右上 / Camera pulled back and up: your whole fighter stands center-left above the cards, opponent upper-right

## 对战界面 · Battle HUD (DBL layout)
- 按龙珠激战传说的布局重做：左上计时，顶部斜切长血条（绿→黄→红），右侧竖排敌方头像与待命敌人（各带血条）
  Rebuilt to the DBL layout: timer top-left, slanted enemy HP bar across the top, enemy + reserves stacked down the right edge
- 右侧竖排 7 颗升龙珠、主能力按钮；左侧竖排己方队友；底部左下己方头像 + 长血条，圆形气力环 + 数字，4 张倾斜卡牌
  Rising Rush orbs down the right, teammates down the left, player portrait + long HP bar at the bottom, round Ki gauge, slanted cards

## 待命敌人血量 · Reserve enemy HP
- 敌方血条下方改为待命敌人卡片：头像、属性色圈、血条和百分比，被击倒显示 KO / Reserve enemies now show portrait, element ring, HP bar and %, KO when down

## 关卡推进 · Stage progression
- 修复「出战」一直是第 1 关：新战斗胜利后关卡 +1，主页和编队页显示当前关卡 / Fixed Battle always showing Stage 1: wins now advance the stage
- 敌人等级与星级随关卡提升（第 1 关 Lv.20 → 第 10 关约 Lv.800 → 最高 Lv.5000），每关阵容固定，编队页可预览 / Enemies scale with the stage; line-up previewed in Team
- 胜利奖励随关卡增加；旧存档自动从第 1 关开始 / Rewards scale with the stage; older saves start at Stage 1

## 镜头稳定 · Steadier camera
- 镜头固定在己方身后左侧的机位，不再随侧滑/瞬移绕着角色转 / Camera rig stays behind-left of the player; side-steps and vanishes no longer swing it around
- 去掉连击时甩到侧面、被连击时拉远的机位切换，以及瞬移 120° 硬切 / Removed the combo side-swing, the guard pull-back swing and the 120° vanish cut
- 震屏改为平滑低频摆动并设上限，普通命中不再推镜头；跟随更柔和 / Smooth, capped shake; only heavy hits nudge the camera; softer follow

## v2 阶段 4 · Phase 4 — 演出与养成闭环 / Cinematics & progression loop
- 主能力：按角色解锁时间（15–25 秒）发动，抽究极技并附带回血/回气/清增益/全手牌转射击等效果 / Main abilities draw the ultimate
- UL 开场 2.5 秒环绕运镜与气场爆发；LL/UL 究极技击倒最后一人触发 LEGENDARY FINISH / UL intro and Legendary Finish
- 主页「出战」进入新养成中心：编队（队长 + 3 人、难度）、角色（升级/升星/3 槽装备、UL 陀螺仪立绘）、装备洗练（安全升级）/ New progression hub
- 存档保存为 UserSaveData.json；战斗按等级/星级/Z 能力/装备计算面板，胜利掉落经验书、星魂、洗练石与装备 / JSON save + rewards

## v2 阶段 2 · Phase 2 — 3D 镜头、冲刺与受击 / Camera, dashes, hitstun
- 新镜头控制器：弹簧阻尼平滑；越肩 48° / 前冲广角 56° + 速度线 / 瞬移 120° 反打切镜 / 必杀仰拍特写 38° / Spring-damped camera with dash, vanish-cut and close-up shots
- 受击分级：轻受击 0.30s、连击受击 0.47s、重击飞 0.67s + 空中受身；霸体白闪；眩晕与麻痹 / Light, combo, heavy hitstun with air recovery; armor flash; stun & paralysis
- 前冲 0.28s（可用卡取消），后撤带 0.15s 收招硬直；浮空待机；瞬移三层残影 / Forward dash cancel, back-dash recovery, hover idle, 3-layer afterimages

## v2 阶段 3 · Phase 3 — 进阶连击与特殊量表 / Advanced combos & unique gauges
- 输入缓冲 0.25s、侧滑连（≤0.42s：+8 气、闪避+10%、抽卡加速）、聚气连（+15 气）、主动断连（>0.45s）/ Input buffer, side-step & charge-step combos, drop combo
- 四种特殊量表：攻击爆发（凯）、自动闪避（瑟菲）、受击反制（克洛斯，每局 3 次）、形态充能超载（诺瓦）/ 4 unique gauges
- 拼招对决：双方打击卡相撞，3 秒 0–999 能量条点击锁定，高分者免费追击 / Strike clash bar
- 升龙冲击：集满 7 珠，命中后 4 选 1 猜卡，猜错吃终结技、猜中弹反 / Rising Rush 1-of-4 guess

## v2 阶段 1 · Phase 1 — BattleCore 数据层 / Data layer
- 新阵容 6 人：克洛斯 UL 红 · 瑟菲 UL 蓝 · 凯 LL 紫 · 诺瓦 LL 黄 · 岚 SP 绿 · 塞拉 SP 光 / New 6-fighter roster (2 UL, 2 LL, 2 SP)
- 等级 1–5000、星级 1–14、Z 能力 I–IV、队长规则、UL 极限能力 / Levels, stars, Z abilities, leader rules, Ultra ability
- 10 件装备模板，3 词条、绿/金/红珠、B→神 评级、安全重铸 / 10 equipment templates, beads, grades, secure reforge
- 分层伤害公式 + 连击递减 100/95/85/75/65/50% / Layered damage formula + combo decay
- JSON 存档 / JSON save data

<!-- 每次发布时，本文件内容会作为「更新说明」出现在 GitHub Release 页面顶部。 -->

### 换人回来了 · Tag switching is back
- 战斗界面卡牌上方有 2 个队友头像（显示血量环、属性色、冷却秒数），点一下换人，冷却 10 秒
  Two teammate portraits above the cards (HP ring, element color, cooldown). Tap to switch; 10 s cooldown
- **援护换人 Cover change**：被连击时点头像，队友冲进来交叉双臂格挡，打断对手连招
- **特殊援护 Special cover**：凯（打击援护）/艾格（射击援护）在对应招式打来时换上，会把对手直接击退到远距离（每套连招一次）
- 岚离场时为队友 +25 气力；AI 血量低于 35% 也会换人

### 气力与视角 · Ki & camera
- **气力一直自动恢复**（每秒 8 点，被打、出招时也恢复）；长按聚气每秒 32 点
  **Ki now recovers all the time** (8/s, also while attacking or being hit); holding to charge gives 32/s
- **视角更接近龙珠激战传说**：画面上的距离压缩一半，双方都更大；镜头在角色背后 2.2 米、偏左、胸口高度，视野收窄
  **Camera closer to DBL**: on-screen distance halved so both fighters look bigger; camera 2.2 m behind, slightly left, chest height, narrower FOV

### 修复 · Fixes
- **v3.1.49 / v3.1.50 是坏包，请不要安装**（编译失败但仍被打包）。本版修复了编译错误，并加强了发布检查：只有完整编译成功、可执行文件存在时才会发布
  **v3.1.49 / v3.1.50 were broken builds — please don't install them.** Fixed, and releases now require a successful build

### 震动开关 · Vibration toggle
- 首页右上角新增震动按钮；战斗暂停菜单里也可以开关。关闭后整个游戏都不再震动
  New vibration button on the home screen and in the battle pause menu

### 聚气动画重做 · New power-up
- 新姿势：双脚大开、拳头收在腰间、挺胸，身体微微颤抖，每 0.6 秒爆发一次
- 气场改为沿身体快速上升的细亮光束 + 脚下脉动光圈，不再是「水滴」粒子

### 画面 · Presentation（参考龙珠激战传说实机录像 / learned from DBL footage）
- 镜头：对峙时在角色背后偏左；近身连击时切到 3/4 侧面并贴近
- 右侧大号斜体连击数；加粗描边伤害数字；左上角状态提示；瞬身青色光环；紫色夜空场景
