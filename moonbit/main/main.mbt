// Gitilante application entry point (MoonBit port).
//
// Usage: `gitilante [path]` opens the repository containing `path` (default:
// the current directory) in the GUI; a file path opens its File History.

let version : String = "0.9.3"

let usage : String = "Usage: gitilante [path]\n\nIf <path> is a directory, opens the Git repository containing it.\nIf <path> is a file, opens that file's history in its containing repository.\nWhen <path> is omitted, the current directory is used.\n\nOptions:\n  -h, --help     Show this help\n  -V, --version  Show the version\n\nThe Arch package also installs the short name `gila`.\n\nShortcuts:\n  Ctrl+R         Refresh\n  Ctrl+Q         Quit\n  S              Stage the focused hunk\n  U              Unstage the focused hunk\n  D              Discard the focused hunk (asks for confirmation)\n  R              Revert the focused hunk of a commit\n"

enum Args {
  ShowHelp
  ShowVersion
  Open(String)
}

fn parse_args(args : Array[String]) -> Result[Args, String] {
  let positional : Array[String] = []
  let mut only_paths = false
  for arg in args {
    if !only_paths {
      if arg == "--" {
        only_paths = true
        continue
      }
      if arg == "-h" || arg == "--help" {
        return Ok(ShowHelp)
      }
      if arg == "-V" || arg == "--version" {
        return Ok(ShowVersion)
      }
      if arg.has_prefix("-") {
        return Err("unknown option: \{arg}")
      }
    }
    positional.push(arg)
  }
  match positional.length() {
    0 => Ok(Open("."))
    1 => Ok(Open(positional[0]))
    _ => Err("too many paths given")
  }
}

async fn main {
  // The external GLib event loop must be installed before any async code.
  @ffi.install()
  let args : Array[String] = []
  let raw = @env.args()
  for index, value in raw {
    if index > 0 {
      args.push(value)
    }
  }
  let path = match parse_args(args) {
    Ok(ShowHelp) => {
      @ffi.write_stdout(usage)
      return
    }
    Ok(ShowVersion) => {
      println("gitilante \{version}")
      return
    }
    Ok(Open(path)) => path
    Err(message) => {
      eprintln("error: \{message}\n\n\{usage}")
      @env.exit(2)
      return
    }
  }
  let resolved = try {
    @cli.resolve_open_target(path)
  } catch {
    err => {
      eprintln(error_message(err))
      @env.exit(1)
      return
    }
  }
  let (repo, view) = resolved
  @app.run(repo, view)
}

///| Human-readable message for an error value raised by the CLI resolver.
fn error_message(err : Error) -> String {
  match err {
    @error.NotARepository(path) => "Not a Git repository: \{path}"
    @error.PathNotFound(path) => "Path does not exist: \{path}"
    @error.InvalidPath(path) => "Cannot open this path: \{path}"
    @error.Io(detail) => "Could not run Git.\n\n\{detail}"
    @error.Git(git_error) => "Git command failed.\n\n\{git_error.stderr}"
    _ => err.to_string()
  }
}
