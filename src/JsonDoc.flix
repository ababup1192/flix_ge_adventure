// JsonDoc — scene.json / chara.json など宣言ドキュメントの共通の読み方。
// バージョン確認・ファイル読み込み・オブジェクトや数値の取り出しをここに集める。

mod JsonDoc {
    use Util.Json.Json
    use Util.Json.Json.JObject
    use Util.Json.JsonError
    use JsonCompat.PathTag.Root

    /// version が無いか 1 なら OK。それ以外は docName 入りの文で断る。
    pub def checkVersion(docName: String, top: Map[String, Json]): Result[JsonError, Unit] =
        match (JsonCompat.getAtKeyOpt(Root, "version", top): Result[JsonError, Option[Int32]]) {
            case Err(e)      => Err(e)
            case Ok(None)    => Ok(())
            case Ok(Some(1)) => Ok(())
            case Ok(Some(v)) => Err(JsonCompat.jsonError(Root, Set#{"unsupported ${docName} version ${v} (supported: 1)"}))
        }

    /// path のファイルを読んで JSON にする。読めない・崩れているときは Err で返す。
    pub def readJson(path: String): Result[JsonError, Json] \ Fs.FileRead =
        let content = run { Fs.ReadFile.read(path) } with Fs.ReadFile.runWithFileRead;
        content
            |> Result.mapErr(readError -> JsonCompat.jsonError(Root, Set#{"failed to read: ${readError}"}))
            |> Result.flatMap(text -> JsonCompat.parse(String.trim(text))
                |> Option.toOk(JsonCompat.jsonError(Root, Set#{"JSON parse failed: ${path}"})))

    /// JSON オブジェクトなら中身の Map を返す。違えば label 入りの文で断る。
    pub def asObject(label: String, json: Json): Result[JsonError, Map[String, Json]] =
        match json {
            case JObject(m) => Ok(m)
            case _          => Err(JsonCompat.jsonError(Root, Set#{"${label} must be a JSON object"}))
        }

    /// key の数値(必須)。
    pub def numAt(key: String, m: Map[String, Json]): Result[JsonError, Float64] =
        (JsonCompat.getAtKey(Root, key, m): Result[JsonError, Float64])

    /// key の数値(無ければ fallback)。
    pub def numOr(key: String, fallback: Float64, m: Map[String, Json]): Result[JsonError, Float64] =
        (JsonCompat.getAtKeyOpt(Root, key, m): Result[JsonError, Option[Float64]])
            |> Result.map(Option.getWithDefault(fallback))
}
