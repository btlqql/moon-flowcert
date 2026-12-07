///|
extern "js" fn read(path : String) -> String =
  #| path => {
  #|   const fs = process.getBuiltinModule("fs");
  #|   const stat = fs.statSync(path);
  #|   if (!stat.isFile() || stat.size > 4000000) throw Error("expected file at most 4 MB");
  #|   const bytes = fs.readFileSync(path);
  #|   if (bytes.length > 4000000) throw Error("input grew beyond 4 MB");
  #|   return new TextDecoder("utf8", {fatal: true}).decode(bytes);
  #| }

///|
extern "js" fn exit_code(code : Int32) -> Unit =
  #| code => { process.exitCode = code; }

///|
fn main {
  try {
    let args = @env.args()
    if args.length() != 3 {
      raise @flow.InvalidModel(
        "Usage: moon run cmd/main --target js -- REQUEST.json",
      )
    }
    let report = @flow.execute(@json.parse(read(args[2])))
    println(report.stringify())
    if report is Object(fields) && fields.get("verified") == Some(Json(false)) {
      exit_code(1)
    }
  } catch {
    error => {
      let (kind, message) = match error {
        @flow.InvalidModel(text) => ("invalid_model", text)
        @flow.ResourceLimit(text) => ("resource_limit", text)
        _ => ("input_error", error.to_string())
      }
      println(
        Json::object({
          "error": Json::string(kind),
          "message": Json::string(message),
        }).stringify(),
      )
      exit_code(2)
    }
  }
}
