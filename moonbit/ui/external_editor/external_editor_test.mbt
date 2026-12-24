// Unit tests for the external editor resolution, mirroring the Rust inline
// tests (GITILANTE_EXTERNAL_EDITOR / display spec).

test "editor_precedence_and_quoting" {
  assert_eq(
    @external_editor.resolve_editor(Some("gitilante --flag"), Some("visual"), Some("editor")),
    Ok(@external_editor.Configured(["gitilante", "--flag"])),
  )
  assert_eq(
    @external_editor.resolve_editor(None, Some("visual"), Some("editor")),
    Ok(@external_editor.Configured(["visual"])),
  )
  assert_eq(
    @external_editor.resolve_editor(None, None, Some("editor")),
    Ok(@external_editor.Configured(["editor"])),
  )
  assert_eq(
    @external_editor.resolve_editor(Some("  "), None, None),
    Ok(@external_editor.DesktopDefault),
  )
  assert_eq(
    @external_editor.resolve_editor(None, None, None),
    Ok(@external_editor.DesktopDefault),
  )
  assert_eq(
    @external_editor.resolve_editor(
      Some("my-editor \"--profile=Work Files\""),
      None,
      None,
    ),
    Ok(@external_editor.Configured(["my-editor", "--profile=Work Files"])),
  )
}

test "malformed_command_never_falls_back" {
  let outcome = @external_editor.resolve_editor(Some("'unterminated"), Some("visual"), None)
  assert_true(outcome is Err(@external_editor.InvalidEditor(_)))
}

test "paths_are_single_raw_arguments_without_shell" {
  let argv = ["code", "--reuse-window"]
  for relative in [
    "src/a file.rs",
    "citt\u{e0}.rs",
    "-leading.rs",
    "semi;colon.rs",
    "dollar$name.rs",
    "quote\"name.rs",
  ] {
    let path = @external_editor.absolute_path("/tmp/repo", relative).unwrap()
    let (program, args) = @external_editor.invocation(argv, path)
    assert_eq(program, "code")
    assert_eq(args.length(), 2)
    assert_eq(args[0], "--reuse-window")
    assert_eq(args[1], "\{path}")
  }
}

test "missing_absolute_or_relative_paths_are_rejected" {
  assert_true(@external_editor.absolute_path("relative/root", "a.rs") is Err(@external_editor.InvalidPath))
  assert_true(@external_editor.absolute_path("/tmp/repo", "/absolute") is Err(@external_editor.InvalidPath))
}
