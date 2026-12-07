///|
extern "js" fn read(path : String) -> FixedArray[String] =
  #| path => {
  #|   const fs = process.getBuiltinModule("fs");
  #|   try {
  #|     const fd = fs.openSync(path, "r");
  #|     try {
  #|       const stat = fs.fstatSync(fd);
  #|       if (!stat.isFile() || stat.size > 4000000) return ["", "expected regular file at most 4 MB"];
  #|       const bytes = Buffer.alloc(4000001);
  #|       let length = 0;
  #|       while (length < bytes.length) {
  #|         const count = fs.readSync(fd, bytes, length, bytes.length - length, null);
  #|         if (!count) break;
  #|         length += count;
  #|       }
  #|       if (length > 4000000) return ["", "input grew beyond 4 MB"];
  #|       return [new TextDecoder("utf8", {fatal: true}).decode(bytes.subarray(0, length)), ""];
  #|     } finally { fs.closeSync(fd); }
  #|   } catch (error) {
  #|     return ["", error.code ?? "invalid UTF-8 or file read failure"];
  #|   }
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
    let input = read(args[2])
    if input[1] != "" {
      raise @flow.InvalidModel("cannot read input: " + input[1])
    }
    let report = @flow.execute(@json.parse(input[0]))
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
