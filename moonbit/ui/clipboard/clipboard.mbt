// Text-only clipboard actions: construct the exact payload text before
// touching the clipboard. Invalid UTF-8 is rejected.

///| A copy action request.
pub(all) enum CopyAction {
  /// Copy a repository-relative path.
  Path(String)
  /// Copy an absolute path (the relative path joined with the root).
  AbsolutePath(String)
  /// Copy the full patch of one file.
  FileDiff(@mdiff.FileDiff)
  /// Copy the patch of a single hunk.
  HunkDiff(@mdiff.FileDiff, @mdiff.Hunk)
  /// Copy arbitrary text (e.g. a selected snippet).
  Text(String)
  /// Copy the commit object name.
  CommitSha(@mcommit.Commit)
  /// Copy the commit summary (SHA, subject, author).
  CommitInfo(@mcommit.Commit)
}

///| Constructs the exact text before attempting any clipboard write.
///
/// Returns the text and the user-facing confirmation, or an error message.
pub fn payload(
  action : CopyAction,
  root : String,
) -> Result[(String, String), String] {
  match action {
    Path(path) => Ok((path, "Path copied"))
    AbsolutePath(path) =>
      if path.has_prefix("/") {
        Err("Path cannot be copied as text")
      } else {
        Ok((join_path(root, path), "Absolute path copied"))
      }
    FileDiff(file) =>
      match diff_text(@patch.file_patch(file)) {
        Ok(text) => Ok((text, "Diff copied"))
        Err(detail) => Err(detail)
      }
    HunkDiff(file, hunk) =>
      match diff_text(@patch.single_hunk_patch(file, hunk)) {
        Ok(text) => Ok((text, "Hunk diff copied"))
        Err(detail) => Err(detail)
      }
    Text(text) => Ok((text, "Text copied"))
    CommitSha(commit) => Ok((commit.oid, "Commit SHA copied"))
    CommitInfo(commit) => Ok((commit_info(commit), "Commit info copied"))
  }
}

///| True when the text is valid UTF-8 (paths and patch bytes must be exact).
pub fn diff_text(bytes : Bytes) -> Result[String, String] {
  try {
    Ok(@utf8.decode(bytes.exact_view()).to_string())
  } catch {
    _ => Err("Diff cannot be copied as text")
  }
}

///| The commit summary copied by the CommitInfo action.
pub fn commit_info(commit : @mcommit.Commit) -> String {
  let author = if commit.author_email.is_empty() {
    commit.author_name
  } else {
    "\{commit.author_name} <\{commit.author_email}>"
  }
  "Commit: \{commit.oid}\nSubject: \{commit.subject}\nAuthor: \{author}"
}

///| Joins a relative path under an absolute root.
fn join_path(root : String, relative : String) -> String {
  if relative == "" {
    return root
  }
  if root.has_suffix("/") {
    "\{root}\{relative}"
  } else {
    "\{root}/\{relative}"
  }
}