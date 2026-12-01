# QuattroSpider

![QuattroSpider](preview.png)

Classic Windows XP/Vista/7 Spider Solitaire for `omarchy-shell`.

Deal numbers (`#1`–`1,000,000`) are **QuattroSpider numbers** generated from a
documented seeded shuffle so any hand can be restarted or shared. Microsoft's
Spider never had numbered games, and these numbers do not reproduce its hands.

## Install

```bash
omarchy plugin add <pushed-repo-url> --enable
```

## Remove

```bash
omarchy plugin remove io.github.advocu.quattrospider
```

## Keybinding

You can bind a key to toggle the panel:

```bash
omarchy-shell shell toggle io.github.advocu.quattrospider
```

Note: `omarchy plugin enable` only writes the bar layout entry for a `panel` +
`bar-widget` plugin (upstream Omarchy PR #6510, still open), so this toggle
command may do nothing if you remove the bar icon.

## Controls

- `F2`: New Game (random deal 1–1,000,000)
- `F3`: Difficulty (1 suit / 2 suits / 4 suits)
- `F4`: Statistics
- `Select` button: Select Game (enter a deal number 1–1,000,000)
- `Restart` button: Restart the current deal number and difficulty
- `D` or click stock: Deal a row of 10 cards (forbidden while any column is empty)
- `H`, `M`, `Hint` button, or click Score: Show an available move; press again for the next one
- `Ctrl+Z`, `F10`, or `Undo` button: Unlimited undo (including stock deals and completed suits)
- `Esc`: Close open dialog, or close panel

## Rules and scoring

- **Difficulties:** 1 suit (Spades), 2 suits (Spades & Hearts), or 4 suits (all four suits), always 104 cards.
- **Moves:** Build down by rank in any suit; only contiguous, face-up, same-suit descending runs move together. Any card or valid run may move onto an empty column.
- **Completed suits:** A face-up, same-suit King-to-Ace run is automatically removed to a foundation slot. Complete all 8 suits to win.
- **Scoring:** Start at `500`, `−1` per move, `−1` per stock deal, `−1` per undo (original move's `−1` is not refunded), and `+100` per completed suit. A win scores `500 + 800 − moves − undos`.
- **Undo:** Unlimited, back to the start of the deal, including stock deals and completed suits (Windows Vista/7 behaviour). Undo history lives in memory: it survives hiding the panel, but after a shell restart the saved game resumes with an empty undo history.
- **No more legal moves:** shown only when no tableau move is left and no deal is possible. **End Game** records a loss and deals a new game; **Return** undoes the last action (costs 1).

## Statistics

Statistics are kept **per difficulty** (1, 2, and 4 suits): games played, won,
lost, win percentage, current streak, longest winning and losing streaks, and
highest winning score. An attempt counts once you have made an action; after
that, New Game, Select Game, changing difficulty, Restart, End Game, or closing
the panel counts as a loss. A hand closed after an action stays on the table so
you can finish it, but it has already been counted and is not counted again.
Clear in the Statistics view resets only the selected difficulty after
confirmation.

## Saved state

Game state and statistics are saved to `~/.local/state/omarchy-quattrospider/state.json`.
Delete that file to reset your saved game and statistics; `omarchy plugin remove`
leaves it in place.

## Offline

It starts no programs and makes no network requests.

## Rules check

```bash
node tools/check.mjs
```

## Development

After editing QML on a dev symlink, use `omarchy-restart-shell` (never
`omarchy-refresh-shell`, which resets the shell configuration).

## Credits and thanks

Thank you to Gavin Nugent for Quattrolitaire (https://github.com/28allday/Quattrolitaire),
on which this plugin is based. Under the MIT licence, QuattroSpider reuses the
table QML as a starting point, the 52 card faces, and the felt table tile. The
card back is shared original art from the sibling plugin QuattroCell. See
[cards/CREDITS.md](cards/CREDITS.md) for card and table artwork credits.

## License

MIT. See [LICENSE](LICENSE).
