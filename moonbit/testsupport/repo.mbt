// Shared helpers for backend tests running against real `git` repositories.
//
// Each test builds a throwaway repository under the system temp directory,
// configures a test identity and verifies results with Git itself.


///| A temporary Git repository with a hermetic configuration.
pub struct TestRepo {
  root : String
}

///| Creates a temporary repository with `main` as its branch and a test
///| identity configured. Global and system Git config are ignored so that
///| user settings cannot influence the tests.
pub async fn TestRepo::new() -> TestRepo raise {
  let root = @fs.tmpdir(prefix="gitilante-moonbit-test")
  let repo = { root }
  ignore(repo.git(["-c", "init.defaultBranch=main", "init", "-q"]))
  ignore(repo.git(["config", "user.name", "Gitilante Test"]))
  ignore(repo.git(["config", "user.email", "test@gitilante.invalid"]))
  ignore(repo.git(["config", "commit.gpgsign", "false"]))
  ignore(repo.git(["config", "core.autocrlf", "false"]))
  ignore(repo.git(["config", "status.renames", "true"]))
  repo
}

///| Creates an empty temporary directory without initializing Git (for
///| tests that drive `git init` themselves).
pub async fn TestRepo::new_no_init() -> TestRepo raise {
  let root = @fs.tmpdir(prefix="gitilante-moonbit-test")
  { root }
}

///| Removes the whole temporary repository.
pub fn TestRepo::cleanup(self : TestRepo) -> Unit {
  ignore(self)
}

///| Runs `git` in the repository and returns its stdout, failing the test
///| on a non-zero exit status.
pub async fn TestRepo::git(self : TestRepo, args : Array[String]) -> String raise {
  let (success, stdout, stderr) = self.try_git(args)
  if !success {
    fail("git \{args} failed:\n\{stderr}")
  }
  stdout
}

///| Runs `git` in the repository feeding `stdin` (for `git apply -`),
///| reporting success, stdout and stderr as text.
pub async fn TestRepo::git_with_stdin(
  self : TestRepo,
  args : Array[String],
  stdin : Bytes,
) -> (Bool, String, String) raise {
  self.git_raw(args, Some(stdin))
}

///| Runs `git` in the repository, reporting success, stdout and stderr.
pub async fn TestRepo::try_git(
  self : TestRepo,
  args : Array[String],
) -> (Bool, String, String) raise {
  self.git_raw(args, None)
}

///| Runs `git` in the repository feeding `stdin`, with raw output bytes
///| decoded lossily.
async fn TestRepo::git_raw(
  self : TestRepo,
  args : Array[String],
  stdin : Bytes?,
) -> (Bool, String, String) raise {
  let full_args = ["-C", self.root, "--no-pager", ..args]
  let env = {
    "GIT_CONFIG_GLOBAL": "/dev/null",
    "GIT_CONFIG_NOSYSTEM": "1",
    "GIT_TERMINAL_PROMPT": "0",
  }
  let result = match stdin {
    None => @process.run(
      "git",
      full_args,
      stdout=Collect,
      stderr=Collect,
      stdin=Empty,
      extra_env=env,
    )
    Some(patch) => {
      let outcome : @ref.Ref[@process.ProcessResult?] = @ref.Ref(None)
      @async.with_task_group() <| group => {
        let (input, writer) = @process.write_to_process()
        group.spawn_bg() <| () => {
          defer writer.close()
          try {
            writer.write(patch)
          } catch {
            _ => ()
          }
        }
        outcome.val = Some(
          @process.run(
            "git",
            full_args,
            stdin=Shared(input),
            stdout=Collect,
            stderr=Collect,
            extra_env=env,
          ),
        )
      }
      outcome.val.unwrap()
    }
  }
  (
    result.exit_code == 0,
    @utf8.decode_lossy(result.stdout_binary()),
    @utf8.decode_lossy(result.stderr_binary()),
  )
}

///| Runs `git` in the repository and returns its raw stdout bytes, failing
///| the test on a non-zero exit status.
pub async fn TestRepo::git_bytes(self : TestRepo, args : Array[String]) -> Bytes raise {
  let full_args = ["-C", self.root, "--no-pager", ..args]
  let env = {
    "GIT_CONFIG_GLOBAL": "/dev/null",
    "GIT_CONFIG_NOSYSTEM": "1",
    "GIT_TERMINAL_PROMPT": "0",
  }
  let result = @process.run(
    "git",
    full_args,
    stdout=Collect,
    stderr=Collect,
    stdin=Empty,
    extra_env=env,
  )
  if result.exit_code != 0 {
    fail("git \{args} failed")
  }
  result.stdout_binary()
}

///| Writes a file (creating parent directories), replacing any content.
pub async fn TestRepo::write(self : TestRepo, relative : String, content : Bytes) -> Unit raise {
  let path = self.join(relative)
  let parent = parent_of(path)
  if parent != "" {
    @fs.mkdir(parent, recursive=true, allow_existing=true)
  }
  @fs.write_binary(path, content)
}

///| Appends content to a file.
pub async fn TestRepo::append(self : TestRepo, relative : String, content : Bytes) -> Unit raise {
  @fs.write_binary(self.join(relative), content, append=true)
}

///| Removes a file or symlink from the working tree.
pub async fn TestRepo::remove(self : TestRepo, relative : String) -> Unit raise {
  @fs.remove(self.join(relative), allow_missing=false)
}

///| Reads a file from the working tree.
pub async fn TestRepo::read(self : TestRepo, relative : String) -> Bytes raise {
  @fs.read_binary(self.join(relative))
}

///| Creates a symbolic link pointing at `target`.
pub async fn TestRepo::symlink(self : TestRepo, target : String, relative : String) -> Unit raise {
  @fs.symlink(self.join(relative), target~)
}

///| Changes the permission bits of a working tree file.
pub async fn TestRepo::chmod(self : TestRepo, relative : String, mode : Int) -> Unit raise {
  @fs.chmod(self.join(relative), mode)
}

///| Opens the repository through the Gitilante backend.
pub async fn TestRepo::repository(self : TestRepo) -> @repository.Repository raise {
  try {
    @repository.discover(self.root)
  } catch {
    err => fail("discover repository: \{err.to_string()}")
  }
}

///| Reads the current status through the Gitilante backend.
pub async fn TestRepo::status(self : TestRepo) -> @mstatus.Status raise {
  try {
    @status.status(self.root)
  } catch {
    err => fail("read status: \{err.to_string()}")
  }
}

///| Reads the working tree diff through the Gitilante backend.
pub async fn TestRepo::working_tree_diff(self : TestRepo) -> @mdiff.Diff raise {
  try {
    @diff.working_tree_diff(self.root)
  } catch {
    err => fail("read working tree diff: \{err.to_string()}")
  }
}

///| Reads the staged diff through the Gitilante backend.
pub async fn TestRepo::staged_diff(self : TestRepo) -> @mdiff.Diff raise {
  try {
    @diff.staged_diff(self.root)
  } catch {
    err => fail("read staged diff: \{err.to_string()}")
  }
}

///| Commits every current change with the given message.
pub async fn TestRepo::commit_all(self : TestRepo, message : String) -> Unit raise {
  ignore(self.git(["add", "-A"]))
  ignore(self.git(["commit", "-q", "-m", message]))
}

///| Absolute path of a repository-relative path.
pub fn TestRepo::join(self : TestRepo, relative : String) -> String {
  if relative == "" {
    return self.root
  }
  "\{self.root}/\{relative}"
}

///| Finds a file diff by path, failing the test when it is missing.
pub fn file_of(diff : @mdiff.Diff, name : String) -> @mdiff.FileDiff raise {
  for file in diff.files {
    if file.path() == Some(name) {
      return file
    }
  }
  fail("no file diff for \{name}")
}

///| Finds a status entry by path, failing the test when it is missing.
pub fn entry_of(status : @mstatus.Status, name : String) -> @mstatus.StatusEntry raise {
  for entry in status.entries {
    if entry.path == name {
      return entry
    }
  }
  fail("no status entry for \{name}")
}

///| Builds the content of a file with `count` numbered lines (`line1` ...).
pub fn numbered_lines(count : Int) -> Bytes {
  let mut content = ""
  for number in 1..=count {
    content = content + "line\{number}\n"
  }
  @utf8.encode(content)
}

///| Builds numbered content with the given lines replaced.
pub fn changed_lines(count : Int, replacements : Array[(String, String)]) -> Bytes {
  let mut content = @utf8.decode_lossy(numbered_lines(count))
  for (from, to) in replacements {
    content = content.replace_all(old=from, new=to)
  }
  @utf8.encode(content)
}

///| The parent directory of a path, or "" when there is none.
fn parent_of(path : String) -> String {
  match path.rev_find("/") {
    Some(index) => path.substring(start=0, end=index)
    None => ""
  }
}