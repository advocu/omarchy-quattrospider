.pragma library

// QuattroSpider game rules: classic Microsoft (Windows XP/Vista/7) Spider Solitaire.
// Pure functions over plain JSON-serialisable data, no QML types, so tools/check.mjs
// runs this exact file under node.
//
// Deal numbers are QuattroSpider numbers (1..1,000,000), not Windows numbers;
// Microsoft Spider never had a Select Game number.

var MIN_DEAL = 1
var MAX_DEAL = 1000000
var RANKS = "A23456789TJQK"
var FACE_RANKS = ["A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K"]
var DIFFS = [1, 2, 4]

function cardCode(card) {
  return RANKS.charAt(card.rank - 1) + card.suit
}

function faceName(card) {
  return FACE_RANKS[card.rank - 1] + card.suit
}

function isValidDeal(n) {
  return typeof n === "number" && isFinite(n) && n === Math.floor(n) && n >= MIN_DEAL && n <= MAX_DEAL
}

function parseDeal(text) {
  var t = String(text === undefined || text === null ? "" : text).trim()
  if (!/^[0-9]{1,7}$/.test(t)) return null
  var n = parseInt(t, 10)
  return isValidDeal(n) ? n : null
}

function randomDeal(r) {
  var u = r === undefined ? Math.random() : r
  var n = MIN_DEAL + Math.floor(u * MAX_DEAL)
  return n > MAX_DEAL ? MAX_DEAL : n
}

function suitsForDiff(diff) {
  if (diff === 1) return ["S"]
  if (diff === 2) return ["S", "H"]
  if (diff === 4) return ["C", "D", "H", "S"]
  return null
}

// 104 card codes in the spec's stable order for the given difficulty.
function bag(diff) {
  var suits = suitsForDiff(diff)
  if (!suits) return null
  var packs = 8 / suits.length
  var out = []
  var p, s, r
  for (p = 0; p < packs; p++) {
    for (s = 0; s < suits.length; s++) {
      for (r = 0; r < 13; r++) {
        out.push(RANKS.charAt(r) + suits[s])
      }
    }
  }
  return out
}

// 104 card objects in dealt order using the QuattroSpider LCG.
function dealOrder(n, diff) {
  var codes = bag(diff)
  if (!codes) return null
  var deck = []
  var i
  for (i = 0; i < 104; i++) {
    var code = codes[i]
    deck.push({
      id: i,
      suit: code.charAt(1),
      rank: RANKS.indexOf(code.charAt(0)) + 1,
      up: false
    })
  }
  var seed = n
  var out = []
  for (var left = 104; left > 0; left--) {
    // seed < 2^31, so seed * 214013 + 2531011 < 2^49, exact in IEEE-754 double.
    seed = (seed * 214013 + 2531011) % 2147483648
    var j = Math.floor(seed / 65536) % left
    out.push(deck[j])
    deck[j] = deck[left - 1]
    deck.pop()
  }
  return out
}

function newGame(n, diff) {
  var d = diff === undefined ? 1 : diff
  var cards = dealOrder(n, d)
  var cols = [[], [], [], [], [], [], [], [], [], []]
  var k
  for (k = 0; k < 50; k++) {
    cols[k % 10].push(cards[k])
  }
  for (k = 50; k < 54; k++) {
    cols[k - 50].push(cards[k])
  }
  for (k = 0; k < 10; k++) {
    cols[k][cols[k].length - 1].up = true
  }
  var stock = cards.slice(54)
  return {
    diff: d,
    deal: n,
    cols: cols,
    stock: stock,
    found: [],
    moves: 0,
    undos: 0,
    won: false,
    hist: []
  }
}

function cloneCard(c) {
  return { id: c.id, suit: c.suit, rank: c.rank, up: !!c.up }
}

function cloneCards(arr) {
  var out = []
  for (var i = 0; i < arr.length; i++) out.push(cloneCard(arr[i]))
  return out
}

function cloneCols(cols) {
  var out = []
  for (var i = 0; i < cols.length; i++) out.push(cloneCards(cols[i]))
  return out
}

function makeSnapshot(s) {
  return {
    cols: cloneCols(s.cols),
    stock: cloneCards(s.stock),
    found: s.found.slice()
  }
}

function cloneState(s) {
  return {
    diff: s.diff,
    deal: s.deal,
    cols: cloneCols(s.cols),
    stock: cloneCards(s.stock),
    found: s.found.slice(),
    moves: s.moves,
    undos: s.undos,
    won: !!s.won,
    hist: s.hist ? s.hist.slice() : []
  }
}

function score(state) {
  return 500 - state.moves - state.undos + 100 * state.found.length
}

// Index where the movable same-suit descending face-up run at the exposed end begins, or -1.
function runStart(col) {
  if (!col || col.length === 0) return -1
  var i = col.length - 1
  if (!col[i].up) return -1
  while (i > 0 && col[i - 1].up && col[i - 1].suit === col[i].suit && col[i - 1].rank === col[i].rank + 1) {
    i--
  }
  return i
}

function isRun(col, idx) {
  if (!col || idx < 0 || idx >= col.length) return false
  if (!col[idx].up) return false
  for (var k = idx + 1; k < col.length; k++) {
    if (!col[k].up || col[k].suit !== col[idx].suit || col[k - 1].rank !== col[k].rank + 1) {
      return false
    }
  }
  return true
}

function canMove(state, src, idx, dst) {
  if (state.won) return false
  if (src < 0 || src >= 10 || dst < 0 || dst >= 10 || src === dst) return false
  var srcCol = state.cols[src]
  if (!isRun(srcCol, idx)) return false
  var dstCol = state.cols[dst]
  if (dstCol.length === 0) return true
  var dstTop = dstCol[dstCol.length - 1]
  return dstTop.up && dstTop.rank === srcCol[idx].rank + 1
}

// Mutates the clone it is given: removes any complete K..A same-suit runs at column ends.
function completeRuns(state) {
  var changed = true
  while (changed) {
    changed = false
    for (var c = 0; c < 10; c++) {
      var col = state.cols[c]
      if (col.length >= 13) {
        var start = col.length - 13
        var suit = col[start].suit
        var ok = col[start].rank === 13 && col[start].up
        if (ok) {
          for (var k = 1; k < 13; k++) {
            var card = col[start + k]
            if (!card.up || card.suit !== suit || card.rank !== 13 - k) {
              ok = false
              break
            }
          }
        }
        if (ok) {
          col.splice(start, 13)
          state.found.push(suit)
          if (col.length > 0 && !col[col.length - 1].up) {
            col[col.length - 1].up = true
          }
          changed = true
        }
      }
    }
  }
  return state
}

function move(state, src, idx, dst) {
  if (!canMove(state, src, idx, dst)) return null
  var next = cloneState(state)
  next.hist.push(makeSnapshot(state))
  next.moves += 1
  var moved = next.cols[src].splice(idx)
  for (var i = 0; i < moved.length; i++) {
    next.cols[dst].push(moved[i])
  }
  if (next.cols[src].length > 0 && !next.cols[src][next.cols[src].length - 1].up) {
    next.cols[src][next.cols[src].length - 1].up = true
  }
  completeRuns(next)
  next.won = next.found.length === 8
  return next
}

function canDeal(state) {
  if (state.won) return { ok: false, reason: "won" }
  if (state.stock.length < 10) return { ok: false, reason: "empty-stock" }
  for (var c = 0; c < 10; c++) {
    if (state.cols[c].length === 0) return { ok: false, reason: "empty-column" }
  }
  return { ok: true, reason: "" }
}

function deal(state) {
  if (!canDeal(state).ok) return null
  var next = cloneState(state)
  next.hist.push(makeSnapshot(state))
  next.moves += 1
  var batch = next.stock.splice(0, 10)
  for (var c = 0; c < 10; c++) {
    batch[c].up = true
    next.cols[c].push(batch[c])
  }
  completeRuns(next)
  next.won = next.found.length === 8
  return next
}

function undo(state) {
  if (state.won || !state.hist || state.hist.length === 0) return null
  var next = cloneState(state)
  var snap = next.hist.pop()
  next.cols = cloneCols(snap.cols)
  next.stock = cloneCards(snap.stock)
  next.found = snap.found.slice()
  next.undos += 1
  next.won = false
  return next
}

function legalMoves(state) {
  if (state.won) return []
  var out = []
  for (var src = 0; src < 10; src++) {
    var srcCol = state.cols[src]
    var start = runStart(srcCol)
    if (start < 0) continue
    for (var idx = start; idx < srcCol.length; idx++) {
      var card = srcCol[idx]
      for (var dst = 0; dst < 10; dst++) {
        if (dst === src) continue
        var dstCol = state.cols[dst]
        if (dstCol.length === 0) {
          out.push({ src: src, idx: idx, dst: dst, cls: "empty" })
        } else {
          var dstTop = dstCol[dstCol.length - 1]
          if (dstTop.up && dstTop.rank === card.rank + 1) {
            var cls = dstTop.suit === card.suit ? "same-suit" : "other-suit"
            out.push({ src: src, idx: idx, dst: dst, cls: cls })
          }
        }
      }
    }
  }
  return out
}

function hasLegalMove(state) {
  return legalMoves(state).length > 0
}

var HINT_PRIORITY = { "same-suit": 1, "other-suit": 2, "empty": 3 }

// Spec hint order: same suit, other suit, empty column; then longest run,
// lowest source column, lowest destination column.
function sortHints(state, moves) {
  return moves.slice().sort(function(a, b) {
    return (HINT_PRIORITY[a.cls] - HINT_PRIORITY[b.cls])
      || ((state.cols[b.src].length - b.idx) - (state.cols[a.src].length - a.idx))
      || (a.src - b.src) || (a.dst - b.dst)
  })
}

// Pointless suggestions: splitting a same-suit run, moving a card that already
// sits on a next-higher card onto another suit or into an empty column (the XP
// quirk in the spec), and moving a whole column into an empty one.
function isPointless(state, m) {
  var col = state.cols[m.src]
  var below = m.idx > 0 ? col[m.idx - 1] : null
  var sitsOnNextHigher = below !== null && below.up && below.rank === col[m.idx].rank + 1
  if (sitsOnNextHigher && below.suit === col[m.idx].suit) return true
  if (sitsOnNextHigher && m.cls !== "same-suit") return true
  return m.cls === "empty" && m.idx === 0
}

function asHint(m) {
  return { kind: "move", src: m.src, idx: m.idx, dst: m.dst, cls: m.cls }
}

// Every suggestion repeated presses of Hint cycle through, in order: useful
// tableau moves, then the stock if a deal is legal. With neither, the blocked
// empty column (stock left) or else the pointless legal moves, so the list is
// [{ kind: "none" }] exactly when isStuck.
function hints(state) {
  if (state.won) return [{ kind: "none" }]
  var moves = legalMoves(state)
  var useful = []
  for (var i = 0; i < moves.length; i++) if (!isPointless(state, moves[i])) useful.push(moves[i])
  var out = sortHints(state, useful).map(asHint)
  var cd = canDeal(state)
  if (cd.ok) out.push({ kind: "deal" })
  if (out.length === 0 && cd.reason === "empty-column" && state.stock.length > 0) {
    for (var c = 0; c < 10; c++) {
      if (state.cols[c].length === 0) return [{ kind: "blocked", col: c }]
    }
  }
  if (out.length === 0) out = sortHints(state, moves).map(asHint)
  return out.length ? out : [{ kind: "none" }]
}

function hint(state) {
  return hints(state)[0]
}

function isStuck(state) {
  return !state.won && !hasLegalMove(state) && !canDeal(state).ok
}

function isStarted(state) {
  return state.moves > 0 || state.undos > 0
}

function saveState(state) {
  return {
    diff: state.diff,
    deal: state.deal,
    cols: cloneCols(state.cols),
    stock: cloneCards(state.stock),
    found: state.found.slice(),
    moves: state.moves,
    undos: state.undos,
    won: !!state.won
  }
}

function isNonNegInt(x) {
  return typeof x === "number" && isFinite(x) && x === Math.floor(x) && x >= 0
}

function validateState(obj) {
  if (!obj || typeof obj !== "object") return null
  var diff = obj.diff
  if (diff !== 1 && diff !== 2 && diff !== 4) return null
  if (!isValidDeal(obj.deal)) return null
  if (!Array.isArray(obj.cols) || obj.cols.length !== 10) return null
  if (!Array.isArray(obj.stock)) return null
  if (!Array.isArray(obj.found) || obj.found.length > 8) return null
  if (!isNonNegInt(obj.moves) || !isNonNegInt(obj.undos)) return null

  var allowedSuits = suitsForDiff(diff)
  var expectedBag = bag(diff)
  var seen = {}
  var count = 0
  var i, j

  function checkCard(c) {
    if (!c || typeof c !== "object") return null
    var id = c.id
    if (typeof id !== "number" || !isFinite(id) || id !== Math.floor(id) || id < 0 || id >= 104) return null
    if (seen[id]) return null
    var code = expectedBag[id]
    var expectedRank = RANKS.indexOf(code.charAt(0)) + 1
    var expectedSuit = code.charAt(1)
    if (c.rank !== expectedRank || c.suit !== expectedSuit) return null
    seen[id] = true
    count++
    return { id: id, suit: expectedSuit, rank: expectedRank, up: !!c.up }
  }

  var cols = []
  for (i = 0; i < 10; i++) {
    if (!Array.isArray(obj.cols[i])) return null
    var col = []
    for (j = 0; j < obj.cols[i].length; j++) {
      var cc = checkCard(obj.cols[i][j])
      if (!cc) return null
      col.push(cc)
    }
    cols.push(col)
  }

  var stock = []
  for (i = 0; i < obj.stock.length; i++) {
    var sc = checkCard(obj.stock[i])
    if (!sc) return null
    stock.push(sc)
  }

  var found = []
  for (i = 0; i < obj.found.length; i++) {
    var f = obj.found[i]
    if (typeof f !== "string" || allowedSuits.indexOf(f) < 0) return null
    found.push(f)
  }

  if (count + 13 * found.length !== 104) return null

  return {
    diff: diff,
    deal: obj.deal,
    cols: cols,
    stock: stock,
    found: found,
    moves: obj.moves,
    undos: obj.undos,
    won: found.length === 8,
    hist: []
  }
}

function emptyStats() {
  return { won: 0, lost: 0, streak: 0, bestWin: 0, bestLoss: 0, best: 0 }
}

function emptyAllStats() {
  return { "1": emptyStats(), "2": emptyStats(), "4": emptyStats() }
}

function cleanStats(obj) {
  var s = emptyStats()
  if (!obj || typeof obj !== "object") return s
  function intOr0(v) {
    return typeof v === "number" && isFinite(v) ? Math.floor(v) : 0
  }
  s.won = Math.max(0, intOr0(obj.won))
  s.lost = Math.max(0, intOr0(obj.lost))
  s.streak = intOr0(obj.streak)
  s.bestWin = Math.max(0, intOr0(obj.bestWin))
  s.bestLoss = Math.max(0, intOr0(obj.bestLoss))
  s.best = intOr0(obj.best)
  return s
}

function cleanAllStats(obj) {
  var out = emptyAllStats()
  if (!obj || typeof obj !== "object") return out
  for (var i = 0; i < DIFFS.length; i++) {
    var k = String(DIFFS[i])
    out[k] = cleanStats(obj[k])
  }
  return out
}

function recordResult(stats, won, finalScore) {
  var s = cleanStats(stats)
  if (won) {
    s.won++
    s.streak = s.streak > 0 ? s.streak + 1 : 1
    if (s.streak > s.bestWin) s.bestWin = s.streak
    if (s.won === 1 || finalScore > s.best) s.best = finalScore
  } else {
    s.lost++
    s.streak = s.streak < 0 ? s.streak - 1 : -1
    if (-s.streak > s.bestLoss) s.bestLoss = -s.streak
  }
  return s
}

function played(st) {
  return st.won + st.lost
}

function winPercent(st) {
  var p = played(st)
  return p ? Math.round(100 * st.won / p) : 0
}

if (typeof module !== "undefined" && module.exports) {
  module.exports = {
    MIN_DEAL: MIN_DEAL,
    MAX_DEAL: MAX_DEAL,
    RANKS: RANKS,
    FACE_RANKS: FACE_RANKS,
    DIFFS: DIFFS,
    cardCode: cardCode,
    faceName: faceName,
    isValidDeal: isValidDeal,
    parseDeal: parseDeal,
    randomDeal: randomDeal,
    bag: bag,
    dealOrder: dealOrder,
    newGame: newGame,
    score: score,
    runStart: runStart,
    isRun: isRun,
    canMove: canMove,
    completeRuns: completeRuns,
    move: move,
    canDeal: canDeal,
    deal: deal,
    undo: undo,
    legalMoves: legalMoves,
    hasLegalMove: hasLegalMove,
    hint: hint,
    hints: hints,
    isStuck: isStuck,
    isStarted: isStarted,
    saveState: saveState,
    validateState: validateState,
    emptyStats: emptyStats,
    emptyAllStats: emptyAllStats,
    cleanAllStats: cleanAllStats,
    recordResult: recordResult,
    played: played,
    winPercent: winPercent
  }
}
