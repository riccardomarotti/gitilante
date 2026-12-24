// CLI open-target resolution (GITILANTE_CLI_FILE_HISTORY_SPEC.md).
//
// The meaning of the command line `path` depends on what it is on the
// filesystem (§1):
//
// - a real directory opens the containing repository normally;
// - anything else that exists opens the File History of that path.
//
// Classification happens before `Repository::discover` because discovery
// runs `git -C <directory>` and Git requires a directory there (§4). The
// resolver is pure CLI logic: it never touches the GUI.

///| What the UI must show after its first successful refresh (§11).
#derive(Eq, @debug.Debug)
pub(all) enum InitialView {
  /// The normal repository view.
  Repository
  /// File History of a repository-relative path.
  FileHistory(String)
}

///| Resolves the command line `path` against the process working directory.
pub async fn resolve_open_target(
  path : String,
) -> (@repository.Repository, InitialView) raise {
  let cwd = match @env.current_dir() {
    Some(cwd) => cwd
    None => {
      raise @error.io_error("resolve current directory")
    }
  }
  resolve_open_target_in(cwd, path)
}

///| Resolves `path` against an explicit working directory (§28-§35).
pub async fn resolve_open_target_in(
  cwd : String,
  path : String,
) -> (@repository.Repository, InitialView) raise {
  let absolute = if path.has_prefix("/") {
    path
  } else {
    join_path(cwd, path)
  }
  // `symlink_metadata` does not follow links (§5): only real directories are
  // traversed; a versioned symlink is a File History target even when its
  // final target is a directory.
  let kind = try {
    @fs.kind(absolute, follow_symlink=false)
  } catch {
    @os_error.OsError(error_kind, ..) =>
      if @os_error.Kind::equal(error_kind, @os_error.NotFound) {
        raise @error.path_not_found(absolute)
      } else {
        raise @error.io_error("stat \{absolute}")
      }
    err => raise @error.io_error("stat \{absolute}: \{err.to_string()}")
  }
  if kind is Directory {
    let repo = @repository.discover(absolute)
    return (repo, Repository)
  }
  // Everything else that exists is a file-like path (§5, §19).
  let parent = match parent_path(absolute) {
    Some(parent) => if parent != "" { parent } else { "." }
    None => "."
  }
  let repo = @repository.discover(parent)
  // §10: normalize the parent directory only; the final component keeps the
  // name Git sees in the working tree, even when it is a symlink.
  let real_parent = @fs.realpath(parent)
  let name = match base_name(absolute) {
    Some(name) => name
    None => raise @error.invalid_path(path)
  }
  let absolute_file = join_path(real_parent, name)
  // `repo.root` is the source of truth for the repository-relative path (§9).
  let display_path = match strip_repo_prefix(absolute_file, repo.root) {
    Some(relative) => relative
    None => raise @error.invalid_path(absolute_file)
  }
  (repo, FileHistory(display_path))
}

///| Strips the repository root from an absolute file path (§9).
///
/// Falls back to the physical root when Git reported a root with a different
/// symlink resolution than the canonicalized parent.
async fn strip_repo_prefix(
  file : String,
  root : String,
) -> String? {
  match strip_prefix_path(file, root) {
    Some(relative) => Some(relative)
    None => {
      let real_root = try {
        @fs.realpath(root)
      } catch {
        _ => root
      }
      strip_prefix_path(file, real_root)
    }
  }
}

///| Removes a leading directory prefix from a path, including the separator.
fn strip_prefix_path(path : String, prefix : String) -> String? {
  if path == prefix {
    return Some("")
  }
  let with_sep = if prefix.has_suffix("/") { prefix } else { prefix + "/" }
  if path.has_prefix(with_sep) {
    Some(path.substring(start=with_sep.length(), end=path.length()))
  } else {
    None
  }
}

///| Distinguishes a missing path (§6) from other filesystem failures.
async fn lookup_kind(path : String) -> @fs.FileKind raise {
  @fs.kind(path, follow_symlink=false)
}

///| Joins a directory and a relative path with one separator.
fn join_path(base : String, relative : String) -> String {
  if base == "/" {
    "/\{relative}"
  } else if base.has_suffix("/") {
    "\{base}\{relative}"
  } else {
    "\{base}/\{relative}"
  }
}

///| The parent directory of a path, when it has one.
fn parent_path(path : String) -> String? {
  let trimmed = if path.has_suffix("/") && path.length() > 1 {
    path[:path.length() - 1].to_string()
  } else {
    path
  }
  match trimmed.rev_find("/") {
    Some(0) => Some("/")
    Some(index) => Some(trimmed.substring(start=0, end=index))
    None => None
  }
}

///| The final path component of a path.
fn base_name(path : String) -> String? {
  let trimmed = if path.has_suffix("/") && path.length() > 1 {
    path[:path.length() - 1].to_string()
  } else {
    path
  }
  if trimmed == "/" || trimmed == "" {
    return None
  }
  match trimmed.rev_find("/") {
    Some(index) =>
      if index + 1 < trimmed.length() {
        Some(trimmed.substring(start=index + 1, end=trimmed.length()))
      } else {
        None
      }
    None => Some(trimmed)
  }
}