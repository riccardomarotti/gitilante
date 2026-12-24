// Patch reconstruction and application.
//
// Turns parts of a parsed diff back into unified diff text that `git apply`
// accepts, and applies patches with a mandatory dry run first: a patch built
// from an outdated diff must never modify the repository.

///| What a patch is applied to.
#derive(Eq, @debug.Debug)
pub(all) enum ApplyTarget {
  /// The index only (`git apply --cached`), leaving the working tree untouched.
  Index
  /// The working tree (`git apply`), leaving the index untouched.
  WorkTree
}

///| Checks that `patch` applies cleanly, then applies it.
///
/// The check is a dry run (`git apply --check`): if it fails the repository is
/// left untouched and `@error.GitBackendError::PatchDoesNotApply` is raised.
/// `reverse` applies the patch backwards, undoing the change it describes.
pub async fn apply(
  root : String,
  patch : Bytes,
  target : ApplyTarget,
  reverse : Bool,
) -> Unit raise {
  let args = ["apply", ..(if target is Index { ["--cached"] } else { [] }), ..(if reverse { ["--reverse"] } else { [] })]
  // Dry run first: never modify anything on a stale or conflicting patch.
  let check_args = [..args, "--check", "-"]
  try {
    ignore(@command.run_with_stdin(root, check_args, Some(patch)))
  } catch {
    @error.Git(git_error) =>
      raise @error.patch_does_not_apply(git_error.stderr)
    err => raise err
  }
  ignore(@command.run_with_stdin(root, [..args, "-"], Some(patch)))
}

///| Rebuilds a minimal valid patch containing only `hunk` of `file`.
///
/// The patch repeats the file's `diff --git` line and its extended headers
/// verbatim, then the selected hunk, so it applies exactly like the original
/// diff while touching only that hunk.
pub fn single_hunk_patch(file : @mdiff.FileDiff, hunk : @mdiff.Hunk) -> Bytes {
  let patch = patch_header(file)
  append_hunk(patch, hunk)
  patch.to_bytes()
}

///| The full raw patch for one file, independent of folding and rendering.
pub fn file_patch(file : @mdiff.FileDiff) -> Bytes {
  let patch = patch_header(file)
  for hunk in file.hunks {
    append_hunk(patch, hunk)
  }
  patch.to_bytes()
}

fn patch_header(file : @mdiff.FileDiff) -> @buffer.Buffer {
  let patch = @buffer.Buffer()
  push_line(patch, file.header)
  for line in file.metadata {
    push_line(patch, line)
  }
  patch
}

fn append_hunk(patch : @buffer.Buffer, hunk : @mdiff.Hunk) -> Unit {
  push_line(patch, hunk.header)
  for line in hunk.lines {
    patch.write_byte(marker(line.kind))
    patch.write_bytesview(line.content.exact_view())
    patch.write_byte(b'\n')
  }
}

///| Only ordinary modified text hunks are safe for partial application.
pub fn supports_selected_lines(file : @mdiff.FileDiff, hunk : @mdiff.Hunk) -> Bool {
  file.status == @mdiff.Modified &&
  !file.binary &&
  !file.metadata.any(line => line.has_prefix(b"old mode ") || line.has_prefix(b"new mode ")) &&
  !hunk.lines.any(line => line.kind == @mdiff.NoNewlineMarker)
}

///| Rebuilds one hunk with only the selected changed lines.
///
/// For forward application, unselected deletions become context and additions
/// disappear. Reverse application instead keeps the new-side text as context.
/// Raw bytes are preserved so non-UTF-8 lines remain safe to apply.
pub fn selected_lines_patch(
  file : @mdiff.FileDiff,
  hunk : @mdiff.Hunk,
  selected : Array[Int],
) -> Bytes raise {
  selected_lines_patch_for_direction(file, hunk, selected, false)
}

///| When reversing a patch, unselected lines must match the new side of the
///| diff (the current index or worktree), not the old side.
pub fn selected_lines_patch_for_direction(
  file : @mdiff.FileDiff,
  hunk : @mdiff.Hunk,
  selected : Array[Int],
  reverse : Bool,
) -> Bytes raise {
  if !supports_selected_lines(file, hunk) || selected.is_empty() {
    raise @error.invalid_line_selection()
  }
  let indexes = selected.copy()
  indexes.sort()
  let unique : Array[Int] = []
  for index in indexes {
    if unique.is_empty() || unique[unique.length() - 1] != index {
      unique.push(index)
    }
  }
  if unique.length() != selected.length() {
    raise @error.invalid_line_selection()
  }
  for index in unique {
    if index >= hunk.lines.length() {
      raise @error.invalid_line_selection()
    }
    let kind = hunk.lines[index].kind
    if kind != @mdiff.Addition && kind != @mdiff.Deletion {
      raise @error.invalid_line_selection()
    }
  }
  let lines : Array[(@mdiff.DiffLineKind, Bytes)] = []
  let mut old_count = 0
  let mut new_count = 0
  for index, line in hunk.lines {
    let chosen = unique.contains(index)
    let kind = if !chosen && !reverse && line.kind == @mdiff.Addition {
      continue
    } else if !chosen && reverse && line.kind == @mdiff.Deletion {
      continue
    } else if !chosen && !reverse && line.kind == @mdiff.Deletion {
      @mdiff.Context
    } else if !chosen && reverse && line.kind == @mdiff.Addition {
      @mdiff.Context
    } else {
      line.kind
    }
    if kind != @mdiff.Addition {
      old_count += 1
    }
    if kind != @mdiff.Deletion {
      new_count += 1
    }
    lines.push((kind, line.content))
  }
  let patch = patch_header(file)
  push_line(patch, @utf8.encode("@@ -\{hunk.old_start},\{old_count} +\{hunk.new_start},\{new_count} @@"))
  for (kind, content) in lines {
    patch.write_byte(marker(kind))
    patch.write_bytesview(content.exact_view())
    patch.write_byte(b'\n')
  }
  patch.to_bytes()
}

///| Unified diff marker byte of a line kind.
fn marker(kind : @mdiff.DiffLineKind) -> Byte {
  match kind {
    @mdiff.Context => b' '
    @mdiff.Addition => b'+'
    @mdiff.Deletion => b'-'
    @mdiff.NoNewlineMarker => b'\\'
  }
}

fn push_line(patch : @buffer.Buffer, line : Bytes) -> Unit {
  patch.write_bytesview(line.exact_view())
  patch.write_byte(b'\n')
}