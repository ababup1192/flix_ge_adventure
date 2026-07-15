// TestWorld — フラグ&インベントリ(節の引き当て・ドアのフラグゲート・カーソル)を固定する。
mod TestWorld {

    def world(): World.World \ IO =
        let (rooms, sprites, icons) = run {
            let loaded = Scene.loadAllOrBug(Game.scenePaths());
            (loaded, Game.loadSpritesOrBug(loaded), Game.loadIconsOrBug())
        } with Fs.FileRead.runWithIO;
        World.initial({ x = 640.0, y = 400.0 }, rooms, sprites, icons, UiStore.empty())

    /// うら路地でねこ(460,280)のそば。
    def nearCat(w: World.World): World.World =
        { room = "street", player = { x = 460.0, y = 240.0 } | w }

    /// 喫茶店で店主(170,90)のそば。
    def nearMaster(w: World.World): World.World =
        { player = { x = 180.0, y = 110.0 } | w }

    @Test
    def testCatTalkSetsHungry(): Unit \ {Assert, IO} =
        // ねこと話し切る(Say×2 → Flag)と cat_hungry が立ち、会話は閉じる。
        let closed = World.talk(nearCat(world()))
            |> World.advance |> World.advance   // 1 拍目: 全文へ → 次へ
            |> World.advance |> World.advance;  // 2 拍目: 全文へ → Flag → 閉じる
        Assert.assertEq(
            expected = (true, false),
            (Set.memberOf("cat_hungry", closed#flags), NovelKit.isOpen(closed#kit)))

    @Test
    def testMasterGivesNiboshi(): Unit \ {Assert, IO} =
        // cat_hungry 状態で店主と話すと master_cat 節になり、煮干しがもらえる。
        let w = { flags = Set#{"cat_hungry"} | world() };
        let got = World.talk(nearMaster(w))
            |> World.advance |> World.advance;  // Say → Get(煮干し)
        Assert.assertEq(expected = true, World.hasItem("煮干し", got))

    @Test
    def testCatFeedTradesKey(): Unit \ {Assert, IO} =
        // 煮干しを「選択」してねこと話すと: 煮干しが消え、ふるい鍵を持ち、cat_fed が立つ。
        let w = { flags = Set#{"cat_hungry"}, inv = "煮干し" :: Nil,
                  selected = Some("煮干し") | world() };
        let fed = World.talk(nearCat(w))                // Lose(煮干し)
            |> World.advance |> World.advance           // Say(ゴロゴロ…)
            |> World.advance |> World.advance           // Get(ふるい鍵)
            |> World.advance |> World.advance;          // Flag(cat_fed)→ 閉じる
        Assert.assertEq(
            expected = (false, true, true),
            (World.hasItem("煮干し", fed),
             World.hasItem("ふるい鍵", fed),
             Set.memberOf("cat_fed", fed#flags)))

    @Test
    def testBackdoorNeedsFlag(): Unit \ {Assert, IO} =
        // street の裏口は flags 空だと対象外、door_open が立つと storeroom へ。
        let w = world();
        let street = World.currentRoom({ room = "street" | w });
        let atGap = { x = 320.0, y = 143.0 };
        Assert.assertEq(
            expected = (None, Some("storeroom")),
            (Step.doorAt(street, Set.empty(), atGap) |> Option.map(d -> d#goto),
             Step.doorAt(street, Set#{"door_open"}, atGap) |> Option.map(d -> d#goto)))

    @Test
    def testLockedDoorIsSolid(): Unit \ {Assert, IO} =
        // 鍵のかかったドアは固い: flags 空で隙間を上へ進んでも門より上に行けない。
        let w = world();
        let street = World.currentRoom({ room = "street" | w });
        let pos = { x = 320.0, y = 160.0 };
        let pushed = Step.move({ x = 0.0, y = -1.0 }, 0.1, street, Set.empty(), pos);
        Assert.assertEq(expected = true, pushed#y >= pos#y - 0.001)

    @Test
    def testBackdoorUnlockPersists(): Unit \ {Assert, IO} =
        // 鍵を選択して開けたあと再び調べると「開いている」節になる(鍵がかかっているに戻らない)。
        let w = { room = "street", player = { x = 320.0, y = 160.0 },
                  inv = "ふるい鍵" :: Nil, selected = Some("ふるい鍵") | world() };
        let opened = World.talk(w) |> World.advance |> World.advance;
        let again = World.talk(opened);
        Assert.assertEq(
            expected = (true, None),
            (Set.memberOf("door_open", opened#flags), again#talking))

    @Test
    def testSpotGoneAfterUnlock(): Unit \ {Assert, IO} =
        // door_open が立ったら backdoor spot は用済み(Z の判定ごと消える)。
        let w = world();
        let street = World.currentRoom({ room = "street" | w });
        let onSpot = { x = 320.0, y = 160.0 };
        Assert.assertEq(
            expected = (true, false),
            (Step.nearbySpot(street, Set.empty(), onSpot) |> Option.nonEmpty,
             Step.nearbySpot(street, Set#{"door_open"}, onSpot) |> Option.nonEmpty))

    @Test
    def testCatWantsWithoutSelect(): Unit \ {Assert, IO} =
        // 煮干しを持っているだけ(未選択)では勝手にあげない — cat_want 節になる。
        let w = { flags = Set#{"cat_hungry"}, inv = "煮干し" :: Nil | world() };
        let talked = World.talk(nearCat(w));
        Assert.assertEq(expected = Some(("cat_want", 0)), talked#talking)

    @Test
    def testToggleSelectAndLoseClears(): Unit \ {Assert, IO} =
        // 枠クリックの往復(選択 → 同じ枠で解除)と、Lose した持ち物は選択も消えること。
        let w = { flags = Set#{"cat_hungry"}, inv = "煮干し" :: Nil | world() };
        let picked = World.toggleSelect(0, w);
        let unpicked = World.toggleSelect(0, picked);
        let fed = World.talk(nearCat(picked))           // cat_feed: Lose(煮干し)
            |> World.advance |> World.advance           // Say(ゴロゴロ…)
            |> World.advance |> World.advance           // Get(ふるい鍵)
            |> World.advance |> World.advance;          // Flag(cat_fed)→ 閉じる
        Assert.assertEq(
            expected = (Some("煮干し"), None, None),
            (picked#selected, unpicked#selected, fed#selected))

    @Test
    def testCoinToMasterEnds(): Unit \ {Assert, IO} =
        // 古いコインを選択して店主へ: 進め切ると ending が立ち、コインは手放し、選択も消える。
        let w = { inv = "古いコイン" :: Nil, selected = Some("古いコイン") | world() };
        let done = World.talk(nearMaster(w))            // Say(それ…!)
            |> World.advance |> World.advance           // Lose(古いコイン)
            |> World.advance |> World.advance           // Say(ごちそうするよ)
            |> World.advance |> World.advance;          // Flag(ending)→ 閉じる
        Assert.assertEq(
            expected = (true, false, None),
            (Set.memberOf("ending", done#flags),
             World.hasItem("古いコイン", done),
             done#selected))

    @Test
    def testNiboshiToMaster(): Unit \ {Assert, IO} =
        // 煮干しを選択して店主へ: 専用の雰囲気台詞(master_niboshi)。アイテムは減らない。
        let w = { inv = "煮干し" :: Nil, selected = Some("煮干し") | world() };
        let talked = World.talk(nearMaster(w));
        Assert.assertEq(
            expected = (Some(("master_niboshi", 0)), true),
            (talked#talking, World.hasItem("煮干し", talked)))

    @Test
    def testKeyToCat(): Unit \ {Assert, IO} =
        // ふるい鍵を選択してねこへ: cat_key(はたかれるだけで鍵は減らない)。
        let w = { inv = "ふるい鍵" :: Nil, selected = Some("ふるい鍵") | world() };
        let talked = World.talk(nearCat(w));
        Assert.assertEq(
            expected = (Some(("cat_key", 0)), true),
            (talked#talking, World.hasItem("ふるい鍵", talked)))

    @Test
    def testCoinToBackdoor(): Unit \ {Assert, IO} =
        // 古いコインを選択してうら口を調べる: 汎用の「使えない」節(backdoor_nouse)。
        let w = { room = "street", player = { x = 320.0, y = 160.0 },
                  inv = "古いコイン" :: Nil, selected = Some("古いコイン") | world() };
        let talked = World.talk(w);
        Assert.assertEq(expected = Some(("backdoor_nouse", 0)), talked#talking)

    @Test
    def testFlaggedPropSolidGating(): Unit \ Assert =
        // フラグ付きの固い小物(crate)は、フラグが立つまで当たりごと存在しない。
        let room: Scene.Room = { name = "t", label = "t", entry = { x = 0.0, y = 0.0 },
            floor = Palette.black(), shade = 0.0,
            entities = Scene.Entity.Prop({ x = 320.0, y = 96.0, shape = "crate",
                                           flag = Some("ending") }) :: Nil };
        let pos = { x = 320.0, y = 122.0 };
        let before = Step.move({ x = 0.0, y = -1.0 }, 0.1, room, Set.empty(), pos);
        let after  = Step.move({ x = 0.0, y = -1.0 }, 0.1, room, Set#{"ending"}, pos);
        Assert.assertEq(
            expected = (true, true),
            (before#y < pos#y - 0.001, after#y >= pos#y - 0.001))

    @Test
    def testToggleInvOpensAndCloses(): Unit \ {Assert, IO} =
        // C の開閉: 開く → もう一度で閉じる。選択肢待ちの間は開かない。
        let opened = World.toggleInv(world());
        let closed = World.toggleInv(opened);
        let asking = World.talk(nearMaster(world()))
            |> World.advance |> World.advance   // Ask へ
            |> World.step(10.0);                // 読み終える → 選択肢待ち
        let blocked = World.toggleInv(asking);
        Assert.assertEq(
            expected = (true, false, false),
            (opened#invOpen, closed#invOpen, blocked#invOpen))

    @Test
    def testInvCursorWraps(): Unit \ {Assert, IO} =
        // パネル中の左右: 2 個持ちで +1 → 1、さらに +1 → 0(mod で回る)。閉じていれば動かない。
        let w = World.toggleInv({ inv = "煮干し" :: "ふるい鍵" :: Nil | world() });
        let c1 = World.invCursor(1, w);
        let c2 = World.invCursor(1, c1);
        let shut = World.invCursor(1, { inv = "煮干し" :: Nil | world() });
        Assert.assertEq(expected = (1, 0, 0), (c1#cursor, c2#cursor, shut#cursor))

    @Test
    def testMoveCursorWraps(): Unit \ {Assert, IO} =
        // 選択肢 3 つを開いた状態で +1 → 1、+2 → 0(mod で回る)。選択肢待ち以外は動かない。
        let asking = World.talk(nearMaster(world()))
            |> World.advance |> World.advance   // Ask へ
            |> World.step(10.0);                // 読み終える → 選択肢待ち
        let c1 = World.moveCursor(1, asking);
        let c2 = World.moveCursor(2, c1);
        let idle = World.moveCursor(1, world());
        Assert.assertEq(expected = (1, 0, 0), (c1#cursor, c2#cursor, idle#cursor))
}
