// `git ls-files` for the Files search scope
// (GITILANTE_SEARCH_SPEC.md sections 13 and 54).
//
// The listing covers tracked files plus untracked, non-ignored files and is
// NUL-delimited, so paths with spaces, tabs or newlines survive intact.

///| Lists the working tree files relative to the repository root.
pub async fn working_tree_files(root : String) -> Array[String] raise {
  let output = @command.run(root, ["ls-files", "-co", "--exclude-standard", "-z"])
  parse(output.stdout)
}

///| Lists only the untracked, non-ignored files for the Contents scan
/// (GITILANTE_SEARCH_SPEC.md section 19).
pub async fn untracked_files(root : String) -> Array[String] raise {
  let output = @command.run(root, ["ls-files", "--others", "--exclude-standard", "-z"])
  parse(output.stdout)
}

///| Parses the NUL-delimited file list (GITILANTE_SEARCH_SPEC.md section 54).
pub fn parse(input : Bytes) -> Array[String] {
  let files = []
  let mut start = 0
  let mut index = 0
  while index < input.length() {
    if input[index] == 0 {
      let piece = input.exact_view(start=start, end=index)
      if !piece.is_empty() {
        files.push(@utf8.decode_lossy(piece))
      }
      start = index + 1
    }
    index += 1
  }
  if start < input.length() {
    files.push(@utf8.decode_lossy(input.exact_view(start=start, end=input.length())))
  }
  files
}