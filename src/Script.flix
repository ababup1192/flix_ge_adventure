// Script — 台本(節ごとの拍)と、フラグ・持ち物による節の引き当て。
// 物語を足すのはこのファイルだけ。

mod Script {

    /// 台本の 1 拍(flix_ge_novel と同じ形)。
    pub enum Beat {
        case Say({ speaker = String, text = String })
        case Ask({ speaker = String, text = String,
                   options = List[{ label = String, goto = String }] })
        case Get({ item = String, text = String })    // 持ち物が増える(text は地の文で表示)
        case Lose({ item = String, text = String })   // 持ち物が減る
        case Flag({ name = String })                  // フラグを立てて次の拍へ(画面には出ない)
    }

    /// 台本(NPC の dialog フィールドが節名を指す)。
    pub def sections(): Map[String, List[Beat]] = Map#{
        "start" => Beat.Say({ speaker = "店主", text = "いらっしゃい。夜のこの時間は静かでいいよね。" })
                :: Beat.Ask({ speaker = "店主", text = "なにか飲んでいく?",
                              options = { label = "コーヒー", goto = "coffee" }
                                     :: { label = "紅茶", goto = "tea" }
                                     :: { label = "また今度", goto = "later" } :: Nil })
                :: Nil,
        "coffee" => Beat.Say({ speaker = "店主", text = "深煎りを淹れるよ。豆はうら通りの市で仕入れたんだ。" })
                 :: Beat.Say({ speaker = "", text = "— カップから細い湯気が立ちのぼった。" })
                 :: Nil,
        "tea" => Beat.Say({ speaker = "店主", text = "いい選択。今夜の茶葉はきれいな琥珀色が出るよ。" })
              :: Nil,
        "later" => Beat.Say({ speaker = "店主", text = "うん、いつでもどうぞ。うら通りのねこにもよろしく。" })
               :: Nil,
        "cat" => Beat.Say({ speaker = "ねこ", text = "なーん。" })
              :: Beat.Say({ speaker = "", text = "— おなかを すかせて いるようだ。" })
              :: Beat.Flag({ name = "cat_hungry" })
              :: Nil,
        "cat_feed" => Beat.Lose({ item = "煮干し", text = "— 煮干しを あげた。ねこは たいらげた。" })
                   :: Beat.Say({ speaker = "ねこ", text = "ゴロゴロ…" })
                   :: Beat.Get({ item = "ふるい鍵", text = "— ねこが くわえていた ふるい鍵 を 落とした。" })
                   :: Beat.Flag({ name = "cat_fed" })
                   :: Nil,
        "cat_happy" => Beat.Say({ speaker = "ねこ", text = "ゴロゴロ… なーん。" })
                    :: Nil,
        "cat_want" => Beat.Say({ speaker = "ねこ", text = "なーん!(煮干しを じっと見ている)" })
                   :: Nil,
        "master_cat" => Beat.Say({ speaker = "店主", text = "うら路地のねこ、また来てるのか。よく食べる子でね。" })
                     :: Beat.Get({ item = "煮干し", text = "— 煮干し を もらった。" })
                     :: Nil,
        "master_thanks" => Beat.Say({ speaker = "店主", text = "ねこにごはんをあげてくれたんだって? ありがとうね。" })
                        :: Beat.Ask({ speaker = "店主", text = "なにか飲んでいく?",
                                      options = { label = "コーヒー", goto = "coffee" }
                                             :: { label = "紅茶", goto = "tea" }
                                             :: { label = "また今度", goto = "later" } :: Nil })
                        :: Nil,
        "backdoor_locked" => Beat.Say({ speaker = "", text = "— 扉には鍵がかかっている。" })
                          :: Nil,
        "backdoor_hint" => Beat.Say({ speaker = "", text = "— 鍵穴がある。ふるい鍵が 合いそうだ。(もちものを 選んで 使う)" })
                        :: Nil,
        "backdoor_unlock" => Beat.Say({ speaker = "", text = "— ふるい鍵が 音を立てて回った。" })
                          :: Beat.Flag({ name = "door_open" })
                          :: Nil,
        "backdoor_open" => Beat.Say({ speaker = "", text = "— 扉は開いている。" })
                        :: Nil,
        "chest" => Beat.Say({ speaker = "", text = "— ほこりをかぶった箱だ。中で何かが光っている。" })
                :: Beat.Get({ item = "古いコイン", text = "— 古いコイン を 手に入れた。" })
                :: Beat.Flag({ name = "got_coin" })
                :: Nil,
        "chest_empty" => Beat.Say({ speaker = "", text = "— 空っぽの箱だ。" })
                      :: Nil,
        "master_coin" => Beat.Say({ speaker = "店主", text = "それ…! 開店のときに配った 記念コインだ。倉庫にしまい込んだと思ってた" })
                      :: Beat.Lose({ item = "古いコイン", text = "— コインを 店主に わたした。" })
                      :: Beat.Say({ speaker = "店主", text = "ありがとう。今夜は コーヒーを ごちそうするよ" })
                      :: Beat.Flag({ name = "ending" })
                      :: Nil,
        "master_after" => Beat.Say({ speaker = "店主", text = "コインは カウンターに 飾ったよ。また来てね" })
                       :: Nil,
        "master_niboshi" => Beat.Say({ speaker = "店主", text = "お、煮干しかい。うら路地のねこの好物だよ" })
                         :: Nil,
        "master_key" => Beat.Say({ speaker = "店主", text = "古い鍵だね。…うら路地の倉庫の鍵に似てるな" })
                     :: Nil,
        "cat_coin" => Beat.Say({ speaker = "ねこ", text = "なーん?" })
                   :: Beat.Say({ speaker = "", text = "— ねこは コインに 興味がないようだ。" })
                   :: Nil,
        "cat_key" => Beat.Say({ speaker = "ねこ", text = "なー。" })
                  :: Beat.Say({ speaker = "", text = "— しっぽで 鍵を ぱしっと はたかれた。" })
                  :: Nil,
        "backdoor_nouse" => Beat.Say({ speaker = "", text = "— それでは 開きそうにない。" })
                         :: Nil
    }

    /// 台本の Get で増えるアイテム名(重複なし)。items.json のアイコンとの突き合わせに使う。
    pub def itemNames(): List[String] =
        sections()
            |> Map.valuesOf
            |> List.flatten
            |> List.filterMap(beat -> match beat {
                case Beat.Get(g) => Some(g#item)
                case _           => None
            })
            |> List.distinct

    /// NPC や spot の dialog 名を、フラグ・持ち物・選択中の持ち物で実際の節へ引き当てる。
    /// 持っているだけでは使わず、枠で「選んだ」ものだけが使われる。
    /// 選択中アイテムの専用反応が最優先(専用 > 進行 > 汎用)。雰囲気台詞ではアイテムは減らない。
    pub def resolve(dialog: String, flags: Set[String], inv: List[String], selected: Option[String]): String =
        match dialog {
            case "start" =>
                if (selected == Some("古いコイン")) "master_coin"
                else if (selected == Some("煮干し")) "master_niboshi"
                else if (selected == Some("ふるい鍵")) "master_key"
                else if (Set.memberOf("ending", flags)) "master_after"
                else if (Set.memberOf("cat_fed", flags)) "master_thanks"
                else if (Set.memberOf("cat_hungry", flags) and not List.memberOf("煮干し", inv)) "master_cat"
                else "start"
            case "cat" =>
                if (selected == Some("煮干し")) "cat_feed"
                else if (selected == Some("古いコイン")) "cat_coin"
                else if (selected == Some("ふるい鍵")) "cat_key"
                else if (Set.memberOf("cat_fed", flags)) "cat_happy"
                else if (Set.memberOf("cat_hungry", flags) and List.memberOf("煮干し", inv)) "cat_want"
                else "cat"
            case "backdoor" =>
                if (Set.memberOf("door_open", flags)) "backdoor_open"
                else if (selected == Some("ふるい鍵")) "backdoor_unlock"
                else if (Option.nonEmpty(selected)) "backdoor_nouse"
                else if (List.memberOf("ふるい鍵", inv)) "backdoor_hint"
                else "backdoor_locked"
            case "chest" =>
                if (Set.memberOf("got_coin", flags)) "chest_empty"
                else "chest"
            case other => other
        }
}
