// TestStep — 移動・壁・ドア・NPC 近傍と、会話の進行を実アセットの部屋で固定する。
mod TestStep {

    def world(): World.World \ IO =
        let (rooms, sprites, icons) = run {
            let loaded = Scene.loadAllOrBug(Game.scenePaths());
            (loaded, Game.loadSpritesOrBug(loaded), Game.loadIconsOrBug())
        } with Fs.FileRead.runWithIO;
        World.initial({ x = 640.0, y = 400.0 }, rooms, sprites, icons, UiStore.empty())

    @Test
    def testWallBlocksAndSlides(): Unit \ {Assert, IO} =
        // 上の外周壁(y=40..54)へ向かって進んでも壁の手前で止まり、横成分は生きる(壁ずり)。
        let w = world();
        let room = World.currentRoom(w);
        let atWall = { x = 320.0, y = 66.0 };
        let pushed = Step.move({ x = 1.0, y = -1.0 }, 0.1, room, Set.empty(), atWall);
        Assert.assertEq(
            expected = (true, true),
            (pushed#x > atWall#x,        // 横には滑る
             pushed#y >= atWall#y - 0.001))  // 壁にはめり込まない(上へ進めない)

    @Test
    def testDoorMovesToOtherRoom(): Unit \ {Assert, IO} =
        // cafe の右ドア(626,160..240)に重なると street の着地点へ。
        let w = world();
        let after = World.walk({ x = 1.0, y = 0.0 }, 0.1,
                                { player = { x = 616.0, y = 200.0 } | w });
        Assert.assertEq(
            expected = ("street", 60.0),
            (after#room, after#player#x))

    @Test
    def testTalkOpensNpcDialog(): Unit \ {Assert, IO} =
        // 店主の近くで talk すると会話が開き、遠くでは開かない。
        let w = world();
        let near = World.talk({ player = { x = 180.0, y = 110.0 } | w });
        let far  = World.talk({ player = { x = 500.0, y = 300.0 } | w });
        Assert.assertEq(
            expected = (true, false),
            (NovelKit.isOpen(near#kit), NovelKit.isOpen(far#kit)))

    @Test
    def testDialogBranchCloses(): Unit \ {Assert, IO} =
        // 「また今度」を選ぶ → later 節 1 拍 → 進めると会話が閉じ、歩けるようになる。
        let w = world();
        let asking = World.talk({ player = { x = 180.0, y = 110.0 } | w })
            |> World.advance          // 1 拍目を全文へ
            |> World.advance          // Ask へ
            |> World.step(10.0);      // 読み終える → 選択肢待ち
        let closed = World.pick(2, asking)   // また今度
            |> World.advance          // 全文へ
            |> World.advance;         // 拍が尽きて閉じる
        Assert.assertEq(
            expected = (true, false),
            (NovelKit.isAsking(asking#kit), NovelKit.isOpen(closed#kit)))
}
