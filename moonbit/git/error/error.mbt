// Error types shared by the Git backend.

///| Failure of a single `git` invocation that ran but reported an error.
///
/// The full command line is kept for diagnostics: it is meant for logs and
/// error details, not for the primary user-facing message.
pub(all) struct GitError {
  /// The failed command, including its arguments.
  command : String
  /// Exit code of the process, if it terminated normally.
  exit_code : Int?
  /// Standard error of the process, trailing whitespace trimmed.
  stderr : String
}

///| Full diagnostic description: command line, exit code and stderr.
pub fn GitError::details(self : GitError) -> String {
  let code = match self.exit_code {
    Some(code) => code.to_string()
    None => "unknown"
  }
  "command: \{self.command}\nexit code: \{code}\nstderr: \{self.stderr}"
}

///| Errors produced by the Git backend.
pub suberror GitBackendError {
  /// `git` ran but reported an error.
  Git(GitError)
  /// The `git` executable could not be run; the message describes what
  /// happened, including the intended command.
  Io(String)
  /// The given path does not belong to a Git repository.
  NotARepository(String)
  /// The given path does not exist on the filesystem (CLI_FILE_HISTORY §6).
  PathNotFound(String)
  /// The path cannot be mapped to a repository or file identity
  /// (CLI_FILE_HISTORY §9-§10).
  InvalidPath(String)
  /// A patch (or its reverse) no longer applies cleanly: the repository
  /// changed after the diff it was built from was read.
  PatchDoesNotApply(String)
  /// A selected-line patch cannot be built from these indexes or this file.
  InvalidLineSelection
  /// A historical hunk cannot be reverted cleanly: the file has diverged
  /// since its commit (SPEC section 18).
  HunkCannotBeReverted(String)
  /// `git` produced output that could not be parsed; the command name and
  /// a human-readable detail.
  MalformedOutput(String)
}

///| Human-readable message of an error, mirroring the Rust `Display` impls.
pub fn GitBackendError::message(self : GitBackendError) -> String {
  match self {
    Git(error) => "Git command failed.\n\n\{error.stderr}"
    Io(detail) => "Could not run Git.\n\n\{detail}"
    NotARepository(path) => "Not a Git repository: \{path}"
    PathNotFound(path) => "Path does not exist: \{path}"
    InvalidPath(path) => "Cannot open this path: \{path}"
    PatchDoesNotApply(stderr) =>
      "This hunk can no longer be applied because the file has changed.\n\n\{stderr}"
    InvalidLineSelection => "Cannot apply selected lines from this diff."
    HunkCannotBeReverted(stderr) =>
      "Cannot revert this hunk cleanly because the file has changed since this commit.\n\n\{stderr}"
    MalformedOutput(detail) => "Unexpected output from Git.\n\n\{detail}"
  }
}


// --- Factories: suberror variants can only be constructed in this package ---

///| `git` ran but reported an error.
pub fn git_error(error : GitError) -> GitBackendError {
  Git(error)
}

///| The `git` executable could not be run.
pub fn io_error(detail : String) -> GitBackendError {
  Io(detail)
}

///| The given path does not belong to a Git repository.
pub fn not_a_repository(path : String) -> GitBackendError {
  NotARepository(path)
}

///| The given path does not exist on the filesystem.
pub fn path_not_found(path : String) -> GitBackendError {
  PathNotFound(path)
}

///| The path cannot be mapped to a repository or file identity.
pub fn invalid_path(path : String) -> GitBackendError {
  InvalidPath(path)
}

///| A patch (or its reverse) no longer applies cleanly.
pub fn patch_does_not_apply(stderr : String) -> GitBackendError {
  PatchDoesNotApply(stderr)
}

///| A selected-line patch cannot be built from these indexes or this file.
pub fn invalid_line_selection() -> GitBackendError {
  InvalidLineSelection
}

///| A historical hunk cannot be reverted cleanly.
pub fn hunk_cannot_be_reverted(stderr : String) -> GitBackendError {
  HunkCannotBeReverted(stderr)
}

///| `git` produced output that could not be parsed.
pub fn malformed_output(command : String, detail : String) -> GitBackendError {
  MalformedOutput("\{command}: \{detail}")
}

///| Parser failure inside the Git backend: a human-readable detail.
pub suberror ParseFailure {
  ParseFailure(String)
}

///| A parser failure with a human-readable detail.
pub fn parse_failure(detail : String) -> ParseFailure {
  ParseFailure(detail)
}
