// Step — 移動・壁・ドア・NPC 近傍の幾何(純粋)。部屋の中身は Scene.Room から毎回導く。

mod Step {

    pub def speed(): Float64 = 150.0

    /// 話しかけられる距離(足元中心どうし)。
    pub def talkRange(): Float64 = 60.0

    /// 軸別に動かして壁ずりさせる(壁に刺さった軸だけ戻す)。
    /// 開始時から壁に埋まっているとき(spawn/at の書き損じ)は判定を外して歩かせる。
    pub def move(input: Vec2.Vec2, dt: Float64, room: Scene.Room, flags: Set[String], pos: Vec2.Vec2): Vec2.Vec2 =
        let v = velocity(input);
        let walls = solids(room, flags);
        if (hitsAny(pos, walls))
            { x = pos#x + v#x * dt, y = pos#y + v#y * dt }
        else {
            let tryX = { x = pos#x + v#x * dt, y = pos#y };
            let afterX = if (hitsAny(tryX, walls)) pos else tryX;
            let tryY = { x = afterX#x, y = afterX#y + v#y * dt };
            if (hitsAny(tryY, walls)) afterX else tryY
        }

    /// 入力を速度にする。斜めは長さを 1 に整えるので、まっすぐと同じ速さで歩く。
    def velocity(input: Vec2.Vec2): Vec2.Vec2 =
        let len = Vec2.length(input);
        if (len > 1.0) { x = input#x / len * speed(), y = input#y / len * speed() }
        else { x = input#x * speed(), y = input#y * speed() }

    /// プレイヤーが重なっているドア(遷移先と着地点)。フラグ付きのドアは開くまで対象外。
    pub def doorAt(room: Scene.Room, flags: Set[String], pos: Vec2.Vec2): Option[{ goto = String, at = Vec2.Vec2 }] =
        room#entities |> List.findMap(e -> match e {
            case Scene.Entity.Door(d) =>
                if (doorOpen(d#flag, flags) and overlaps(playerBox(pos), { x = d#x, y = d#y, w = d#w, h = d#h }))
                    Some({ goto = d#goto, at = d#at })
                else None
            case _ => None
        })

    /// ドアが開いているか(flag 無しは常に開いている)。
    pub def doorOpen(flag: Option[String], flags: Set[String]): Bool =
        match flag {
            case None    => true
            case Some(f) => Set.memberOf(f, flags)
        }

    /// 小物が現れているか(flag 付きは立つまで存在しない。無しは最初から有る)。
    pub def propShown(flag: Option[String], flags: Set[String]): Bool =
        match flag {
            case None    => true
            case Some(f) => Set.memberOf(f, flags)
        }

    /// プレイヤーが重なっている調べられる場所(cx/cy はヒント吹き出し用の中心)。
    pub def nearbySpot(room: Scene.Room, flags: Set[String], pos: Vec2.Vec2):
            Option[{ cx = Float64, cy = Float64, dialog = String }] =
        room#entities |> List.findMap(e -> match e {
            case Scene.Entity.Spot(s) =>
                // until のフラグが立った spot は用済み(調べる判定ごと消える)。
                if (spotDone(s#until, flags)) None
                else if (overlaps(playerBox(pos), { x = s#x, y = s#y, w = s#w, h = s#h }))
                    Some({ cx = s#x + s#w / 2.0, cy = s#y + s#h / 2.0, dialog = s#dialog })
                else None
            case _ => None
        })

    def spotDone(until: Option[String], flags: Set[String]): Bool =
        match until {
            case None    => false
            case Some(f) => Set.memberOf(f, flags)
        }

    /// 話しかけられる距離にいる NPC(いちばん近い 1 人)。
    pub def nearbyNpc(room: Scene.Room, pos: Vec2.Vec2):
            Option[{ x = Float64, y = Float64, name = String, dialog = String, sprite = String }] =
        room#entities
            |> List.filterMap(e -> match e {
                case Scene.Entity.Npc(n) => {
                    let d = Vec2.length(Vec2.sub({ x = n#x, y = n#y }, pos));
                    if (d <= talkRange()) Some((d, n)) else None
                }
                case _ => None
            })
            |> List.sortBy(entry -> fst(entry))
            |> List.head
            |> Option.map(entry -> snd(entry))

    // ── 部屋の固い物(壁・当たりのある小物・NPC) ──

    type alias Box = { x = Float64, y = Float64, w = Float64, h = Float64 }

    def solids(room: Scene.Room, flags: Set[String]): List[Box] =
        room#entities |> List.filterMap(e -> match e {
            case Scene.Entity.Wall(w) => Some({ x = w#x, y = w#y, w = w#w, h = w#h })
            case Scene.Entity.Prop(p) =>
                // まだ現れていない小物は当たりも無い。
                if (propShown(p#flag, flags))
                    propSolid(p#shape) |> Option.map(s -> centered(p#x, p#y, s#x, s#y))
                else None
            case Scene.Entity.Npc(n)  => Some(centered(n#x, n#y, 18.0, 16.0))
            case Scene.Entity.Door(d) =>
                // 鍵のかかったドアは壁扱い(通り抜けて部屋の外に出られないように)。
                if (doorOpen(d#flag, flags)) None
                else Some({ x = d#x, y = d#y, w = d#w, h = d#h })
            case Scene.Entity.Spot(_) => None
        })

    /// 小物の当たり寸法(None は踏める)。View の見た目と揃えてある。
    /// Scene.propShapes に shape を足したら、踏める物でもここに明示で 1 行足す。
    pub def propSolid(shape: String): Option[Vec2.Vec2] =
        match shape {
            case "table"    => Some({ x = 56.0, y = 34.0 })
            case "counter"  => Some({ x = 44.0, y = 28.0 })
            case "crate"    => Some({ x = 26.0, y = 26.0 })
            case "plant"    => Some({ x = 18.0, y = 16.0 })
            case "lamp"     => Some({ x = 10.0, y = 8.0 })
            case "trashcan" => Some({ x = 18.0, y = 20.0 })
            case "bag"      => Some({ x = 20.0, y = 12.0 })
            case "rug"      => None   // 敷物は踏める
            case "window"   => None   // 窓は壁面の飾り(壁が既に固い)
            case "coin"     => None   // 飾り
            case _          => None
        }

    def playerBox(pos: Vec2.Vec2): Box =
        let s = Chara.bodySize();
        centered(pos#x, pos#y, s#x, s#y)

    def centered(cx: Float64, cy: Float64, w: Float64, h: Float64): Box =
        { x = cx - w / 2.0, y = cy - h / 2.0, w = w, h = h }

    def hitsAny(pos: Vec2.Vec2, boxes: List[Box]): Bool =
        let me = playerBox(pos);
        boxes |> List.exists(b -> overlaps(me, b))

    def overlaps(a: Box, b: Box): Bool =
        a#x < b#x + b#w and b#x < a#x + a#w and a#y < b#y + b#h and b#y < a#y + a#h

    def fst(pair: (a, b)): a = let (x, _) = pair; x
    def snd(pair: (a, b)): b = let (_, y) = pair; y
}
