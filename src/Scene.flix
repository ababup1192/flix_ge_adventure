// Scene — 部屋の宣言(assets/scenes/*.scene.json)を読む。エンジンは JSON の読み方しか知らず、
// kind ごとのフィールドの意味(wall/prop/npc/door)は**このゲームが決める** — scene.json は
// ゲーム解釈型の宣言データ。parse は純粋で、間違いはエンティティ位置付きで loud に断る。

mod Scene {
    use Util.Json.Json
    use Util.Json.Json.JArray
    use Util.Json.JsonError
    use JsonCompat.PathTag.Root

    pub enum Entity {
        case Wall({ x = Float64, y = Float64, w = Float64, h = Float64 })
        case Prop({ x = Float64, y = Float64, shape = String, flag = Option[String] })
        case Npc({ x = Float64, y = Float64, name = String, dialog = String, sprite = String })
        case Door({ x = Float64, y = Float64, w = Float64, h = Float64,
                    goto = String, at = Vec2.Vec2, flag = Option[String] })
        case Spot({ x = Float64, y = Float64, w = Float64, h = Float64,
                    dialog = String, until = Option[String] })
    }

    pub type alias Room = {
        name = String,       // 部屋の識別名(door の goto が指す)
        label = String,      // 画面のバナーに出す表示名
        entry = Vec2.Vec2,   // JSON キーは "spawn"(spawn は Flix の予約語なのでフィールド名だけ entry)
        floor = Color,       // 床の色("floor": "@名前")
        shade = Float64,     // 部屋の薄暗さ 0〜1(省略時 0 = 明るい)
        entities = List[Entity]  // 部屋の中身(壁・小物・NPC・spot・ドア)
    }

    /// エンティティの kind の一覧。parse の unknown エラーと schema のドリフト検査が同じ表を見る。
    pub def entityKinds(): List[String] =
        "wall" :: "prop" :: "npc" :: "door" :: "spot" :: Nil

    /// View が描ける小物の種類。ここに無い shape は parse で断る(実行時に黙って消えない)。
    pub def propShapes(): List[String] =
        "table" :: "counter" :: "plant" :: "crate" :: "lamp" :: "rug" :: "trashcan" :: "bag" :: "window" :: "coin" :: Nil

    // ── parse(純粋) ──

    pub def parse(json: Json): Result[JsonError, Room] =
        forM (
            top      <- JsonCompat.asObject("scene", json);
            _v       <- JsonCompat.checkVersion("scene", top);
            name     <- (JsonCompat.getAtKey(Root, "name", top): Result[JsonError, String]);
            label    <- (JsonCompat.getAtKey(Root, "label", top): Result[JsonError, String]);
            entry    <- JsonCompat.atNode(name, vec2At("spawn", top));
            floor    <- JsonCompat.atNode(name, Palette.colorAt("floor", top));
            shade    <- JsonCompat.atNode(name, shadeAt(top));
            entities <- parseEntities(name, top)
        ) yield { name = name, label = label, entry = entry, floor = floor, shade = shade, entities = entities }

    def parseEntities(sceneName: String, top: Map[String, Json]): Result[JsonError, List[Entity]] =
        match Map.get("entities", top) {
            case None              => Ok(Nil)
            case Some(JArray(arr)) =>
                Result.traverse(entry -> {
                    let (i, json) = entry;
                    JsonCompat.atNode("${sceneName}.entities[${i}]", parseEntity(json))
                }, List.zipWithIndex(Vector.toList(arr)))
            case Some(_)           => Err(JsonCompat.jsonError(Root, Set#{"entities must be an array"}))
        }

    def parseEntity(json: Json): Result[JsonError, Entity] =
        forM (
            m    <- JsonCompat.asObject("entity", json);
            kind <- (JsonCompat.getAtKey(Root, "kind", m): Result[JsonError, String]);
            e    <- parseKind(kind, m)
        ) yield e

    def parseKind(kind: String, m: Map[String, Json]): Result[JsonError, Entity] =
        match kind {
            case "wall" => forM (
                x <- JsonCompat.numAt("x", m); y <- JsonCompat.numAt("y", m);
                w <- JsonCompat.numAt("w", m); h <- JsonCompat.numAt("h", m)
            ) yield Entity.Wall({ x = x, y = y, w = w, h = h })
            case "prop" => forM (
                x     <- JsonCompat.numAt("x", m); y <- JsonCompat.numAt("y", m);
                shape <- (JsonCompat.getAtKey(Root, "shape", m): Result[JsonError, String]);
                _ok   <- if (List.memberOf(shape, propShapes())) Ok(())
                         else Err(JsonCompat.jsonError(Root, Set#{
                             "unknown prop shape '${shape}' (known: ${String.intercalate(", ", propShapes())})"}));
                // flag はドアと対の汎用機構: このフラグが立つまで存在しない(省略時は最初から有る)。
                flag  <- (JsonCompat.getAtKeyOpt(Root, "flag", m): Result[JsonError, Option[String]])
            ) yield Entity.Prop({ x = x, y = y, shape = shape, flag = flag })
            case "npc" => forM (
                x      <- JsonCompat.numAt("x", m); y <- JsonCompat.numAt("y", m);
                name   <- (JsonCompat.getAtKey(Root, "name", m): Result[JsonError, String]);
                dialog <- (JsonCompat.getAtKey(Root, "dialog", m): Result[JsonError, String]);
                sprite <- (JsonCompat.getAtKey(Root, "sprite", m): Result[JsonError, String])
            ) yield Entity.Npc({ x = x, y = y, name = name, dialog = dialog, sprite = sprite })
            case "door" => forM (
                x    <- JsonCompat.numAt("x", m); y <- JsonCompat.numAt("y", m);
                w    <- JsonCompat.numAt("w", m); h <- JsonCompat.numAt("h", m);
                goto <- (JsonCompat.getAtKey(Root, "goto", m): Result[JsonError, String]);
                at   <- vec2At("at", m);
                flag <- (JsonCompat.getAtKeyOpt(Root, "flag", m): Result[JsonError, Option[String]])
            ) yield Entity.Door({ x = x, y = y, w = w, h = h, goto = goto, at = at, flag = flag })
            case "spot" => forM (
                x      <- JsonCompat.numAt("x", m); y <- JsonCompat.numAt("y", m);
                w      <- JsonCompat.numAt("w", m); h <- JsonCompat.numAt("h", m);
                dialog <- (JsonCompat.getAtKey(Root, "dialog", m): Result[JsonError, String]);
                until  <- (JsonCompat.getAtKeyOpt(Root, "until", m): Result[JsonError, Option[String]])
            ) yield Entity.Spot({ x = x, y = y, w = w, h = h, dialog = dialog, until = until })
            case unknown =>
                Err(JsonCompat.jsonError(Root, Set#{
                    "unknown entity kind '${unknown}' (known: ${String.intercalate(", ", entityKinds())})"}))
        }

    /// 部屋の薄暗さ(省略時 0)。0〜1 の外は書き損じとして断る。
    def shadeAt(top: Map[String, Json]): Result[JsonError, Float64] =
        (JsonCompat.getAtKeyOpt(Root, "shade", top): Result[JsonError, Option[Float64]])
            |> Result.map(Option.getWithDefault(0.0))
            |> Result.flatMap(v ->
                if (v < 0.0 or v > 1.0)
                    Err(JsonCompat.jsonError(Root, Set#{"shade must be between 0 and 1 (got ${v})"}))
                else Ok(v))

    def vec2At(key: String, m: Map[String, Json]): Result[JsonError, Vec2.Vec2] =
        forM (
            o <- (JsonCompat.getAtKey(Root, key, m): Result[JsonError, Map[String, Json]]);
            x <- JsonCompat.numAt("x", o);
            y <- JsonCompat.numAt("y", o)
        ) yield ({ x = x, y = y }: Vec2.Vec2)

    // ── load(IO はここだけ。全部屋を起動時に読む — 遷移は純粋) ──

    /// 部屋ファイルを全部読み、ドアの行き先が実在することまで確かめて返す。
    pub def loadAll(paths: List[String]): Result[JsonError, Map[String, Room]] \ Fs.FileRead =
        let loaded = Result.traverse(path -> readRoom(path), paths);
        loaded |> Result.flatMap(rooms -> {
            let byName = rooms |> List.map(room -> (room#name, room)) |> List.toMap;
            checkDoors(byName) |> Result.map(_ -> byName)
        })

    pub def loadAllOrBug(paths: List[String]): Map[String, Room] \ Fs.FileRead =
        match loadAll(paths) {
            case Ok(rooms) => rooms
            case Err(e)    => bug!("scenes: ${JsonCompat.describe(e)}")
        }

    def readRoom(path: String): Result[JsonError, Room] \ Fs.FileRead =
        JsonCompat.readJson(path) |> Result.flatMap(json -> parse(json))

    /// npc が参照するスプライト名で chara.json に無いもの(部屋名付きで列挙)。
    pub def missingSprites(known: Set[String], rooms: Map[String, Room]): List[String] =
        rooms |> Map.valuesOf |> List.flatMap(room ->
            room#entities |> List.filterMap(e -> match e {
                case Entity.Npc(n) =>
                    if (Set.memberOf(n#sprite, known)) None
                    else Some("${room#name}: npc '${n#name}' sprite '${n#sprite}' is not in chara.json")
                case _ => None
            }))

    /// 全ドアの goto が実在する部屋か(書き損じはロード時に落として画面で気づかせる)。
    def checkDoors(rooms: Map[String, Room]): Result[JsonError, Unit] =
        rooms |> Map.valuesOf |> List.flatMap(room ->
            room#entities |> List.filterMap(e -> match e {
                case Entity.Door(d) => if (Map.memberOf(d#goto, rooms)) None
                                       else Some("${room#name}: door goto '${d#goto}' is not a loaded scene")
                case _ => None
            }))
            |> msgs -> if (List.isEmpty(msgs)) Ok(())
                       else Err(JsonCompat.jsonError(Root, Set#{String.intercalate(" / ", msgs)}))
}
