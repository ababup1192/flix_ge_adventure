// CharaSprite — キャラの見た目の宣言(assets/chara.json)を読んで描く。パーツは足元中心からの
// オフセットで重ね、dz で重なり順をずらす。scene.json と同じく、間違いは
// スプライト名とパーツ位置付き(chara.cat[3] など)で loud に断る。

mod CharaSprite {
    use Util.Json.Json
    use Util.Json.Json.{JObject, JArray}
    use Util.Json.JsonError
    use JsonCompat.PathTag.Root

    pub enum Part {
        case Box({ dx = Float64, dy = Float64, w = Float64, h = Float64,
                   color = Color, rounded = Float64, outline = Option[Color],
                   dz = Int32, fade = Float32, facing = Vec2.Vec2 })
        case Circle({ dx = Float64, dy = Float64, r = Float64,
                      color = Color, dz = Int32, fade = Float32 })
        case Line({ dx = Float64, dy = Float64, tx = Float64, ty = Float64,
                    width = Float64, color = Color, dz = Int32, fade = Float32 })
    }

    /// 名前 → パーツ列。chara.json の "sprites" と同じ形。
    pub type alias Sheet = Map[String, List[Part]]

    /// パーツの種類の一覧。parse の unknown エラーと schema のドリフト検査が同じ表を見る。
    pub def partKinds(): List[String] =
        "box" :: "circle" :: "line" :: Nil

    // ── parse(純粋) ──

    pub def parse(json: Json): Result[JsonError, Sheet] =
        forM (
            top   <- JsonCompat.asObject("chara", json);
            _v    <- JsonCompat.checkVersion("chara", top);
            sheet <- spritesAt(top)
        ) yield sheet

    def spritesAt(top: Map[String, Json]): Result[JsonError, Sheet] =
        match Map.get("sprites", top) {
            case Some(JObject(m)) =>
                m |> Map.toList
                  |> Result.traverse(entry -> {
                        let (name, json) = entry;
                        parseParts(name, json) |> Result.map(parts -> (name, parts))
                     })
                  |> Result.map(List.toMap)
            case _ => Err(JsonCompat.jsonError(Root, Set#{"sprites must be an object of name -> parts"}))
        }

    def parseParts(name: String, json: Json): Result[JsonError, List[Part]] =
        match json {
            case JArray(arr) =>
                Result.traverse(entry -> {
                    let (i, j) = entry;
                    JsonCompat.atNode("chara.${name}[${i}]", parsePart(j))
                }, List.zipWithIndex(Vector.toList(arr)))
            case _ => Err(JsonCompat.jsonError(Root, Set#{"sprite '${name}' must be an array of parts"}))
        }

    def parsePart(json: Json): Result[JsonError, Part] =
        forM (
            m    <- JsonCompat.asObject("part", json);
            kind <- (JsonCompat.getAtKey(Root, "part", m): Result[JsonError, String]);
            p    <- parseKind(kind, m)
        ) yield p

    def parseKind(kind: String, m: Map[String, Json]): Result[JsonError, Part] =
        match kind {
            case "box" => forM (
                dx      <- JsonCompat.numAt("dx", m); dy <- JsonCompat.numAt("dy", m);
                w       <- JsonCompat.numAt("w", m);  h  <- JsonCompat.numAt("h", m);
                color   <- Palette.colorAt("color", m);
                rounded <- JsonCompat.numOr("rounded", 0.0, m);
                outline <- outlineAt(m);
                dz      <- dzAt(m); fade <- fadeAt(m); facing <- facingAt(m)
            ) yield Part.Box({ dx = dx, dy = dy, w = w, h = h, color = color, rounded = rounded,
                               outline = outline, dz = dz, fade = fade, facing = facing })
            case "circle" => forM (
                dx    <- JsonCompat.numAt("dx", m); dy <- JsonCompat.numAt("dy", m);
                r     <- JsonCompat.numAt("r", m);
                color <- Palette.colorAt("color", m);
                dz    <- dzAt(m); fade <- fadeAt(m)
            ) yield Part.Circle({ dx = dx, dy = dy, r = r, color = color, dz = dz, fade = fade })
            case "line" => forM (
                dx    <- JsonCompat.numAt("dx", m); dy <- JsonCompat.numAt("dy", m);
                tx    <- JsonCompat.numAt("tx", m); ty <- JsonCompat.numAt("ty", m);
                width <- JsonCompat.numAt("width", m);
                color <- Palette.colorAt("color", m);
                dz    <- dzAt(m); fade <- fadeAt(m)
            ) yield Part.Line({ dx = dx, dy = dy, tx = tx, ty = ty, width = width,
                                color = color, dz = dz, fade = fade })
            case unknown =>
                Err(JsonCompat.jsonError(Root, Set#{
                    "unknown part '${unknown}' (known: ${String.intercalate(", ", partKinds())})"}))
        }

    def dzAt(m: Map[String, Json]): Result[JsonError, Int32] =
        (JsonCompat.getAtKeyOpt(Root, "dz", m): Result[JsonError, Option[Int32]])
            |> Result.map(Option.getWithDefault(0))

    def fadeAt(m: Map[String, Json]): Result[JsonError, Float32] =
        JsonCompat.numOr("fade", 1.0, m) |> Result.map(Float64.truncateToFloat32)

    /// 視線への追従倍率(目のようなパーツだけが持つ)。無ければ動かない。
    def facingAt(m: Map[String, Json]): Result[JsonError, Vec2.Vec2] =
        match Map.get("facing", m) {
            case None => Ok(Vec2.zero())
            case Some(JObject(o)) => forM (x <- JsonCompat.numAt("x", o); y <- JsonCompat.numAt("y", o))
                                     yield ({ x = x, y = y }: Vec2.Vec2)
            case Some(_) => Err(JsonCompat.jsonError(Root, Set#{"facing must be { x, y }"}))
        }

    def outlineAt(m: Map[String, Json]): Result[JsonError, Option[Color]] =
        match Map.get("outline", m) {
            case None    => Ok(None)
            case Some(_) => Palette.colorAt("outline", m) |> Result.map(c -> Some(c))
        }

    // ── load(IO はここだけ) ──

    pub def load(path: String): Result[JsonError, Sheet] \ Fs.FileRead =
        JsonCompat.readJson(path) |> Result.flatMap(json -> parse(json))

    pub def loadOrBug(path: String): Sheet \ Fs.FileRead =
        match load(path) {
            case Ok(sheet) => sheet
            case Err(e)    => bug!("chara: ${JsonCompat.describe(e)}")
        }

    // ── 描画 ──

    /// 1 体ぶんの描画アイテム。pos は足元中心、facing は視線(facing 倍率を持つパーツだけ動く)。
    pub def draw(parts: List[Part], pos: Vec2.Vec2, facing: Vec2.Vec2): List[Render.PlacedItem] =
        drawAtZ(parts, pos, facing, Chara.zAt(pos#y))

    /// 基準 z を指定して描く(UI に重ねるアイコンなど、足元の奥行き以外の層に置くとき用)。
    pub def drawAtZ(parts: List[Part], pos: Vec2.Vec2, facing: Vec2.Vec2, baseZ: Int32): List[Render.PlacedItem] =
        parts |> List.map(p -> place(p, pos, facing, baseZ))

    /// 名前で引いて描く。無い名前はマゼンタの箱を出して目立たせる(黙って消さない)。
    pub def drawName(sheet: Sheet, name: String, pos: Vec2.Vec2, facing: Vec2.Vec2): List[Render.PlacedItem] =
        drawNameAtZ(sheet, name, pos, facing, Chara.zAt(pos#y))

    /// 名前で引いて、基準 z を指定して描く。無い名前はマゼンタの箱(z は baseZ)。
    pub def drawNameAtZ(sheet: Sheet, name: String, pos: Vec2.Vec2, facing: Vec2.Vec2, baseZ: Int32): List[Render.PlacedItem] =
        match Map.get(name, sheet) {
            case Some(parts) => drawAtZ(parts, pos, facing, baseZ)
            case None => Render.boxAt(pos, { x = 14.0, y = 14.0 }, Palette.magenta(), baseZ) :: Nil
        }

    def place(p: Part, pos: Vec2.Vec2, facing: Vec2.Vec2, z: Int32): Render.PlacedItem =
        match p {
            case Part.Box(b) =>
                let center = { x = pos#x + b#dx + facing#x * b#facing#x,
                               y = pos#y + b#dy + facing#y * b#facing#y };
                let item = Render.box({ x = b#w, y = b#h }, b#color, z + b#dz)
                    |> (it -> if (b#rounded > 0.0) Render.rounded(b#rounded, it) else it)
                    |> (it -> match b#outline {
                            case Some(oc) => Render.outline(oc, 1.0, it)
                            case None     => it
                        })
                    |> faded(b#fade);
                Render.atCenter(center, { x = b#w, y = b#h }, item)
            case Part.Circle(c) =>
                let placed = Render.circleAt({ x = pos#x + c#dx, y = pos#y + c#dy },
                                             c#r, c#color, z + c#dz);
                { at = placed#at, item = faded(c#fade, placed#item) }
            case Part.Line(l) =>
                let placed = Render.lineSeg({ x = pos#x + l#dx, y = pos#y + l#dy },
                                            { x = pos#x + l#tx, y = pos#y + l#ty },
                                            l#width, l#color, z + l#dz);
                { at = placed#at, item = faded(l#fade, placed#item) }
        }

    def faded(alpha: Float32, item: Render.Item): Render.Item =
        if (alpha < 1.0f32) Render.fade(alpha, item) else item
}
