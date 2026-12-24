// Open the current working-tree file in a configured editor or the desktop
// default. No Git commands, shell execution, waiting, or working-directory
// changes.

///| Why opening a file in the editor failed.
#derive(Eq, @debug.Debug)
pub(all) enum OpenError {
  MissingFile
  InvalidPath
  InvalidEditor(String)
  Spawn(String)
  DefaultApp(String)
}

///| The user-facing message for an open failure.
pub fn OpenError::message(self : OpenError) -> String {
  match self {
    MissingFile => "File does not exist in the working tree"
    InvalidPath | InvalidEditor(_) | Spawn(_) => "Could not open external editor"
    DefaultApp(_) => "Could not open this file with the default application"
  }
}

///| How the file should be opened.
#derive(Eq, @debug.Debug)
pub(all) enum EditorChoice {
  /// A configured command line (program followed by its arguments).
  Configured(Array[String])
  /// The desktop default application for the file type.
  DesktopDefault
}

///| A blank variable is treated as unset; a malformed nonblank value is an
///| error, not a reason to silently fall back to a different editor.
pub fn resolve_editor(
  gitilante : String?,
  visual : String?,
  editor : String?,
) -> Result[EditorChoice, OpenError] {
  let candidates = [gitilante, visual, editor]
  let mut chosen : String? = None
  for candidate in candidates {
    match candidate {
      Some(value) =>
        if chosen is None && value.trim(char_set=" \t\r\n").length() > 0 {
          chosen = Some(value)
        }
      None => ()
    }
  }
  let chosen = match chosen {
    Some(value) => value
    None => return Ok(DesktopDefault)
  }
  let argv = match shell_parse_argv(chosen) {
    Ok(argv) => argv
    Err(detail) => return Err(InvalidEditor(detail))
  }
  if argv.length() == 0 || argv[0].is_empty() {
    return Err(InvalidEditor("Empty editor command"))
  }
  Ok(Configured(argv))
}

///| Makes `relative` absolute under `root`; both must be relative/absolute
///| as the reference requires.
pub fn absolute_path(root : String, relative : String) -> Result[String, OpenError] {
  if !root.has_prefix("/") || relative.has_prefix("/") {
    return Err(InvalidPath)
  }
  if relative == "" {
    return Ok(root)
  }
  if root.has_suffix("/") {
    Ok("\{root}\{relative}")
  } else {
    Ok("\{root}/\{relative}")
  }
}

///| Constructs arguments without interpreting the filename as shell syntax.
pub fn invocation(
  argv : Array[String],
  absolute : String,
) -> (String, Array[String]) {
  let args : Array[String] = []
  for index in 1..<argv.length() {
    args.push(argv[index])
  }
  args.push(absolute)
  (argv[0], args)
}

///| True when a fine-grained shell-style argument parser accepts the text.
///|
///| Handles whitespace separation, single quotes (literal), double quotes
///| (with `\"`, `\\` and `\$` escapes) and backslash escapes outside quotes,
///| mirroring `g_shell_parse_argv` for editor command lines.
pub fn shell_parse_argv(command : String) -> Result[Array[String], String] {
  let argv : Array[String] = []
  let current = StringBuilder()
  let mut has_token = false
  let chars = command.iter().to_array()
  let mut index = 0
  let mut quote : Int = 0 // 0 none, 1 single, 2 double
  while index < chars.length() {
    let char = chars[index]
    if quote == 1 {
      if char == '\'' {
        quote = 0
      } else {
        current.write_char(char)
      }
      index += 1
    } else if quote == 2 {
      if char == '"' {
        quote = 0
        index += 1
      } else if char == '\\' && index + 1 < chars.length() {
        let next = chars[index + 1]
        if next == '"' || next == '\\' || next == '$' || next == '`' {
          current.write_char(next)
          index += 2
        } else {
          current.write_char(char)
          index += 1
        }
      } else {
        current.write_char(char)
        index += 1
      }
    } else if char == ' ' || char == '\t' || char == '\n' || char == '\r' {
      if has_token {
        argv.push(current.to_string())
        current.reset()
        has_token = false
      }
      index += 1
    } else if char == '\'' {
      quote = 1
      has_token = true
      index += 1
    } else if char == '"' {
      quote = 2
      has_token = true
      index += 1
    } else if char == '\\' {
      if index + 1 < chars.length() {
        current.write_char(chars[index + 1])
        has_token = true
        index += 2
      } else {
        return Err("unterminated backslash")
      }
    } else {
      current.write_char(char)
      has_token = true
      index += 1
    }
  }
  if quote != 0 {
    return Err(if quote == 1 { "unterminated single quote" } else { "unterminated double quote" })
  }
  if has_token {
    argv.push(current.to_string())
  }
  Ok(argv)
}