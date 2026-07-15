// Shot — 代表的な 2 場面を画面なしで PNG に焼く(README 用 & 回帰検証の源)。
// 実行: flix run --entrypoint Shot.all → gallery/scene.png と gallery/alley.png

mod Shot {
    import java.io.File

    def design(): Vec2.Vec2 = { x = 640.0, y = 400.0 }

    pub def all(): Unit \ IO =
        discard (new File("gallery")).mkdirs();
        let atlas = HeadlessFont.buildUiAtlas("assets/PixelMplus10-Regular.ttf", "assets/none.txt");
        let cfg = { design = design(), scale = 2, background = { r = 0.0f32, g = 0.0f32, b = 0.066667f32 },
                    texturePath = Map.empty(), fontTtf = "assets/PixelMplus10-Regular.ttf", fontAtlas = atlas,
                    outDir = "gallery", frameW = 1280, frameH = 800, gifDelayMs = 66, gifFps = 15 };
        let (rooms, sprites, icons, ui) = run {
            let loaded = Scene.loadAllOrBug(Game.scenePaths());
            (loaded, Game.loadSpritesOrBug(loaded), Game.loadIconsOrBug(), Game.spawnUi())
        } with Fs.FileRead.runWithIO;
        let base = World.initial(design(), rooms, sprites, icons, ui);
        let ctx = { atlas = atlas, visible = { position = Vec2.zero(), size = design() } };
        let bakeOne = (world, name) -> {
            let (drawables, polygons) = Render.draw(View.frame(ctx, world));
            Bakery.renderPng(cfg, drawables, polygons, name);
            println("baked: gallery/${name}.png")
        };
        // 喫茶店: 店主の前に立ち、選択肢の拍まで読み進めた場面。
        let cafe = base
            |> w -> { player = { x = 170.0, y = 146.0 }, facing = { x = 0.0, y = -1.0 } | w }
            |> World.talk
            |> World.advance
            |> World.advance
            |> World.step(10.0);
        bakeOne(cafe, "scene");
        // うら路地: 煮干しを選んでねこの前、もちものパネルも開く
        // (窓明かり・shade・Z 吹き出し・選択ハイライト・アイコンが入る)。
        let alley = base
            |> w -> { room = "street", player = { x = 405.0, y = 265.0 },
                      facing = { x = 1.0, y = 0.0 }, inv = "煮干し" :: Nil,
                      selected = Some("煮干し") | w }
            |> World.toggleInv
            |> World.step(0.1);
        bakeOne(alley, "alley")
}
