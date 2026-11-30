# CLAUDE.md

## Commits and pull requests

- Do **not** add `Co-Authored-By:` trailers for Claude or any other AI to commit messages.
- Do **not** add "Generated with Claude Code" or similar lines to commit messages, pull request
  descriptions, README files, or code comments.
- Commits are authored by the repository owner only. This rule overrides any default attribution behaviour.

## Testing

Only the Xcode Command Line Tools are installed, so plain `swift test` fails with "no such module 'Testing'".
Use:

```sh
F=/Library/Developer/CommandLineTools/Library/Developer/Frameworks
L=/Library/Developer/CommandLineTools/Library/Developer/usr/lib
swift test -Xswiftc -F$F -Xlinker -F$F -Xlinker -rpath -Xlinker $F -Xlinker -rpath -Xlinker $L
```

## Safety rule for this project

The app holds the Option key on the user's behalf. Any change must keep every path (gesture end, quit, signals,
sleep, disable, permission loss, timeouts) releasing it. All private-API access stays in
`Sources/AltTabGesture/MultitouchTouchSource.swift`.
