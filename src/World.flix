// World — 進行状態: いまいる部屋・プレイヤー位置・会話(NovelKit)。
// 台本そのものは Script にあり、World は拍(Beat)の解釈だけを持つ。
// 部屋(rooms)は起動時に全部読み込むので、ドア遷移はただの値の差し替え(純粋)。

mod World {
    use Script.Beat

    /// メニューの画面。Pick は「セーブ / ロード」の 2 択、スロット画面は 3 枠の見出しを持つ。
    pub enum Menu {
        case Pick
        case SaveSlots(List[String])
        case LoadSlots(List[String])
    }

    pub type alias World = {
        rooms = Map[String, Scene.Room],      // 全部屋(起動時に読み切る)
        sprites = CharaSprite.Sheet,          // キャラの見た目(chara.json)
        icons = CharaSprite.Sheet,            // アイテムのアイコン(items.json)
        room = String,                        // いまいる部屋の name
        player = Vec2.Vec2,                   // プレイヤーの足元中心
        facing = Vec2.Vec2,                   // 視線の向き(-1/0/+1 の軸)
        talking = Option[(String, Int32)],    // 会話中の(節名, 拍の位置)
        kit = NovelKit.Kit,                   // 会話窓と選択肢の状態
        ui = UiStore.UiWorld,                 // 宣言 UI の台帳
        docError = Option[String],            // F1 リロードの失敗文(画面のバナーに出す)
        flags = Set[String],                  // 立った出来事(会話や調べた結果で増える)
        inv = List[String],                   // 持ち物(表示順を保つので List)
        selected = Option[String],            // 選択中の持ち物(枠をクリックでハイライト)
        cursor = Int32,                       // 選択肢のカーソル位置
        mouse = Vec2.Vec2,                    // 前フレームのマウス位置(動いたかの判定に使う)
        menu = Option[Menu],                  // 開いているメニューの画面(閉じは None)
        invOpen = Bool                        // もちものパネルの開閉(C キー)
    }

    pub def initial(_design: Vec2.Vec2, rooms: Map[String, Scene.Room],
                    sprites: CharaSprite.Sheet, icons: CharaSprite.Sheet,
                    ui: UiStore.UiWorld): World =
        let entry = Map.get("cafe", rooms) |> Option.map(r -> r#entry)
            |> Option.getWithDefault({ x = 320.0, y = 200.0 });
        { rooms = rooms, sprites = sprites, icons = icons, room = "cafe", player = entry,
          facing = { x = 0.0, y = 1.0 },
          talking = None, kit = NovelKit.closed(), ui = ui, docError = None,
          flags = Set.empty(), inv = Nil, selected = None, cursor = 0, mouse = Vec2.zero(),
          menu = None, invOpen = false }

    /// いまの部屋(rooms に無ければ空部屋 — F1 で部屋を消しても落ちない)。
    pub def currentRoom(world: World): Scene.Room =
        Map.get(world#room, world#rooms) |> Option.getWithDefault(
            { name = world#room, label = world#room, entry = world#player,
              floor = Palette.black(), shade = 0.0, entities = Nil })

    /// chara.json に足りないスプライト名。player は必ず要る + npc が参照する名前。
    pub def spriteGaps(sheet: CharaSprite.Sheet, rooms: Map[String, Scene.Room]): List[String] =
        let known = Map.keysOf(sheet);
        let npcGaps = Scene.missingSprites(known, rooms);
        if (Set.memberOf("player", known)) npcGaps
        else "chara.json: sprite 'player' is required" :: npcGaps

    /// items.json に足りないアイコン名。台本の Get で増えるアイテムは全部いる。
    pub def iconGaps(sheet: CharaSprite.Sheet): List[String] =
        Script.itemNames()
            |> List.filter(name -> not Map.memberOf(name, sheet))
            |> List.map(name -> "items.json: sprite '${name}' is required")

    /// 毎フレーム: 文字送りとバナーを進め、開いていれば持ち物をもちものパネルへ流し込む。
    pub def step(dt: Float64, world: World): World =
        let kit = NovelKit.step(dt, world#kit);
        let ui = NovelKit.apply(kit, world#ui)
            |> UiStore.setText("hud/banner/label", currentRoom(world)#label)
            |> (u -> if (world#invOpen) fillInv(world, u) else u);
        { kit = kit, ui = ui | world }

    /// もちものパネルへ流し込む。選択中の枠は青地 + 黄枠、それ以外は毎フレーム基本色に戻す。
    /// キャプションは選択中の名前(無ければカーソル位置の名前)。アイコンは View が重ね描きする。
    def fillInv(world: World, ui0: UiStore.UiWorld): UiStore.UiWorld =
        let invSpec = { slotPath = i -> "inventory/panel/row/slot${i}", maxSlots = 5 };
        let entries = world#inv |> List.zipWithIndex |> List.map(pair -> { let (i, _) = pair;
            ({ text = "", meta = Some("inv/slot/${i}") }: UiSlots.Entry) });
        let filled = UiSlots.fill(invSpec, entries, ui0);
        let painted = List.range(0, invSpec#maxSlots) |> List.foldLeft((acc, i) -> {
            let path = invSpec#slotPath(i);
            let isSelected = match List.nth(i, world#inv) {
                case Some(it) => world#selected == Some(it)
                case None     => false
            };
            if (isSelected)
                acc |> UiStore.setBoxColor(path, Palette.blue())
                    |> UiStore.setBoxBorderColor(path, Palette.yellow())
            else
                acc |> UiStore.setBoxColor(path, Palette.black())
                    |> UiStore.setBoxBorderColor(path, Palette.gray())
        }, filled);
        let caption = match world#selected {
            case Some(it) => it
            case None     => List.nth(world#cursor, world#inv) |> Option.getWithDefault("")
        };
        UiStore.setText("inventory/panel/caption", caption, painted)

    /// もちものパネルの開閉。開くのはメニューが閉じていて選択肢待ちでないときだけ。
    pub def toggleInv(world: World): World =
        if (world#invOpen)
            { invOpen = false, ui = UiStore.setVisible("inventory", false, world#ui) | world }
        else if (Option.nonEmpty(world#menu) or NovelKit.isAsking(world#kit)) world
        else { invOpen = true, cursor = 0,
               ui = UiStore.setVisible("inventory", true, world#ui) | world }

    /// もちもののカーソルを delta だけ動かす(持ち物の数で回る)。パネルが閉じていれば何もしない。
    pub def invCursor(delta: Int32, world: World): World =
        let n = List.length(world#inv);
        if (not world#invOpen or n <= 0) world
        else { cursor = Int32.modulo(world#cursor + delta + n, n) | world }

    /// 移動(会話中・メニュー中・もちものパネル中は歩かない)。ドアに重なれば遷移。
    pub def walk(input: Vec2.Vec2, dt: Float64, world: World): World =
        if (NovelKit.isOpen(world#kit) or Option.nonEmpty(world#menu) or world#invOpen) world
        else {
            let room = currentRoom(world);
            let pos = Step.move(input, dt, room, world#flags, world#player);
            let facing = if (input#x == 0.0 and input#y == 0.0) world#facing else input;
            match Step.doorAt(room, world#flags, pos) {
                case Some(door) => { room = door#goto, player = door#at, facing = facing | world }
                case None       => { player = pos, facing = facing | world }
            }
        }

    /// 近くの NPC に話しかける(いなければ足元の spot を調べる)。
    pub def talk(world: World): World =
        let room = currentRoom(world);
        match Step.nearbyNpc(room, world#player) {
            case Some(npcInfo) =>
                enter(Script.resolve(npcInfo#dialog, world#flags, world#inv, world#selected), 0, world)
            case None          => match Step.nearbySpot(room, world#flags, world#player) {
                case Some(spotInfo) =>
                    enter(Script.resolve(spotInfo#dialog, world#flags, world#inv, world#selected), 0, world)
                case None           => world
            }
        }

    /// 持ち物に item があるか。
    pub def hasItem(item: String, world: World): Bool =
        List.memberOf(item, world#inv)

    /// 枠 i の持ち物を選択する。同じ枠をもう一度クリックすると解除、範囲外なら何もしない。
    pub def toggleSelect(i: Int32, world: World): World =
        match List.nth(i, world#inv) {
            case None     => world
            case Some(it) =>
                if (world#selected == Some(it)) { selected = None | world }
                else { selected = Some(it) | world }
        }

    /// セーブから戻るときに、保存しておいた節と拍へ入り直す(enter の公開ラッパ)。
    pub def reenter(section: String, idx: Int32, world: World): World =
        enter(section, idx, world)

    def enter(section: String, idx: Int32, world: World): World =
        match Map.get(section, Script.sections()) |> Option.flatMap(beats -> List.nth(idx, beats)) {
            case None => { talking = None, kit = NovelKit.closed() | world }
            case Some(Beat.Say(s)) =>
                { talking = Some((section, idx)), kit = NovelKit.say(s#speaker, s#text) | world }
            case Some(Beat.Ask(a)) =>
                let entries = a#options |> List.zipWithIndex |> List.map(pair -> {
                    let (i, opt) = pair;
                    ({ text = opt#label, meta = Some("novel/choice/${i}") }: UiSlots.Entry)
                });
                { talking = Some((section, idx)), cursor = 0,
                  kit = NovelKit.ask(a#speaker, a#text, entries) | world }
            case Some(Beat.Get(g)) =>
                let inv = if (hasItem(g#item, world)) world#inv
                          else List.append(world#inv, g#item :: Nil);
                { talking = Some((section, idx)), inv = inv,
                  kit = NovelKit.say("", g#text) | world }
            case Some(Beat.Lose(l)) =>
                { talking = Some((section, idx)),
                  inv = List.filter(it -> it != l#item, world#inv),
                  selected = if (world#selected == Some(l#item)) None else world#selected,
                  kit = NovelKit.say("", l#text) | world }
            case Some(Beat.Flag(f)) =>
                enter(section, idx + 1, { flags = Set.insert(f#name, world#flags) | world })
        }

    /// 決定(クリック / Z): 文字送り中は全文へ、読み終えていれば次の拍へ(尽きたら閉じる)。
    pub def advance(world: World): World =
        match world#talking {
            case None => world
            case Some((section, idx)) =>
                if (NovelKit.isAsking(world#kit)) world
                else if (not UiDialog.lineDone(world#kit#dialog))
                    { kit = NovelKit.advance(world#kit) | world }
                else enter(section, idx + 1, world)
        }

    /// 選択肢 i(choose は Flix の予約語なので pick)。
    pub def pick(i: Int32, world: World): World =
        match world#talking {
            case None => world
            case Some((section, idx)) =>
                let options = Map.get(section, Script.sections())
                    |> Option.flatMap(beats -> List.nth(idx, beats))
                    |> Option.flatMap(beat -> match beat {
                        case Beat.Ask(a) => Some(a#options)
                        case _           => None
                    })
                    |> Option.getWithDefault(Nil);
                match List.nth(i, options) {
                    case Some(opt) => enter(opt#goto, 0, world)
                    case None      => world
                }
        }

    /// 選択肢のカーソルを delta だけ動かす(端は反対側へ回る)。選択肢待ちでなければ何もしない。
    pub def moveCursor(delta: Int32, world: World): World =
        if (not NovelKit.isAsking(world#kit)) world
        else {
            let n = world#kit#choices |> Option.map(List.length) |> Option.getWithDefault(0);
            if (n <= 0) world
            else { cursor = Int32.modulo(world#cursor + delta + n, n) | world }
        }

    // ── メニュー(セーブ/ロード) ──

    /// メニューのスロット配置(menu.ui.json の slot0..5 と対。余った枠は fill が隠す)。
    def menuSlots(): UiSlots.SlotSpec =
        { slotPath = i -> "menu/panel/slot${i}", maxSlots = 6 }

    /// 行 i のクリック目印。どの画面でも同じで、意味は World が menu 状態で解釈する。
    def menuMeta(i: Int32): String = "menu/item/${i}"

    /// 3 スロットを読んで見出しを作る(「1: cafe・もちもの2」「2: (からっぽ)」)。
    def slotLines(): List[String] \ Fs.FileRead =
        List.range(1, 4) |> List.map(slot -> {
            let d: Option[Save.Data] = SaveManager.read(slot);
            let s = d |> Option.map(Save.summary) |> Option.getWithDefault("(からっぽ)");
            "${slot}: ${s}"
        })

    /// 画面ごとのタイトル(menu.ui.json の title text に流し込む)。
    def menuTitle(menu: Menu): String =
        match menu {
            case Menu.Pick         => "メニュー"
            case Menu.SaveSlots(_) => "セーブ"
            case Menu.LoadSlots(_) => "ロード"
        }

    /// 画面ごとの行(Pick は 2 択、スロット画面は 3 枠の見出し)。
    def menuEntries(menu: Menu): List[String] =
        match menu {
            case Menu.Pick             => "セーブ" :: "ロード" :: Nil
            case Menu.SaveSlots(lines) => lines
            case Menu.LoadSlots(lines) => lines
        }

    /// 見出しをメニューの枠へ流し込む。
    def fillMenu(lines: List[String], ui: UiStore.UiWorld): UiStore.UiWorld =
        let entries = lines |> List.zipWithIndex |> List.map(pair -> {
            let (i, t) = pair;
            ({ text = t, meta = Some(menuMeta(i)) }: UiSlots.Entry) });
        UiSlots.fill(menuSlots(), entries, ui)

    /// 画面を差し替える: タイトルと行を流し込み、窓を出してカーソルを先頭へ。
    def showMenu(menu: Menu, world: World): World =
        let ui = world#ui
            |> UiStore.setVisible("menu", true)
            |> UiStore.setText("menu/panel/title", menuTitle(menu))
            |> fillMenu(menuEntries(menu));
        { menu = Some(menu), cursor = 0, ui = ui | world }

    /// メニューを開く(まず「セーブ / ロード」の 2 択)。
    pub def openMenu(world: World): World =
        showMenu(Menu.Pick, world)

    /// メニューを閉じる(画面の状態も捨てる)。
    pub def closeMenu(world: World): World =
        { menu = None, ui = UiStore.setVisible("menu", false, world#ui) | world }

    /// 1 つ前の画面へ。スロット画面なら 2 択へ戻り、2 択なら閉じる。
    pub def menuBack(world: World): World =
        match world#menu {
            case Some(Menu.SaveSlots(_)) => showMenu(Menu.Pick, world)
            case Some(Menu.LoadSlots(_)) => showMenu(Menu.Pick, world)
            case _                       => closeMenu(world)
        }

    /// いまの画面の行数(Pick は 2、スロット画面は 3)。閉じていれば 0。
    pub def menuCount(world: World): Int32 =
        match world#menu {
            case None            => 0
            case Some(Menu.Pick) => 2
            case Some(_)         => 3
        }

    /// メニューのカーソルを delta だけ動かす(いまの画面の行数で回る)。閉じていれば何もしない。
    pub def menuCursor(delta: Int32, world: World): World =
        let n = menuCount(world);
        if (n <= 0) world
        else { cursor = Int32.modulo(world#cursor + delta + n, n) | world }

    /// メニューの行 i を実行する。Pick はスロット画面へ、SaveSlots は書いて
    /// 見出しを更新(画面はそのまま)、LoadSlots はあれば復元して閉じる(からっぽは何もしない)。
    pub def menuPick(i: Int32, world: World): World \ {Fs.FileRead, Fs.FileWrite} =
        match world#menu {
            case None => world
            case Some(Menu.Pick) =>
                if (i == 0) showMenu(Menu.SaveSlots(slotLines()), world)
                else if (i == 1) showMenu(Menu.LoadSlots(slotLines()), world)
                else world
            case Some(Menu.SaveSlots(_)) =>
                if (0 <= i and i <= 2)
                    match SaveManager.write(i + 1, Save.capture(world)) {
                        case Ok(_)  =>
                            let lines = slotLines();
                            { menu = Some(Menu.SaveSlots(lines)),
                              ui = fillMenu(lines, world#ui) | world }
                        case Err(_) => world
                    }
                else world
            case Some(Menu.LoadSlots(_)) =>
                if (0 <= i and i <= 2) {
                    let d: Option[Save.Data] = SaveManager.read(i + 1);
                    match d {
                        case Some(data) => Save.restore(data, closeMenu(world))
                        case None       => world
                    }
                }
                else world
        }

    /// F1 リロード: 部屋・キャラ・UI を読み直す。失敗した分は元の表示のまま残し、エラーを画面に出す。
    pub def reloadDocs(world: World): World \ {Fs.FileRead} =
        let (ui2, uiErrs) = UiSpec.reloadAllWithReport(world#ui);
        let uiMsgs = uiErrs |> List.map(entry -> { let (rootName, msg) = entry; "${rootName}: ${msg}" });
        let (rooms2, sceneMsgs) = match Scene.loadAll(Game.scenePaths()) {
            case Ok(rooms) => (rooms, Nil)
            case Err(e)    => (world#rooms, JsonCompat.describe(e) :: Nil)
        };
        let (sheet2, charaMsgs) = match CharaSprite.load(Game.charaPath()) {
            case Ok(sheet) => (sheet, Nil)
            case Err(e)    => (world#sprites, JsonCompat.describe(e) :: Nil)
        };
        let (icons2, itemMsgs) = match CharaSprite.load(Game.itemsPath()) {
            case Ok(sheet) => (sheet, Nil)
            case Err(e)    => (world#icons, JsonCompat.describe(e) :: Nil)
        };
        let msgs = List.flatten(sceneMsgs :: charaMsgs :: itemMsgs
            :: spriteGaps(sheet2, rooms2) :: iconGaps(icons2) :: uiMsgs :: Nil);
        { rooms = rooms2, sprites = sheet2, icons = icons2, ui = ui2,
          docError = if (List.isEmpty(msgs)) None else Some(String.intercalate(" / ", msgs))
          | world }
}
