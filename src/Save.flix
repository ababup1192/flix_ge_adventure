// Save — セーブデータ。World の進行状態を 1 件分の値に写し取り、JSON と往復させる。
// ファイルへの読み書きはエンジンの SaveManager(saves/slotN.json)に任せる。

mod Save {

    /// セーブ 1 件分。部屋・位置・向き・フラグ・持ち物・選択・会話位置を持つ。
    pub enum Data {
        case Data({ room = String, x = Float64, y = Float64, fx = Float64, fy = Float64,
                    flags = List[String], inv = List[String], selected = Option[String],
                    talking = Option[(String, Int32)] })
    }

    /// いまの world からセーブデータを写し取る。
    pub def capture(world: World.World): Data =
        Data.Data({ room = world#room, x = world#player#x, y = world#player#y,
                    fx = world#facing#x, fy = world#facing#y,
                    flags = Set.toList(world#flags), inv = world#inv,
                    selected = world#selected, talking = world#talking })

    /// セーブデータを world へ書き戻す。会話中の記録があれば節へ入り直し、なければ窓を閉じる。
    pub def restore(data: Data, world: World.World): World.World =
        let Data.Data(d) = data;
        let base = { room = d#room, player = { x = d#x, y = d#y },
                     facing = { x = d#fx, y = d#fy }, flags = List.toSet(d#flags),
                     inv = d#inv, selected = d#selected | world };
        match d#talking {
            case Some((section, idx)) => World.reenter(section, idx, base)
            case None                 => { talking = None, kit = NovelKit.closed() | base }
        }

    /// スロット見出し用の短い説明(部屋名と持ち物の数)。
    pub def summary(data: Data): String =
        let Data.Data(d) = data;
        "${d#room}・もちもの${List.length(d#inv)}"
}

instance Saveable[Save.Data] {
    pub def toJson(value: Save.Data): Util.Json.Json =
        SaveCodec.encode(value)

    pub def fromJson(element: Util.Json.Json): Option[Save.Data] =
        SaveCodec.decode(element)
}

/// Save.Data の JSON エンコード/デコード本体。外からは Saveable 経由で使う。
mod SaveCodec {
    use Util.Json.Json
    use Util.Json.Json.{JObject, JString, JNumber, JNull}
    use JsonCodec.{expectObject, expectString, expectFloat, expectInt,
                   floatToBd, intToBd, encodeList, decodeList}

    /// フラットな 1 object に書き出す(selected と talking は null で「なし」)。
    pub def encode(data: Save.Data): Json =
        let Save.Data.Data(d) = data;
        JObject(Map#{
            "room"     => JString(d#room),
            "x"        => JNumber(floatToBd(d#x)),
            "y"        => JNumber(floatToBd(d#y)),
            "fx"       => JNumber(floatToBd(d#fx)),
            "fy"       => JNumber(floatToBd(d#fy)),
            "flags"    => encodeList(JString, d#flags),
            "inv"      => encodeList(JString, d#inv),
            "selected" => match d#selected {
                case Some(s) => JString(s)
                case None    => JNull
            },
            "talking"  => match d#talking {
                case Some((section, idx)) =>
                    JObject(Map#{ "section" => JString(section),
                                  "idx"     => JNumber(intToBd(idx)) })
                case None => JNull
            }
        })

    /// encode の逆。形式不一致(欠けや型違い)は None。
    pub def decode(element: Json): Option[Save.Data] =
        forM (
            obj      <- expectObject(element);
            roomJ    <- Map.get("room", obj);
            room     <- expectString(roomJ);
            xJ       <- Map.get("x", obj);
            x        <- expectFloat(xJ);
            yJ       <- Map.get("y", obj);
            y        <- expectFloat(yJ);
            fxJ      <- Map.get("fx", obj);
            fx       <- expectFloat(fxJ);
            fyJ      <- Map.get("fy", obj);
            fy       <- expectFloat(fyJ);
            flagsJ   <- Map.get("flags", obj);
            flags    <- decodeList(expectString, flagsJ);
            invJ     <- Map.get("inv", obj);
            inv      <- decodeList(expectString, invJ);
            selected <- decodeSelected(obj);
            talking  <- decodeTalking(obj)
        ) yield Save.Data.Data({ room = room, x = x, y = y, fx = fx, fy = fy,
                                 flags = flags, inv = inv,
                                 selected = selected, talking = talking })

    /// "selected": null なら None、文字列なら Some。キー欠けや型違いは形式不一致。
    def decodeSelected(obj: Map[String, Json]): Option[Option[String]] =
        match Map.get("selected", obj) {
            case Some(JNull) => Some(None)
            case Some(j)     => expectString(j) |> Option.map(Some)
            case None        => None
        }

    /// "talking": null なら None、{section, idx} なら Some。それ以外は形式不一致。
    def decodeTalking(obj: Map[String, Json]): Option[Option[(String, Int32)]] =
        match Map.get("talking", obj) {
            case Some(JNull) => Some(None)
            case Some(j)     =>
                forM (
                    t        <- expectObject(j);
                    sectionJ <- Map.get("section", t);
                    section  <- expectString(sectionJ);
                    idxJ     <- Map.get("idx", t);
                    idx      <- expectInt(idxJ)
                ) yield Some((section, idx))
            case None        => None
        }
}
