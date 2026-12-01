// QuattroSpider rules check. Run from the repo root:  node tools/check.mjs
// Exit status 0 only if every assertion passes. No network, no files written.

import { readFileSync } from "node:fs"
import { fileURLToPath } from "node:url"
import { dirname, join } from "node:path"
import vm from "node:vm"

const here = dirname(fileURLToPath(import.meta.url))
const src = readFileSync(join(here, "..", "Spider.js"), "utf8")
if (!/^\.pragma library$/m.test(src)) throw new Error("Spider.js lost its .pragma library line")
const sandbox = { module: { exports: {} }, Math, JSON, Array, Number, String, isFinite, parseInt }
vm.runInNewContext(src.replace(/^\.pragma library$/m, "// .pragma library"), sandbox, { filename: "Spider.js" })
const S = sandbox.module.exports

let pass = 0, fail = 0
function check(name, ok, detail) {
  if (ok) { pass++; console.log("PASS  " + name) }
  else { fail++; console.log("FAIL  " + name + (detail ? "\n      " + detail : "")) }
}
function heading(title) {
  console.log("\n=== " + title + " ===")
}

// Helper: build a full valid 104-card state from column strings (e.g. "^5H 4H", ^ = face-down)
// and optional stock/found overrides. Unused cards from bag(diff) fill stock.
function makeState(diff, colSpecs, opts = {}) {
  const b = S.bag(diff)
  const used = new Set()
  const takeCard = (token) => {
    const up = !token.startsWith("^")
    const code = up ? token : token.slice(1)
    for (let id = 0; id < 104; id++) {
      if (!used.has(id) && b[id] === code) {
        used.add(id)
        return { id, suit: code.charAt(1), rank: S.RANKS.indexOf(code.charAt(0)) + 1, up }
      }
    }
    throw new Error("Card not available in bag(" + diff + "): " + token)
  }

  const cols = []
  for (let c = 0; c < 10; c++) {
    const spec = (colSpecs[c] || "").trim()
    cols.push(spec ? spec.split(/\s+/).map(takeCard) : [])
  }

  const found = (opts.found || []).slice()
  for (const suit of found) {
    for (let r = 13; r >= 1; r--) {
      takeCard(S.RANKS.charAt(r - 1) + suit)
    }
  }

  const stock = []
  if (opts.stock) {
    for (const tok of opts.stock.trim().split(/\s+/).filter(Boolean)) {
      stock.push(takeCard(tok))
    }
  }
  if (!opts.exactStock) {
    for (let id = 0; id < 104; id++) {
      if (!used.has(id)) {
        const code = b[id]
        stock.push({ id, suit: code.charAt(1), rank: S.RANKS.indexOf(code.charAt(0)) + 1, up: false })
        used.add(id)
      }
    }
  }

  return {
    diff,
    deal: opts.deal || 1,
    cols,
    stock,
    found,
    moves: opts.moves || 0,
    undos: opts.undos || 0,
    won: found.length === 8,
    hist: []
  }
}

// =========================================================================
heading("1. Deck composition per difficulty")

for (const [diff, expectedSuits, expectedPerSuitRank] of [
  [1, ["S"], 8],
  [2, ["S", "H"], 4],
  [4, ["C", "D", "H", "S"], 2]
]) {
  const b = S.bag(diff)
  const counts = {}
  for (const code of b) counts[code] = (counts[code] || 0) + 1
  let bagOk = b.length === 104
  for (const suit of ["C", "D", "H", "S"]) {
    const want = expectedSuits.includes(suit) ? expectedPerSuitRank : 0
    for (let r = 0; r < 13; r++) {
      const code = S.RANKS.charAt(r) + suit
      if ((counts[code] || 0) !== want) bagOk = false
    }
  }
  check(`bag(${diff}): 104 cards with exact suit/rank counts`, bagOk)

  const g = S.newGame(1, diff)
  const allCards = g.cols.flat().concat(g.stock)
  const ids = new Set(allCards.map(c => c.id))
  const gameCounts = {}
  for (const c of allCards) {
    const code = S.cardCode(c)
    gameCounts[code] = (gameCounts[code] || 0) + 1
  }
  let gameOk = allCards.length === 104 && ids.size === 104
  for (const code of Object.keys(counts)) {
    if (gameCounts[code] !== counts[code]) gameOk = false
  }
  check(`newGame(1, ${diff}): 104 distinct ids matching bag(${diff})`, gameOk)
}

check("faceName uses 10 instead of T",
  S.faceName({ rank: 10, suit: "S" }) === "10S" &&
  S.faceName({ rank: 1, suit: "C" }) === "AC" &&
  S.faceName({ rank: 13, suit: "H" }) === "KH" &&
  S.cardCode({ rank: 10, suit: "S" }) === "TS")

// =========================================================================
heading("2. Exact layouts and face-up flags for verification vectors")

const VECTORS = [
  {
    name: "1-suit #1",
    diff: 1,
    deal: 1,
    text: `
1: 3S AS KS 7S 3S | QS
2: 5S 8S 2S 9S 9S | QS
3: JS 6S TS 8S 7S | 7S
4: KS 6S 8S JS 4S | 3S
5: 5S TS AS 4S | 8S
6: 5S 8S 7S 2S | TS
7: KS 4S 2S 6S | AS
8: KS JS AS TS | JS
9: 8S QS 9S 8S | 4S
10: JS 4S 8S 2S | 7S
stock 1: QS 9S 2S QS 3S AS 4S KS 6S TS
stock 2: 9S 9S JS 4S 5S 6S AS JS 6S 3S
stock 3: JS TS AS QS 2S 9S 3S 7S 5S 9S
stock 4: KS 5S TS QS 7S 6S TS KS QS 7S
stock 5: 3S 2S KS 5S 3S 2S 4S 5S 6S AS
`
  },
  {
    name: "2-suit #1",
    diff: 2,
    deal: 1,
    text: `
1: 3H AH KH 7H 3H | QH
2: 5S 8S 2S 9H 9S | QS
3: JS 6S TH 8S 7H | 7S
4: KS 6S 8H JS 4H | 3H
5: 5H TS AS 4H | 8S
6: 5S 8H 7S 2H | TS
7: KS 4S 2S 6S | AS
8: KS JH AH TS | JS
9: 8H QS 9S 8S | 4S
10: JH 4S 8H 2H | 7S
stock 1: QS 9H 2H QS 3S AH 4H KH 6H TH
stock 2: 9S 9H JH 4H 5S 6S AH JS 6H 3S
stock 3: JH TS AS QH 2S 9S 3S 7H 5S 9H
stock 4: KH 5H TH QH 7H 6H TH KH QH 7S
stock 5: 3H 2S KS 5H 3S 2H 4S 5H 6H AS
`
  },
  {
    name: "4-suit #1",
    diff: 4,
    deal: 1,
    text: `
1: 3S AD KS 7S 3D | QD
2: 5H 8C 2H 9D 9C | QC
3: JC 6C TS 8H 7S | 7C
4: KH 6H 8D JH 4D | 3D
5: 5D TC AC 4S | 8H
6: 5H 8S 7C 2S | TH
7: KC 4C 2H 6H | AH
8: KC JD AS TH | JC
9: 8S QC 9H 8C | 4H
10: JS 4H 8D 2D | 7H
stock 1: QH 9D 2D QH 3C AD 4D KD 6S TS
stock 2: 9C 9S JD 4S 5C 6C AS JH 6D 3C
stock 3: JS TC AH QD 2C 9H 3H 7D 5C 9S
stock 4: KD 5S TD QS 7D 6S TD KS QS 7H
stock 5: 3S 2C KH 5S 3H 2S 4C 5D 6D AC
`
  },
  {
    name: "4-suit #17",
    diff: 4,
    deal: 17,
    text: `
1: 4S JS AS 7H 2D | 9D
2: 3H 7D 8D KH 3D | JS
3: 4H TH 7S KC 8C | JC
4: 4D 3S 5D 9C 9S | 8S
5: QC JH 5C TH | 6H
6: 8S 4C 6S 3H | KC
7: QH AH QD 2S | 2D
8: TC 3C TC JC | 9D
9: QC 6S 8H AD | 4H
10: 2H TS 2C QS | 7C
stock 1: 6D 2H 6C JD KS 3C AD 8H 8C KD
stock 2: 7H KS 4D 5S 3D JH 7C 2C 9H AH
stock 3: 4C 7S 7D 9H 5H KH TD JD TD 8D
stock 4: 6C 3S AS 5D QS KD 5C 4S QD 6D
stock 5: 9C 2S AC 6H 9S AC 5H 5S QH TS
`
  },
  {
    name: "2-suit #100",
    diff: 2,
    deal: 100,
    text: `
1: 2S TH TH 7S 2H | KS
2: 6S 3H 2H 5S AS | 9S
3: TS 6H 5S 2H 8H | QH
4: AH 4H 7H QH 8H | 5H
5: 5S JH TS 4S | QS
6: 3H 7S 4H KS | 7H
7: 3S 8H 8H 5H | TS
8: KH TH AH 9S | QH
9: 9H 3H AH 4S | 4H
10: QH 6S AS JH | 6H
stock 1: AS 6H 6S JS KH 3S 4S 6H 7S 3S
stock 2: 5H 8S 7H KH 2S QS KS 5H 8S KH
stock 3: 2H JS 2S 7H 6S QS 3S 9S 9S 8S
stock 4: TS 2S 4S AH JS JH 5S QS JS 8S
stock 5: 9H 9H JH AS 4H 3H 7S 9H KS TH
`
  }
]

for (const vec of VECTORS) {
  const g = S.newGame(vec.deal, vec.diff)
  const lens = g.cols.map(c => c.length).join(",")
  check(`${vec.name}: column lengths 6,6,6,6,5,5,5,5,5,5 and stock 50`,
    lens === "6,6,6,6,5,5,5,5,5,5" && g.stock.length === 50, lens)

  const lines = vec.text.trim().split("\n").map(l => l.trim())
  const expectedCols = []
  const expectedStock = []
  for (const line of lines) {
    const colMatch = line.match(/^(\d+):\s*(.+?)\s*\|\s*(\S+)$/)
    if (colMatch) {
      const idx = parseInt(colMatch[1], 10) - 1
      const down = colMatch[2].split(/\s+/)
      const up = colMatch[3]
      expectedCols[idx] = { down, up }
      continue
    }
    const stockMatch = line.match(/^stock\s+\d+:\s*(.+)$/)
    if (stockMatch) {
      expectedStock.push(...stockMatch[1].split(/\s+/))
    }
  }

  let layoutOk = true
  let detail = ""
  for (let c = 0; c < 10; c++) {
    const want = expectedCols[c].down.concat([expectedCols[c].up])
    const got = g.cols[c].map(S.cardCode)
    if (want.join(" ") !== got.join(" ")) {
      layoutOk = false
      detail = `col ${c + 1} want [${want.join(" ")}] got [${got.join(" ")}]`
      break
    }
    for (let k = 0; k < g.cols[c].length; k++) {
      const wantUp = k === g.cols[c].length - 1
      if (g.cols[c][k].up !== wantUp) {
        layoutOk = false
        detail = `col ${c + 1} card ${k} up=${g.cols[c][k].up} want ${wantUp}`
        break
      }
    }
  }
  if (layoutOk) {
    const gotStock = g.stock.map(S.cardCode)
    if (expectedStock.join(" ") !== gotStock.join(" ")) {
      layoutOk = false
      detail = `stock mismatch`
    }
    if (g.stock.some(c => c.up !== false)) {
      layoutOk = false
      detail = `stock has face-up card`
    }
  }
  check(`${vec.name}: exact cards, face-up/down flags, and stock order`, layoutOk, detail)
}

// =========================================================================
heading("3. Determinism & deal number validation")

const g1a = S.newGame(42, 4)
const g1b = S.newGame(42, 4)
const sameDeal = JSON.stringify(g1a.cols) === JSON.stringify(g1b.cols) &&
  JSON.stringify(g1a.stock) === JSON.stringify(g1b.stock)
check("same number + difficulty yields identical deal (codes and ids)", sameDeal)

const d1 = S.newGame(1, 1)
const d2 = S.newGame(1, 2)
const diffChanged = d1.cols.flat().map(S.cardCode).join(",") !== d2.cols.flat().map(S.cardCode).join(",")
check("changing difficulty changes the bag (#1 1-suit vs 2-suit)", diffChanged)

check("isValidDeal accepts 1 and 1000000, rejects 0, -2, 1000001, 1.5",
  S.isValidDeal(1) && S.isValidDeal(1000000) &&
  !S.isValidDeal(0) && !S.isValidDeal(-2) && !S.isValidDeal(1000001) && !S.isValidDeal(1.5))

check("parseDeal returns int or null",
  S.parseDeal(" 42 ") === 42 && S.parseDeal("1000000") === 1000000 &&
  S.parseDeal("0") === null && S.parseDeal("1000001") === null &&
  S.parseDeal("-1") === null && S.parseDeal("abc") === null)

check("randomDeal maps [0, 1) onto 1..1000000",
  S.randomDeal(0) === 1 && S.randomDeal(0.9999999999) === 1000000)

// =========================================================================
heading("4. Move fixtures")

{
  const s = makeState(4, ["6H", "7C", "7S", "6D 5D", "7C 6H", "", "8S", "6S", "^9D 4D", "2C"])
  check("any-suit down-by-one legal (6H onto 7C)", S.canMove(s, 0, 0, 1))
  check("same-suit run 6D 5D moves as a unit onto any 7",
    S.isRun(s.cols[3], 0) && S.canMove(s, 3, 0, 1))
  check("mixed-suit 7C 6H cannot move together, 6H alone can",
    !S.isRun(s.cols[4], 0) && !S.canMove(s, 4, 0, 6) && S.canMove(s, 4, 1, 1))
  check("empty column accepts a non-King (4D) and a valid run (6D 5D)",
    S.canMove(s, 8, 1, 5) && S.canMove(s, 3, 0, 5))
  check("cannot place on non-next-higher rank (6H onto 8S or 6S)",
    !S.canMove(s, 0, 0, 6) && !S.canMove(s, 0, 0, 7))

  const r = makeState(4, ["7C 6H 5H", "^9D 8D 7D", "QS 7S 6S", "", "KH", "", "", "", "", ""])
  check("movable run = same-suit descending face-up suffix only (runStart)",
    S.runStart(r.cols[0]) === 1 && S.runStart(r.cols[1]) === 1 && S.runStart(r.cols[2]) === 1 &&
    S.runStart(r.cols[3]) === -1 && S.runStart(r.cols[4]) === 0)
  check("legal moves start only inside the movable run",
    S.legalMoves(r).every(m => m.idx >= S.runStart(r.cols[m.src])) &&
    !S.legalMoves(r).some(m => m.src === 0 && m.idx === 0))

  const after = S.move(s, 8, 1, 5)
  check("moving exposes face-down card face up and flip does not change moves",
    after !== null && after.cols[8].length === 1 && after.cols[8][0].up === true &&
    after.moves === 1 && s.cols[8][0].up === false)
}

// =========================================================================
heading("5. Stock dealing")

{
  const sEmpty = makeState(1, ["AS", "2S", "3S", "4S", "5S", "6S", "7S", "8S", "9S", ""])
  check("deal rejected while any column is empty (reason empty-column)",
    S.canDeal(sEmpty).ok === false && S.canDeal(sEmpty).reason === "empty-column" && S.deal(sEmpty) === null)

  let g = S.newGame(1, 1)
  const firstTen = g.stock.slice(0, 10).map(c => c.id)
  const g1 = S.deal(g)
  const dealtTen = g1.cols.map(col => col[col.length - 1].id)
  const allUp = g1.cols.every(col => col[col.length - 1].up === true)
  check("legal deal places 10 face-up cards left to right, moves +1, score -1",
    JSON.stringify(firstTen) === JSON.stringify(dealtTen) && allUp &&
    g1.moves === 1 && S.score(g1) === 499 && g1.stock.length === 40)

  let cur = g
  for (let i = 0; i < 5; i++) {
    // Ensure no empty columns (newGame has 5-6 cards per col and deal only adds)
    cur = S.deal(cur)
  }
  check("five deals empty the stock and sixth is rejected with empty-stock",
    cur.stock.length === 0 && S.canDeal(cur).ok === false &&
    S.canDeal(cur).reason === "empty-stock" && S.deal(cur) === null)
}

// =========================================================================
heading("6. Completion")

{
  const s = makeState(4, [
    "^2C KS QS JS TS 9S 8S 7S 6S 5S 4S 3S 2S",
    "AS",
    "3C", "4C", "5C", "6C", "7C", "8C", "9C", "TC"
  ])
  const after = S.move(s, 1, 0, 0)
  check("completing K..A removes run, grows found, flips uncovered card, +99 net, moves +1",
    after.found.length === 1 && after.found[0] === "S" &&
    after.cols[0].length === 1 && after.cols[0][0].up === true &&
    after.moves === 1 && S.score(after) === 599)

  const sDeal = makeState(1, [
    "KS QS JS TS 9S 8S 7S 6S 5S 4S 3S 2S",
    "3S", "4S", "5S", "6S", "7S", "8S", "9S", "TS", "JS"
  ], {
    stock: "AS 2S 3S 4S 5S 6S 7S 8S 9S TS"
  })
  const afterDeal = S.deal(sDeal)
  check("deal-triggered completion: one undo step, net +99",
    afterDeal.found.length === 1 && afterDeal.cols[0].length === 0 &&
    afterDeal.moves === 1 && afterDeal.hist.length === 1 && S.score(afterDeal) === 599)
}

// =========================================================================
heading("7. Scoring")

{
  let s = S.newGame(1, 1)
  check("start score is 500", S.score(s) === 500)
  const m = S.legalMoves(s)[0]
  s = S.move(s, m.src, m.idx, m.dst)
  check("move costs -1 (499)", S.score(s) === 499)
  s = S.undo(s)
  check("undo costs -1 with no refund (498)", S.score(s) === 498)
  s = S.deal(s)
  check("deal costs -1 (497)", S.score(s) === 497)

  const compStart = makeState(4, [
    "KS QS JS TS 9S 8S 7S 6S 5S 4S 3S 2S",
    "AS",
    "3C", "4C", "5C", "6C", "7C", "8C", "9C", "TC"
  ], { moves: 5, undos: 2 })
  const beforeComp = S.score(compStart)
  const afterComp = S.move(compStart, 1, 0, 0)
  const afterUndo = S.undo(afterComp)
  check("undo of completion reverses +100 and costs 1 (net -2 vs before completion)",
    S.score(afterComp) === beforeComp + 99 && S.score(afterUndo) === beforeComp - 2)

  // Constructed win: 7 suits already found, 8th completes on move
  const winStart = makeState(1, [
    "KS QS JS TS 9S 8S 7S 6S 5S 4S 3S 2S",
    "AS",
    "", "", "", "", "", "", "", ""
  ], { found: ["S", "S", "S", "S", "S", "S", "S"], moves: 10, undos: 3 })
  const wonState = S.move(winStart, 1, 0, 0)
  check("8th completion sets won=true and score == 500 + 800 - moves - undos",
    wonState.won === true && S.score(wonState) === 500 + 800 - wonState.moves - wonState.undos)
}

// =========================================================================
heading("8. Undo")

{
  // Undo completion
  const compStart = makeState(4, [
    "KS QS JS TS 9S 8S 7S 6S 5S 4S 3S 2S",
    "AS",
    "3C", "4C", "5C", "6C", "7C", "8C", "9C", "TC"
  ])
  const afterComp = S.move(compStart, 1, 0, 0)
  const undoneComp = S.undo(afterComp)
  check("completion can be undone (13 cards back, found shrinks)",
    undoneComp.found.length === 0 && undoneComp.cols[0].length === 12 && undoneComp.cols[1].length === 1)

  // Undo deal
  const g0 = S.newGame(1, 1)
  const gDeal = S.deal(g0)
  const gUndone = S.undo(gDeal)
  check("deal can be undone (stock regains 10 cards in same order, cols restored)",
    JSON.stringify(gUndone.stock) === JSON.stringify(g0.stock) &&
    JSON.stringify(gUndone.cols) === JSON.stringify(g0.cols))

  // Repeated undo back to initial layout
  let cur = g0
  const m1 = S.legalMoves(cur)[0]
  cur = S.move(cur, m1.src, m1.idx, m1.dst)
  cur = S.deal(cur)
  const m2 = S.legalMoves(cur)[0]
  cur = S.move(cur, m2.src, m2.idx, m2.dst)
  cur = S.undo(cur)
  cur = S.undo(cur)
  cur = S.undo(cur)
  check("repeated undo returns to initial layout and further undo returns null",
    JSON.stringify(cur.cols) === JSON.stringify(g0.cols) &&
    JSON.stringify(cur.stock) === JSON.stringify(g0.stock) &&
    JSON.stringify(cur.found) === JSON.stringify(g0.found) &&
    S.undo(cur) === null)

  // Undo after win returns null
  const winStart = makeState(1, [
    "KS QS JS TS 9S 8S 7S 6S 5S 4S 3S 2S",
    "AS",
    "", "", "", "", "", "", "", ""
  ], { found: ["S", "S", "S", "S", "S", "S", "S"] })
  const wonState = S.move(winStart, 1, 0, 0)
  check("undo after win returns null", S.undo(wonState) === null)
}

// =========================================================================
heading("9. hasLegalMove, hint, save/validate, and stats")

{
  // Only empty-column move (with idx > 0 so it's hintable)
  const sEmpty = makeState(4, ["KH 2S", "4D", "6C", "8C", "TH", "QD", "2H", "4C", "6S", ""])
  const hEmpty = S.hint(sEmpty)
  check("only empty-column move reports hint cls 'empty'",
    hEmpty.kind === "move" && hEmpty.cls === "empty")

  // Same-suit preferred ahead of other-suit
  const sBoth = makeState(4, ["6H", "7C", "7H", "KC", "KC", "QD", "QD", "JD", "JD", "TC"])
  const hBoth = S.hint(sBoth)
  check("same-suit move hinted ahead of other-suit move",
    hBoth.kind === "move" && hBoth.cls === "same-suit" && hBoth.dst === 2)

  // Splitting a same-suit run onto another card of that suit is not hinted
  const sSplit = makeState(4, ["8C 7H 6H", "7H", "KC", "KC", "KD", "KD", "KS", "KS", "2D", "2D"])
  const hSplit = S.hint(sSplit)
  check("hint skips splitting a same-suit run sideways (falls through to the stock)",
    S.hasLegalMove(sSplit) && hSplit.kind === "deal")

  // hint "none" exactly when isStuck, on a stuck and a non-stuck stock-empty position
  const sPointless = makeState(4, ["8C 7H 6H", "7H", "KC", "KC", "KD", "KD", "KS", "KS", "2D", "2D"], { exactStock: true, stock: "" })
  check("with an empty stock, hint is 'none' only when isStuck",
    !S.isStuck(sPointless) && S.hint(sPointless).kind === "move")

  // Fallback (only pointless moves, empty stock) must still follow spec priority:
  // 7S split off 8S may go onto 8D (other suit) or the other 8S (same suit).
  const sFall = makeState(4, ["8S 7S", "8D", "8S", "KC", "KC", "KD", "KD", "KH", "KH", "2D"], { exactStock: true, stock: "" })
  const hFall = S.hint(sFall)
  check("fallback hint follows spec priority (same suit before other suit)",
    hFall.kind === "move" && hFall.cls === "same-suit" && hFall.dst === 2)

  // Repeated H cycles: hints() lists every suggestion once, legal, in spec order,
  // ending with the stock when a deal is possible; hint() is its first entry.
  const sCyc = makeState(4, ["6H", "7C", "7H", "6D 5D", "KC", "QD", "QD", "JD", "JD", "TC"])
  const hs = typeof S.hints === "function" ? S.hints(sCyc) : []
  const P = { "same-suit": 1, "other-suit": 2, "empty": 3 }
  const mv = hs.filter(x => x.kind === "move")
  const keys = mv.map(x => x.src + ":" + x.idx + ">" + x.dst)
  check("hints() lists distinct legal moves in spec order, then the stock",
    mv.length >= 3 && new Set(keys).size === keys.length &&
    mv.every(x => S.canMove(sCyc, x.src, x.idx, x.dst)) &&
    mv.every((x, i) => i === 0 || P[mv[i - 1].cls] <= P[x.cls]) &&
    hs[hs.length - 1].kind === "deal" && JSON.stringify(S.hint(sCyc)) === JSON.stringify(hs[0]),
    JSON.stringify(hs))
  const sNone = makeState(4, ["2C", "2C", "4D", "4D", "6H", "6H", "8S", "8S", "TC", "TC"], { exactStock: true, stock: "" })
  check("hints() is exactly [none] when nothing is possible",
    typeof S.hints === "function" && JSON.stringify(S.hints(sNone)) === JSON.stringify([{ kind: "none" }]))

  // No tableau move + legal deal -> hint deal, isStuck false
  const sDeal = makeState(4, ["2C", "2C", "4D", "4D", "6H", "6H", "8S", "8S", "TC", "TC"])
  const scoreBefore = S.score(sDeal)
  const hDeal = S.hint(sDeal)
  check("no tableau move + legal deal -> hint kind 'deal', isStuck false, score unchanged",
    !S.hasLegalMove(sDeal) && hDeal.kind === "deal" && !S.isStuck(sDeal) && S.score(sDeal) === scoreBefore)

  // No tableau move + empty stock -> isStuck true, hint none
  const sStuck = makeState(4, ["2C", "2C", "4D", "4D", "6H", "6H", "8S", "8S", "TC", "TC"], { exactStock: true, stock: "" })
  const hStuck = S.hint(sStuck)
  check("no tableau move + empty stock -> isStuck true and hint kind 'none'",
    !S.hasLegalMove(sStuck) && S.isStuck(sStuck) && hStuck.kind === "none")

  // saveState / validateState round-trip and corruption checks
  const mid = S.deal(S.newGame(17, 4))
  const saved = S.saveState(mid)
  const loaded = S.validateState(saved)
  check("validateState(saveState(s)) round-trips mid-game state without hist",
    loaded !== null && saved.hist === undefined && loaded.hist.length === 0 &&
    JSON.stringify(loaded.cols) === JSON.stringify(mid.cols) &&
    JSON.stringify(loaded.stock) === JSON.stringify(mid.stock))

  const dupSave = S.saveState(mid)
  dupSave.stock[0] = dupSave.cols[0][0]
  const shortSave = S.saveState(mid)
  shortSave.stock.pop()
  check("validateState rejects duplicate id and wrong card count",
    S.validateState(dupSave) === null && S.validateState(shortSave) === null)

  // Stats
  let st = S.emptyStats()
  st = S.recordResult(st, true, 1200)
  st = S.recordResult(st, false, 400)
  st = S.recordResult(st, true, 1250)
  st = S.recordResult(st, true, 1100)
  check("recordResult tracks won/lost/streak/bestWin/bestLoss/best",
    st.won === 3 && st.lost === 1 && st.streak === 2 &&
    st.bestWin === 2 && st.bestLoss === 1 && st.best === 1250 &&
    S.played(st) === 4 && S.winPercent(st) === 75)
}

console.log(`\nSummary: ${pass} passed, ${fail} failed`)
process.exit(fail ? 1 : 0)
