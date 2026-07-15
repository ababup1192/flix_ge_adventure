// View — 部屋(床・壁・小物・NPC・プレイヤー)と UI を重ねる(純粋)。
// 部屋の中身は Scene.Room の宣言から毎フレーム作り直すだけで、ここに状態は無い。

mod View {

    pub def frame(ctx: App.ViewCtx, world: World.World): List[Render.PlacedItem] =
        let room = World.currentRoom(world);
        List.flatten(
            floor(room)
            :: (room#entities |> List.flatMap(e -> entity(world#sprites, world#flags, e)))
            :: CharaSprite.drawName(world#sprites, "player", world#player, world#facing)
            :: shade(room)
            :: talkHint(ctx#atlas, world)
            :: UiRender.itemsWith(_ -> ctx#atlas, _ -> None, world#ui, ctx#visible#size)
            :: invIcons(world)
            :: NovelKit.body(ctx#atlas, world#kit)
            :: TextDraw.errorBanner(ctx#atlas, world#docError)
            :: Nil)

    /// 床: 部屋の宣言色 + 薄い横縞のディザ模様(従来の見た目)。ブラウン管らしさ
    /// (RGB サブピクセル + 走査線)は各ドットに乗算で作用するポストプロセスの領分 —
    /// エンジンの画面効果パス(計画中)で入れる。
    def floor(room: Scene.Room): List[Render.PlacedItem] =
        ({ at = { x = 0.0, y = 40.0 },
           item = Render.box({ x = 640.0, y = 360.0 }, room#floor, 0)
               |> Render.striped({ color = Palette.black(), alpha = 0.22f32,
                                   width = 1.0, period = 6.0, dir = 1 }) }) :: Nil

    /// 薄暗い部屋は遊び場全体に黒を薄く重ねる。z はキャラの奥行き(最大 90)より上、
    /// Z 吹き出し(93)と UI(95〜)より下。
    def shade(room: Scene.Room): List[Render.PlacedItem] =
        if (room#shade > 0.0)
            ({ at = { x = 0.0, y = 40.0 },
               item = Render.box({ x = 640.0, y = 360.0 }, Palette.black(), 92)
                   |> Render.fade(Float64.truncateToFloat32(room#shade)) }) :: Nil
        else Nil

    def entity(sheet: CharaSprite.Sheet, flags: Set[String], e: Scene.Entity): List[Render.PlacedItem] =
        match e {
            case Scene.Entity.Wall(w) =>
                ({ at = { x = w#x, y = w#y },
                   item = Render.box({ x = w#w, y = w#h }, Palette.gray(), 5)
                       |> Render.outline(Palette.black(), 1.0) }) :: Nil
            case Scene.Entity.Prop(p)  =>
                // まだ現れていない小物(flag 未セット)は描かない。
                if (Step.propShown(p#flag, flags)) prop(p#shape, { x = p#x, y = p#y }) else Nil
            case Scene.Entity.Npc(n)   => CharaSprite.drawName(sheet, n#sprite, { x = n#x, y = n#y }, { x = 0.0, y = 1.0 })
            case Scene.Entity.Door(d)  =>
                // 開いていれば黄色の抜け、フラグ付きで未開放なら閉まった扉(暗いグレー + 黒枠)。
                if (Step.doorOpen(d#flag, flags))
                    ({ at = { x = d#x, y = d#y },
                       item = Render.box({ x = d#w, y = d#h }, Palette.yellow(), 4)
                           |> Render.fade(0.55f32) }) :: Nil
                else
                    ({ at = { x = d#x, y = d#y },
                       item = Render.box({ x = d#w, y = d#h }, Palette.gray(), 5)
                           |> Render.fade(0.8f32)
                           |> Render.outline(Palette.black(), 1.0) }) :: Nil
            case Scene.Entity.Spot(_)  => Nil
        }

    /// 小物の見た目(当たり寸法は Step.propSolid と対)。
    def prop(shape: String, c: Vec2.Vec2): List[Render.PlacedItem] =
        let z = Chara.zAt(c#y);
        match shape {
            case "table" =>
                boxAtOutlined(c, { x = 56.0, y = 34.0 }, Palette.orange(), z)
                    :: boxAtOutlined({ x = c#x, y = c#y - 4.0 }, { x = 48.0, y = 22.0 }, Palette.yellow(), z + 1)
                    :: Nil
            case "counter" =>
                boxAtOutlined(c, { x = 44.0, y = 28.0 }, Palette.purple(), z)
                    :: boxAtOutlined({ x = c#x, y = c#y - 5.0 }, { x = 40.0, y = 14.0 }, Palette.silver(), z + 1)
                    :: Nil
            case "plant" =>
                Render.circleAt({ x = c#x, y = c#y - 8.0 }, 9.0, Palette.green(), z + 1)
                    :: boxAtOutlined(c, { x = 12.0, y = 10.0 }, Palette.red(), z)
                    :: Nil
            case "crate" =>
                boxAtOutlined(c, { x = 26.0, y = 26.0 }, Palette.orange(), z)
                    :: Render.lineSeg({ x = c#x - 13.0, y = c#y - 13.0 }, { x = c#x + 13.0, y = c#y + 13.0 }, 2.0, Palette.black(), z + 1)
                    :: Render.lineSeg({ x = c#x + 13.0, y = c#y - 13.0 }, { x = c#x - 13.0, y = c#y + 13.0 }, 2.0, Palette.black(), z + 1)
                    :: Nil
            case "lamp" =>
                Render.circleAt({ x = c#x, y = c#y - 22.0 }, 8.0, Palette.yellow(), z + 1)
                    :: ({ at = { x = c#x - 2.0, y = c#y - 16.0 },
                          item = Render.box({ x = 4.0, y = 16.0 }, Palette.gray(), z) }) :: Nil
            case "rug" =>
                let mat = { at = { x = c#x - 34.0, y = c#y - 20.0 },
                            item = Render.box({ x = 68.0, y = 40.0 }, Palette.magenta(), 2)
                                |> Render.outline(Palette.pink(), 1.0) };
                // 紫の帯 4 本: 透明 box に横縞(9px ピッチ・太さ 3)。縞は box 中心が位相の
                // 原点なので、高さ 36(= ピッチ×4)にすると元の帯位置とぴったり揃う。
                let bands = { at = { x = c#x - 30.0, y = c#y - 14.0 },
                              item = Render.box({ x = 60.0, y = 36.0 }, Palette.purple(), 3)
                                  |> Render.fade(0.0f32)
                                  |> Render.striped({ color = Palette.purple(), alpha = 1.0f32,
                                                      width = 3.0, period = 9.0, dir = 1 }) };
                mat :: bands :: Nil
            case "trashcan" =>
                boxAtOutlined(c, { x = 18.0, y = 20.0 }, Palette.silver(), z)
                    :: boxAtOutlined({ x = c#x, y = c#y - 11.0 }, { x = 20.0, y = 4.0 }, Palette.gray(), z + 1)
                    :: Nil
            case "bag" =>
                (Render.box({ x = 20.0, y = 12.0 }, Palette.gray(), z)
                    |> Render.rounded(5.0)
                    |> Render.outline(Palette.black(), 1.0)
                    |> Render.atCenter(c, { x = 20.0, y = 12.0 }))
                    :: (Render.box({ x = 4.0, y = 4.0 }, Palette.silver(), z + 1)
                        |> Render.atCenter({ x = c#x, y = c#y - 8.0 }, { x = 4.0, y = 4.0 }))
                    :: Nil
            case "coin" =>
                // 家具の天板に置く小さな金貨。天板(家具の z+1)より確実に上へ重ねる。
                Render.circleAt(c, 5.0, Palette.orange(), z + 3)
                    :: Render.circleAt(c, 4.0, Palette.yellow(), z + 4)
                    :: (Render.box({ x = 2.0, y = 2.0 }, Palette.navy(), z + 5)
                        |> Render.atCenter(c, { x = 2.0, y = 2.0 }))
                    :: Nil
            case "window" =>
                boxAtOutlined(c, { x = 16.0, y = 12.0 }, Palette.gray(), z)
                    :: ({ at = { x = c#x - 6.0, y = c#y - 4.0 },
                          item = Render.box({ x = 12.0, y = 8.0 }, Palette.yellow(), z + 1)
                              |> Render.fade(0.75f32) })
                    :: Render.lineSeg({ x = c#x, y = c#y - 4.0 }, { x = c#x, y = c#y + 4.0 },
                                      1.0, Palette.gray(), z + 2)
                    :: Nil
            case _ => Nil
        }

    def boxAtOutlined(c: Vec2.Vec2, size: Vec2.Vec2, color: Color, z: Int32): Render.PlacedItem =
        Render.box(size, color, z)
            |> Render.outline(Palette.black(), 1.0)
            |> Render.atCenter(c, size)

    /// もちものパネルのアイコン(inventory.ui.json のスロット配置と対: slot i の中心 = (444 + i*36, 89))。
    def invIcons(world: World.World): List[Render.PlacedItem] =
        if (not world#invOpen) Nil
        else world#inv |> List.zipWithIndex |> List.flatMap(pair -> {
            let (i, item) = pair;
            let center = { x = 444.0 + Int32.toFloat64(i) * 36.0, y = 89.0 };
            CharaSprite.drawNameAtZ(world#icons, item, center, Vec2.zero(), 130)
        })

    /// 近くの NPC の頭上(いなければ足元の spot の上)に「Z」の吹き出し(会話中は出さない)。
    def talkHint(atlas: FontAtlas, world: World.World): List[Render.PlacedItem] =
        if (NovelKit.isOpen(world#kit)) Nil
        else {
            let room = World.currentRoom(world);
            match Step.nearbyNpc(room, world#player) {
                case Some(npcInfo) => zBubble(atlas, { x = npcInfo#x, y = npcInfo#y - 26.0 })
                case None          => match Step.nearbySpot(room, world#flags, world#player) {
                    case Some(spotInfo) => zBubble(atlas, { x = spotInfo#cx, y = spotInfo#cy - 26.0 })
                    case None           => Nil
                }
            }
        }

    def zBubble(atlas: FontAtlas, c: Vec2.Vec2): List[Render.PlacedItem] =
        (Render.box({ x = 14.0, y = 12.0 }, Palette.white(), 93)
            |> Render.outline(Palette.black(), 1.0)
            |> Render.atCenter(c, { x = 14.0, y = 12.0 }))
            :: TextDraw.centeredAt({ text = "Z", atlas = atlas, size = 8.0,
                                     color = Palette.black(), z = 94, center = c })
            :: Nil
}
