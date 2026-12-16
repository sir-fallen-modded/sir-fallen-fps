# Contributing

Thanks for helping with this mod. The main guide is
[sf-sdk/CONTRIBUTING.md](https://github.com/sir-fallen-modded/sf-sdk/blob/main/CONTRIBUTING.md): how to propose a
change, how review works, commit style, and how to test in the game safely
(modded play has its own save).

- Code of conduct: [sf-sdk/CODE_OF_CONDUCT.md](https://github.com/sir-fallen-modded/sf-sdk/blob/main/CODE_OF_CONDUCT.md).
- Rules every listed mod follows: [MOD_RULES.md](https://github.com/sir-fallen-modded/sf-mod-manager/blob/main/index/MOD_RULES.md).
- Security problems: [sf-sdk/SECURITY.md](https://github.com/sir-fallen-modded/sf-sdk/blob/main/SECURITY.md), not a
  public issue.

In short: open an issue for anything big, send a pull request, run
`.\sfmod.ps1 check uncapped_fps` in `sf-sdk` first, and say how you tested it. Don't
change the version (it stays `1.0.0` until the public release); add notes
under `## 1.0.0` in `CHANGELOG.md`. Frogorian reviews and merges.
