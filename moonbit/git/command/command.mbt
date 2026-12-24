// Thin wrapper around the system `git` executable.
//
// Every invocation runs `git -C <root> --no-pager <args...>` without a shell,
// captures stdout, stderr and the exit status separately. Output is captured
// as raw bytes; parsing happens in the callers.
//
// All functions raise the generic `Error`: the async process stack underneath
// freely raises foreign error types, and MoonBit's error promotion lets
// catchers match `@error.GitBackendError` constructors directly.

///| Captured output of a successful `git` invocation.
pub struct GitOutput {
  /// Raw standard output, unparsed.
  stdout : Bytes
  /// Raw standard error, unparsed.
  stderr : Bytes
}

///| Runs `git -C <root> --no-pager <args...>`.
///
/// `root` must be the repository root (or any directory inside it).
/// Arguments are passed verbatim, without a shell, so pathnames never need
/// quoting. Raises `@error.GitBackendError::Git` when `git` reports an error
/// and `@error.GitBackendError::Io` when it cannot be run at all.
pub async fn run(root : String, args : Array[String]) -> GitOutput raise {
  run_with_stdin(root, args, None)
}

///| Like `run`, but feeds `stdin` to the command (a patch for `git apply`).
pub async fn run_with_stdin(
  root : String,
  args : Array[String],
  stdin : Bytes?,
) -> GitOutput raise {
  let full_args = ["-C", root, "--no-pager", ..args]
  let command_display = format_command(root, args)
  match stdin {
    None => finish(command_display, @process.run(
      "git",
      full_args,
      stdout=Collect,
      stderr=Collect,
      stdin=Empty,
    ))
    Some(patch) => {
      // The task group's body is an open-error async block; results travel
      // through a cell because the body returns Unit.
      let outcome : @ref.Ref[GitOutput?] = @ref.Ref(None)
      @async.with_task_group() <| group => {
        let (input, writer) = @process.write_to_process()
        group.spawn_bg() <| () => {
          defer writer.close()
          try {
            writer.write(patch)
          } catch {
            // A write fails only when the child exits early (for example a
            // rejected dry run); its exit status is reported below.
            _ => ()
          }
        }
        outcome.val = Some(
          finish(
            command_display,
            @process.run(
              "git",
              full_args,
              stdin=Shared(input),
              stdout=Collect,
              stderr=Collect,
            ),
          ),
        )
      }
      outcome.val.unwrap()
    }
  }
}

///| Converts a finished process result into `GitOutput`, raising for
///| non-zero exit statuses.
fn finish(command_display : String, result : @process.ProcessResult) -> GitOutput raise {
  let stderr_text = @utf8.decode_lossy(result.stderr_binary())
  if result.exit_code != 0 {
    raise @error.git_error(
      {
        command: command_display,
        exit_code: Some(result.exit_code),
        stderr: stderr_text.trim_end().to_string(),
      },
    )
  }
  { stdout: result.stdout_binary(), stderr: result.stderr_binary() }
}

///| Renders the full command line for logs and error details.
fn format_command(root : String, args : Array[String]) -> String {
  let parts = ["git", "-C", root, "--no-pager", ..args]
  parts.join(" ")
}