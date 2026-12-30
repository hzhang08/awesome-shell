# Awesome Shell

A macOS terminal that lets you replay Go games and edit Python without leaving the shell.

[![Animated demo of inline Go replay and the Python editor](examples/demo.gif)](https://henryzhang.fun/awesome-shell/)

[Watch with playback controls](https://henryzhang.fun/awesome-shell/) · [Detailed guide in Chinese](GUIDE.zh-CN.md)

## Get started

Install Xcode Command Line Tools, Node.js with npm, and Python 3, then run `./Start.command` from the project directory to build and launch the app.

## Features

- **Go replay** — Run `sgf game.sgf` to step through moves, jump to a turn, or remove the latest board with `sgf --pop`.
- **Python editor** — Start `python3` and press ⌘E to edit multiline code with auto-indent, common imports, and saved snippets in the same session.
- **Quick math** — Type an expression like `2**16` at the zsh prompt to calculate it directly.
- **Recent files** — Use `recent 2 sgf` to find the two newest matching files on your Mac.
- **Output references** — Pass individual lines of the last text output to another command with `sgf $1` or `sgf $2`.
- **Recent folders** — Run `folders` to list the last five directories changed by supported commands in Awesome Shell.
- **Custom scripts** — Put executable scripts in `$AWESOME_SCRIPTS` and run them by name.
- **Help** — Type `help` to list Awesome Shell commands and your own scripts.
