// エントリーポイント。部屋(scene.json)と UI(novel_kit + hud)を起動時に全部読み、
// 矢印移動 + Z/クリックの探索アドベンチャーを起動する。F1 で部屋と UI を読み直す。

def main(): Unit \ IO =
    if (GameEngine.ensureMainThread()) ()
    else {
        run {
            Game.ensureSaveDir();
            let rooms = Scene.loadAllOrBug(Game.scenePaths());
            let sprites = Game.loadSpritesOrBug(rooms);
            let icons = Game.loadIconsOrBug();
            let ui = Game.spawnUi();
            // interact がファイル読み書きを持つので App の効果はその和。
            // 純粋な hook は checked_ecast で同じ効果へ広げて型を合わせる。
            App.makeWith(design -> checked_ecast(World.initial(design, rooms, sprites, icons, ui)))
                |> App.addSystem((frame, w) -> checked_ecast(Controls.step(frame, w)))
                |> App.addSystem((frame, w) -> checked_ecast(Controls.walk(frame, w)))
                |> App.addSystem(Controls.interact)
                |> App.reloadOn(GameEngine.Key.F1, World.reloadDocs)
                |> App.withView((ctx, w) -> checked_ecast(View.frame(ctx, w)))
                |> App.launch
        } with LwjglLayer.withProject(".")
          with Fs.FileRead.runWithIO
          with Fs.FileWrite.runWithIO
    }

mod Game {
    import java.io.File

    /// saves/ を起動時に用意する(Fs.WriteFile は親ディレクトリを作らないため)。
    pub def ensureSaveDir(): Unit \ IO =
        discard (new File("saves")).mkdirs()

    /// 部屋ファイルの一覧(新しい部屋はここに足す)。
    pub def scenePaths(): List[String] =
        "assets/scenes/cafe.scene.json" :: "assets/scenes/street.scene.json"
            :: "assets/scenes/storeroom.scene.json" :: Nil

    /// キャラの見た目ファイル。
    pub def charaPath(): String = "assets/chara.json"

    /// アイテムアイコンの見た目ファイル(chara.json と同じ形式)。
    pub def itemsPath(): String = "assets/items.json"

    /// chara.json を読む。player や npc の参照名が欠けていたら起動時に断る。
    pub def loadSpritesOrBug(rooms: Map[String, Scene.Room]): CharaSprite.Sheet \ Fs.FileRead =
        let sheet = CharaSprite.loadOrBug(charaPath());
        let gaps = World.spriteGaps(sheet, rooms);
        if (List.isEmpty(gaps)) sheet
        else bug!("chara: ${String.intercalate(" / ", gaps)}")

    /// items.json を読む。台本の Get で増えるアイテムのアイコンが欠けていたら起動時に断る。
    pub def loadIconsOrBug(): CharaSprite.Sheet \ Fs.FileRead =
        let sheet = CharaSprite.loadOrBug(itemsPath());
        let gaps = World.iconGaps(sheet);
        if (List.isEmpty(gaps)) sheet
        else bug!("items: ${String.intercalate(" / ", gaps)}")

    /// UI 一式(会話キット + 場所バナー + メニュー窓 + もちものパネル)を 1 つの UiStore へ spawn する。
    pub def spawnUi(): UiStore.UiWorld \ Fs.FileRead =
        let ui1 = NovelKit.spawnAssets();
        let ui2 = match UiSpec.spawnAsset("assets/hud.ui.json", ui1) {
            case Ok((_, ui)) => ui
            case Err(e)      => bug!("hud.ui.json: ${JsonCompat.describe(e)}")
        };
        let ui3 = match UiSpec.spawnAsset("assets/menu.ui.json", ui2) {
            case Ok((_, ui)) => ui
            case Err(e)      => bug!("menu.ui.json: ${JsonCompat.describe(e)}")
        };
        match UiSpec.spawnAsset("assets/inventory.ui.json", ui3) {
            case Ok((_, ui)) => ui
            case Err(e)      => bug!("inventory.ui.json: ${JsonCompat.describe(e)}")
        }
}
