import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Spider.js" as SP

// QuattroSpider table for omarchy-shell; all game rules live in Spider.js.
Item {
  id: root

  property bool opened: false
  readonly property string selfId: "io.github.advocu.quattrospider"

  property var shell: null
  onShellChanged: {
    if (!root.opened && root.shell && typeof root.shell.isPluginOpen === "function"
        && root.shell.isPluginOpen(root.selfId) === true)
      root.open("{}")
  }

  // ------------------------------------------------------------------ theme
  property color background: Commons.Color.menu.background
  property color foreground: Commons.Color.menu.text
  property color border: Commons.Color.menu.border
  property var borderSpec: Border.surfaceSpec("menu", "border", border, Math.max(1, Style.space(2)))
  property color accent: Commons.Color.accent
  property color urgent: Commons.Color.urgent
  readonly property int cornerRadius: Style.cornerRadius
  property string fontFamily: Style.font.menuFamily
  property int contentMargin: Style.spacing.panelPadding

  function lum(c) { return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b }
  function mix(a, b, t) {
    return Qt.rgba(a.r + (b.r - a.r) * t,
                   a.g + (b.g - a.g) * t,
                   a.b + (b.b - a.b) * t, 1)
  }
  readonly property bool darkSurface: root.lum(root.background) < 0.5
  readonly property color felt: root.mix(root.darkSurface ? Qt.darker(root.background, 1.45)
                                                          : Qt.darker(root.background, 1.10),
                                         root.accent, 0.10)
  readonly property color feltLine: root.mix(root.felt, root.foreground, 0.22)

  // ------------------------------------------------------------- game model
  property var game: null
  property int diff: 1
  property var allStats: SP.emptyAllStats()
  property bool counted: false
  property bool needsFreshDeal: false

  property bool selectOpen: false
  property string selectError: ""
  property bool diffOpen: false
  property int pendingDiff: 1
  property bool confirmDiffOpen: false
  property bool statsOpen: false
  property int statsDiff: 1
  property bool confirmClear: false
  property bool stuckOpen: false

  property string statusMessage: ""
  property var activeHint: null
  property var hintList: []
  property int hintIdx: 0
  property var hintGame: null

  property int rev: 0
  function touch() { root.rev++ }

  Timer {
    id: hintTimer
    interval: 1500
    repeat: false
    onTriggered: root.activeHint = null
  }

  Timer {
    id: msgTimer
    interval: 2200
    repeat: false
    onTriggered: root.statusMessage = ""
  }

  function showStatus(msg) {
    root.statusMessage = msg
    msgTimer.restart()
  }

  function diffLabel(d) {
    if (d === 1) return "1 suit"
    if (d === 2) return "2 suits"
    return "4 suits"
  }

  function currentStats() {
    var k = String(root.statsDiff)
    return root.allStats && root.allStats[k] ? root.allStats[k] : SP.emptyStats()
  }

  function streakText(st) {
    var s = st ? st.streak : 0
    if (s > 0) return s + (s === 1 ? " win" : " wins")
    if (s < 0) return (-s) + (s === -1 ? " loss" : " losses")
    return "0"
  }

  function recordLossIfNeeded() {
    if (root.game && SP.isStarted(root.game) && !root.counted && !root.game.won) {
      var k = String(root.diff)
      var next = SP.cleanAllStats(root.allStats)
      next[k] = SP.recordResult(next[k], false, 0)
      root.allStats = next
      root.counted = true
    }
  }

  function recordWinIfNeeded() {
    if (root.game && root.game.won && !root.counted) {
      var k = String(root.diff)
      var next = SP.cleanAllStats(root.allStats)
      next[k] = SP.recordResult(next[k], true, SP.score(root.game))
      root.allStats = next
      root.counted = true
    }
  }

  function startDeal(dealNum, newDiff, countAbandon) {
    if (countAbandon) root.recordLossIfNeeded()
    root.stopCascade()
    root.cancelDrag()
    root.diff = newDiff
    root.game = SP.newGame(dealNum, newDiff)
    root.counted = false
    root.needsFreshDeal = false
    root.selectOpen = false
    root.selectError = ""
    root.diffOpen = false
    root.confirmDiffOpen = false
    root.statsOpen = false
    root.confirmClear = false
    root.stuckOpen = false
    root.activeHint = null
    root.statusMessage = ""
    root.touch()
    root.save()
  }

  function newGame() {
    root.startDeal(SP.randomDeal(Math.random()), root.diff, true)
  }

  function restartGame() {
    var n = root.game ? root.game.deal : SP.randomDeal(Math.random())
    root.startDeal(n, root.diff, true)
  }

  function chooseDifficulty(d) {
    if (d !== 1 && d !== 2 && d !== 4) return
    if (root.game && SP.isStarted(root.game) && !root.game.won) {
      root.pendingDiff = d
      root.confirmDiffOpen = true
    } else {
      root.startDeal(SP.randomDeal(Math.random()), d, false)
    }
  }

  function confirmDifficultyChange() {
    root.startDeal(SP.randomDeal(Math.random()), root.pendingDiff, true)
    Qt.callLater(function() { keyCatcher.forceActiveFocus() })
  }

  function submitSelectDeal() {
    var n = SP.parseDeal(dealInput.text)
    if (n === null) {
      root.selectError = "Enter a number from 1 to 1,000,000"
      return
    }
    root.startDeal(n, root.diff, true)
    Qt.callLater(function() { keyCatcher.forceActiveFocus() })
  }

  function afterAction() {
    if (!root.game) return
    if (root.game.won) {
      root.recordWinIfNeeded()
      root.startCascade()
    } else if (SP.isStuck(root.game)) {
      root.stuckOpen = true
    }
    root.save()
  }

  function executeMove(src, idx, dst) {
    if (!root.game || root.game.won || root.stuckOpen) return false
    var next = SP.move(root.game, src, idx, dst)
    if (!next) return false
    root.game = next
    root.activeHint = null
    root.statusMessage = ""
    root.touch()
    root.afterAction()
    return true
  }

  function dealFromStock() {
    if (!root.game || root.game.won || root.stuckOpen) return
    var cd = SP.canDeal(root.game)
    if (!cd.ok) {
      if (cd.reason === "empty-column") {
        root.showStatus("Can't deal while a column is empty")
      } else if (cd.reason === "empty-stock") {
        root.showStatus("No more deals")
      }
      return
    }
    var next = SP.deal(root.game)
    if (!next) return
    root.game = next
    root.activeHint = null
    root.statusMessage = ""
    root.touch()
    root.afterAction()
  }

  function undoMove() {
    if (!root.game || root.game.won || !root.game.hist || root.game.hist.length === 0) return
    root.cancelDrag()
    var next = SP.undo(root.game)
    if (!next) return
    root.stuckOpen = false
    root.game = next
    root.activeHint = null
    root.statusMessage = ""
    root.touch()
    root.afterAction()
  }

  function showHint() {
    if (!root.game || root.game.won || root.stuckOpen) return
    // Repeated presses on the same position cycle through SP.hints; any action
    // replaces root.game, so the list is rebuilt rather than reused stale.
    if (root.hintGame !== root.game) {
      root.hintList = SP.hints(root.game)
      root.hintIdx = 0
      root.hintGame = root.game
    } else {
      root.hintIdx = (root.hintIdx + 1) % root.hintList.length
    }
    var h = root.hintList[root.hintIdx]
    if (h.kind === "move" || h.kind === "deal") {
      root.activeHint = h
      hintTimer.restart()
    } else if (h.kind === "blocked") {
      root.activeHint = h
      hintTimer.restart()
      root.showStatus("Deal blocked: a column is empty")
    } else {
      root.activeHint = null
      root.showStatus("No more legal moves")
    }
  }

  function endGameFromStuck() {
    root.recordLossIfNeeded()
    root.startDeal(SP.randomDeal(Math.random()), root.diff, false)
    Qt.callLater(function() { keyCatcher.forceActiveFocus() })
  }

  // ------------------------------------------------------------- persistence
  // Saved through FileView with atomic writes. FileView creates the state
  // directory itself on the first write.
  readonly property string home: Quickshell.env("HOME")
  readonly property string statePath: root.home + "/.local/state/omarchy-quattrospider/state.json"
  property bool stateLoaded: false

  FileView {
    id: stateFile
    path: root.statePath
    atomicWrites: true
    printErrors: false
    onLoaded: root.loadSavedState(stateFile.text())
    onLoadFailed: function(err) { root.loadSavedState("") }
  }

  function writeState() {
    if (!root.stateLoaded) return
    saveTimer.stop()
    var payload = JSON.stringify({
      version: 1,
      diff: root.diff,
      counted: root.counted,
      game: (root.game && !root.game.won) ? SP.saveState(root.game) : null,
      stats: root.allStats
    }, null, 2) + "\n"
    stateFile.setText(payload)
  }

  function save() {
    if (!root.stateLoaded) return
    saveTimer.restart()
  }

  Timer {
    id: saveTimer
    interval: 400
    repeat: false
    onTriggered: root.writeState()
  }

  function loadSavedState(raw) {
    if (root.stateLoaded) return
    root.stateLoaded = true
    var st = null
    try { st = JSON.parse(String(raw || "").trim()) } catch (e) {}
    if (st && typeof st === "object") {
      root.allStats = SP.cleanAllStats(st.stats)
      if (st.diff === 1 || st.diff === 2 || st.diff === 4) {
        root.diff = st.diff
      }
      if (st.game && typeof st.game === "object") {
        var valid = SP.validateState(st.game)
        if (valid) {
          root.game = valid
          root.diff = valid.diff
          root.counted = st.counted === true
          root.stuckOpen = !valid.won && SP.isStuck(valid)
          root.needsFreshDeal = valid.won
          root.touch()
          if (root.opened && (root.needsFreshDeal || !root.game)) {
            root.startDeal(SP.randomDeal(Math.random()), root.diff, false)
          }
          return
        }
      }
    }
    // Nothing saved: deal on first open rather than writing a file at shell start.
    root.needsFreshDeal = true
    if (root.opened && (root.needsFreshDeal || !root.game)) {
      root.startDeal(SP.randomDeal(Math.random()), root.diff, false)
    }
  }

  // ------------------------------------------------------------- open/close
  function open(payloadJson) {
    root.opened = true
    if (root.stateLoaded && (root.needsFreshDeal || !root.game)) {
      root.startDeal(SP.randomDeal(Math.random()), root.diff, false)
    }
    root.selectOpen = false
    root.selectError = ""
    root.diffOpen = false
    root.confirmDiffOpen = false
    root.statsOpen = false
    root.confirmClear = false
    Qt.callLater(function() { keyCatcher.forceActiveFocus() })
  }

  function close() {
    if (!root.opened) return
    root.opened = false
    root.cancelDrag()
    root.selectOpen = false
    root.diffOpen = false
    root.confirmDiffOpen = false
    root.statsOpen = false
    root.confirmClear = false
    root.recordLossIfNeeded()
    if (root.game && root.game.won) {
      root.stopCascade()
      root.needsFreshDeal = true
      root.game = null
      root.counted = false
      root.writeState()
    } else {
      root.writeState()
    }
    if (root.shell && typeof root.shell.hide === "function")
      root.shell.hide(root.selfId)
  }

  function toggle() {
    if (root.opened) root.close()
    else root.open("{}")
  }

  // ------------------------------------------------------------------ layout
  readonly property real tableW: table.width
  readonly property real tableH: table.height

  readonly property int cardW: {
    var byWidth = root.tableW / 11.4
    var byHeight = (root.tableH / 3.4) / 1.4
    return Math.max(20, Math.floor(Math.min(byWidth, byHeight)))
  }
  readonly property int cardH: Math.round(root.cardW * 1.4)

  readonly property var layout: root.computeLayout(root.rev, root.cardW, root.cardH,
                                                   root.tableW, root.tableH)

  function computeLayout(rev, cw, ch, tw, th) {
    var cards = []
    var i
    for (i = 0; i < 104; i++) {
      cards.push({ x: 0, y: 0, z: 0, col: -1, idx: -1, up: false, suit: "S", rank: 1, visible: false, movable: false })
    }

    var gap = Math.max(2, Math.round(cw * 0.12))
    var gridW = 10 * cw + 9 * gap
    var mx = Math.max(0, Math.round((tw - gridW) / 2))
    var colX = []
    for (i = 0; i < 10; i++) colX.push(mx + i * (cw + gap))

    var tabY = 0
    var bottomGap = Math.max(6, Math.round(ch * 0.14))
    var bottomY = Math.max(tabY + ch + 4, th - ch)
    var availH = Math.max(ch, bottomY - bottomGap - tabY)
    var colH = [ch, ch, ch, ch, ch, ch, ch, ch, ch, ch]

    var foundX = []
    var foundGap = Math.max(2, Math.round(cw * 0.08))
    for (i = 0; i < 8; i++) foundX.push(mx + i * (cw + foundGap))

    var stockDeals = root.game ? Math.floor(root.game.stock.length / 10) : 0
    var stockStep = Math.max(5, Math.round(cw * 0.18))
    var stockRightX = colX[9]

    if (!root.game) {
      return {
        cards: cards, colX: colX, colH: colH, tabY: tabY,
        bottomY: bottomY, foundX: foundX,
        stockDeals: 0, stockStep: stockStep, stockRightX: stockRightX,
        gap: gap, cw: cw, ch: ch
      }
    }

    colH = []
    for (var c = 0; c < 10; c++) {
      var col = root.game.cols[c]
      var nDown = 0
      var nUp = 0
      for (i = 0; i < col.length - 1; i++) {
        if (col[i].up) nUp++
        else nDown++
      }
      var dStep = Math.max(3, ch * 0.11)
      var uStep = Math.max(6, ch * 0.24)
      var span = nDown * dStep + nUp * uStep
      if (span + ch > availH && span > 0) {
        var factor = Math.max(0, (availH - ch) / span)
        dStep = dStep * factor
        uStep = uStep * factor
      }

      var y = tabY
      var lastY = tabY
      for (i = 0; i < col.length; i++) {
        var card = col[i]
        var ry = Math.round(y)
        cards[card.id] = {
          x: colX[c],
          y: ry,
          z: 300 + c * 40 + i,
          col: c,
          idx: i,
          up: !!card.up,
          suit: card.suit,
          rank: card.rank,
          visible: true,
          movable: SP.isRun(col, i)
        }
        lastY = ry
        y += card.up ? uStep : dStep
      }
      colH.push(Math.max(ch, lastY - tabY + ch))
    }

    return {
      cards: cards, colX: colX, colH: colH, tabY: tabY,
      bottomY: bottomY, foundX: foundX,
      stockDeals: stockDeals, stockStep: stockStep, stockRightX: stockRightX,
      gap: gap, cw: cw, ch: ch
    }
  }

  // ---------------------------------------------------------------- dragging
  property var dragCards: []
  property var dragBase: []
  property var dragSrc: null
  property real dragDX: 0
  property real dragDY: 0
  property bool dragMoved: false
  readonly property bool dragging: root.dragCards.length > 0

  function dragIndexOf(arr, cardId) {
    for (var i = 0; i < arr.length; i++) if (arr[i] === cardId) return i
    return -1
  }

  function beginDrag(cardId) {
    if (!root.game || root.game.won || root.stuckOpen) return false
    var info = root.layout.cards[cardId]
    if (!info || !info.visible || !info.up || info.col < 0) return false
    var col = root.game.cols[info.col]
    if (!SP.isRun(col, info.idx)) return false

    var run = []
    var base = []
    for (var i = info.idx; i < col.length; i++) {
      var id = col[i].id
      var ri = root.layout.cards[id]
      run.push(id)
      base.push({ x: ri.x, y: ri.y })
    }

    root.dragCards = run
    root.dragBase = base
    root.dragSrc = { col: info.col, idx: info.idx }
    root.dragDX = 0
    root.dragDY = 0
    root.dragMoved = false
    return true
  }

  function cancelDrag() {
    root.dragCards = []
    root.dragBase = []
    root.dragSrc = null
    root.dragDX = 0
    root.dragDY = 0
  }

  function overlap(ax, ay, aw, ah, bx, by, bw, bh) {
    var w = Math.min(ax + aw, bx + bw) - Math.max(ax, bx)
    var h = Math.min(ay + ah, by + bh) - Math.max(ay, by)
    return (w > 0 && h > 0) ? w * h : 0
  }

  function dropDrag() {
    if (!root.dragging || !root.dragSrc || !root.game) { root.cancelDrag(); return }

    var rx = root.dragBase[0].x + root.dragDX
    var ry = root.dragBase[0].y + root.dragDY
    var L = root.layout
    var src = root.dragSrc

    var bestScore = 0
    var bestDst = -1
    for (var dst = 0; dst < 10; dst++) {
      if (!SP.canMove(root.game, src.col, src.idx, dst)) continue
      var targetH = Math.max(L.colH[dst] + Math.round(root.cardH * 0.25), L.bottomY - L.tabY)
      var area = root.overlap(rx, ry, root.cardW, root.cardH, L.colX[dst], L.tabY, root.cardW, targetH)
      if (area > bestScore) { bestScore = area; bestDst = dst }
    }

    if (bestDst >= 0) {
      root.executeMove(src.col, src.idx, bestDst)
      root.cancelDrag()
    } else {
      root.cancelDrag()
      root.touch()
    }
  }

  // ------------------------------------------------------------- win cascade
  // Spider's foundations sit on the floor of the table, so each card is thrown
  // upward from its slot and bounces away; a new card launches every 6
  // frames so all 104 finish in seconds, not one card at a time.
  property bool cascading: false
  property var cascadeQueue: []
  property var fallers: []
  property int cascadeTick: 0

  function startCascade() {
    if (!root.game) return
    var q = []
    var L = root.layout
    for (var r = 13; r >= 1; r--) {
      for (var f = 0; f < root.game.found.length; f++) {
        q.push({
          url: root.cardImage(root.game.found[f], r),
          x: L.foundX[f],
          y: L.bottomY
        })
      }
    }
    root.cascadeQueue = q
    root.fallers = []
    root.cascadeTick = 0
    root.cascading = true
    cascade.clear()
  }

  function stopCascade() {
    root.cascading = false
    root.cascadeQueue = []
    root.fallers = []
    cascade.clear()
  }

  function stepCascade() {
    var list = root.fallers.slice()
    if (root.cascadeTick++ % 6 === 0 && root.cascadeQueue.length > 0) {
      var q = root.cascadeQueue.slice()
      var item = q.shift()
      root.cascadeQueue = q
      var dir = Math.random() < 0.5 ? -1 : 1
      list.push({
        url: item.url,
        x: item.x,
        y: item.y,
        vx: dir * root.cardW * (0.05 + Math.random() * 0.07),
        vy: -root.cardH * (0.17 + Math.random() * 0.08)
      })
    }

    var floor = root.tableH - root.cardH
    var alive = []
    for (var i = 0; i < list.length; i++) {
      var fl = list[i]
      fl.x += fl.vx
      fl.y += fl.vy
      fl.vy += root.cardH * 0.013
      if (fl.y > floor) {
        fl.y = floor
        fl.vy = -fl.vy * 0.72
      }
      cascade.paintCard(fl.url, fl.x, fl.y)
      if (fl.x + root.cardW >= 0 && fl.x <= root.tableW) alive.push(fl)
    }
    root.fallers = alive
    if (alive.length === 0 && root.cascadeQueue.length === 0) root.cascading = false
  }

  Timer {
    id: cascadeTimer
    interval: 16
    repeat: true
    running: root.cascading && root.opened && root.game && root.game.won
    onTriggered: root.stepCascade()
  }

  // --------------------------------------------------------------- card art
  readonly property url tableImage: Qt.resolvedUrl("cards/table.png")
  readonly property url backImage: Qt.resolvedUrl("cards/back.png")

  function cardImage(suit, rank) {
    return Qt.resolvedUrl("cards/" + SP.faceName({ suit: suit, rank: rank }) + ".png")
  }

  // ------------------------------------------------------------------- panel
  PanelWindow {
    id: panel
    visible: root.opened
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    WlrLayershell.namespace: "omarchy-quattrospider"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: root.opened ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore

    MouseArea {
      anchors.fill: parent
      onClicked: root.close()
    }

    BorderSurface {
      id: surface
      width: Math.min(Style.space(1120), panel.width - Style.gapsOut * 2)
      height: Math.min(Style.space(780),
                       panel.height - Style.bar.sizeHorizontal - Style.gapsOut * 2)
      anchors.centerIn: parent
      radius: root.cornerRadius
      color: root.background
      borderSpec: root.borderSpec
      padding: root.contentMargin
      clip: true

      MouseArea { anchors.fill: parent; onClicked: {} }

      Item {
        id: keyCatcher
        anchors.fill: parent
        focus: true
        Keys.onPressed: function(event) {
          if (event.key === Qt.Key_Escape) {
            if (root.confirmDiffOpen) {
              root.confirmDiffOpen = false
              keyCatcher.forceActiveFocus()
            } else if (root.diffOpen) {
              root.diffOpen = false
              keyCatcher.forceActiveFocus()
            } else if (root.selectOpen) {
              root.selectOpen = false
              root.selectError = ""
              keyCatcher.forceActiveFocus()
            } else if (root.statsOpen) {
              root.statsOpen = false
              root.confirmClear = false
              keyCatcher.forceActiveFocus()
            } else if (root.stuckOpen) {
              root.stuckOpen = false
              keyCatcher.forceActiveFocus()
            } else {
              root.close()
            }
          } else if (event.key === Qt.Key_F2) {
            root.newGame()
          } else if (event.key === Qt.Key_F3) {
            root.selectOpen = false
            root.statsOpen = false
            root.confirmClear = false
            root.confirmDiffOpen = false
            root.diffOpen = !root.diffOpen
          } else if (event.key === Qt.Key_F4) {
            root.selectOpen = false
            root.diffOpen = false
            root.confirmDiffOpen = false
            root.statsDiff = root.diff
            root.statsOpen = !root.statsOpen
            root.confirmClear = false
          } else if (event.key === Qt.Key_F10
                     || (event.key === Qt.Key_Z && (event.modifiers & Qt.ControlModifier))) {
            root.undoMove()
          } else if (event.key === Qt.Key_D) {
            root.dealFromStock()
          } else if (event.key === Qt.Key_H || event.key === Qt.Key_M) {
            root.showHint()
          } else {
            return
          }
          event.accepted = true
        }
      }

      // ------------------------------------------------------------- header
      Item {
        id: header
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.topMargin: surface.contentTopInset
        anchors.leftMargin: surface.contentLeftInset
        anchors.rightMargin: surface.contentRightInset
        height: Math.max(titleRow.implicitHeight, controls.implicitHeight)

        Row {
          id: titleRow
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.spacing.md

          Text {
            text: "♥  QuattroSpider"
            color: root.accent
            font.family: root.fontFamily
            font.pixelSize: Style.font.title
            font.bold: true
            anchors.verticalCenter: parent.verticalCenter
          }

          Text {
            text: root.game ? (root.diffLabel(root.diff) + "  ·  Game #" + root.game.deal) : ""
            color: root.foreground
            opacity: 0.78
            font.family: root.fontFamily
            font.pixelSize: Style.font.body
            anchors.verticalCenter: parent.verticalCenter
          }
        }

        Row {
          id: controls
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.spacing.xs

          Button {
            text: "New"
            bordered: true
            fontFamily: root.fontFamily
            tooltipText: "Deal a new random game  (F2)"
            onClicked: root.newGame()
          }
          Button {
            text: "Difficulty"
            bordered: true
            selected: root.diffOpen
            fontFamily: root.fontFamily
            tooltipText: "Choose 1, 2, or 4 suits  (F3)"
            onClicked: {
              root.selectOpen = false
              root.statsOpen = false
              root.confirmClear = false
              root.confirmDiffOpen = false
              root.diffOpen = !root.diffOpen
            }
          }
          Button {
            text: "Select"
            bordered: true
            selected: root.selectOpen
            fontFamily: root.fontFamily
            tooltipText: "Select deal 1-1,000,000"
            onClicked: {
              root.diffOpen = false
              root.confirmDiffOpen = false
              root.statsOpen = false
              root.confirmClear = false
              root.selectOpen = !root.selectOpen
              root.selectError = ""
              if (root.selectOpen) {
                dealInput.text = ""
                Qt.callLater(function() { dealInput.forceActiveFocus() })
              } else {
                keyCatcher.forceActiveFocus()
              }
            }
          }
          Button {
            text: "Restart"
            bordered: true
            fontFamily: root.fontFamily
            tooltipText: "Restart this deal from the beginning"
            onClicked: root.restartGame()
          }
          Button {
            text: "Deal"
            bordered: true
            fontFamily: root.fontFamily
            tooltipText: "Deal a row from the stock  (D)"
            enabled: root.game && !root.game.won && root.game.stock.length >= 10
            opacity: enabled ? 1 : 0.4
            onClicked: root.dealFromStock()
          }
          Button {
            text: "Hint"
            bordered: true
            fontFamily: root.fontFamily
            tooltipText: "Show an available move  (H / M)"
            enabled: root.game && !root.game.won
            opacity: enabled ? 1 : 0.4
            onClicked: root.showHint()
          }
          Button {
            text: "Undo"
            bordered: true
            fontFamily: root.fontFamily
            tooltipText: "Undo last action  (Ctrl+Z / F10)"
            enabled: root.game && !root.game.won && root.game.hist && root.game.hist.length > 0
            opacity: enabled ? 1 : 0.4
            onClicked: root.undoMove()
          }
          Button {
            text: "Stats"
            bordered: true
            selected: root.statsOpen
            fontFamily: root.fontFamily
            tooltipText: "View per-difficulty statistics  (F4)"
            onClicked: {
              root.selectOpen = false
              root.diffOpen = false
              root.confirmDiffOpen = false
              root.statsDiff = root.diff
              root.statsOpen = !root.statsOpen
              root.confirmClear = false
            }
          }
        }
      }

      // --------------------------------------------------------- status row
      Item {
        id: statusRow
        anchors.top: header.bottom
        anchors.left: header.left
        anchors.right: header.right
        anchors.topMargin: Style.spacing.xs
        height: Math.max(statusLeftRow.implicitHeight, statusRight.implicitHeight) + Style.spacing.sm

        Row {
          id: statusLeftRow
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          spacing: Style.spacing.md

          Item {
            width: scoreText.implicitWidth
            height: scoreText.implicitHeight
            anchors.verticalCenter: parent.verticalCenter

            Text {
              id: scoreText
              text: "Score " + (root.game ? SP.score(root.game) : 500)
              color: root.accent
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              font.bold: true
            }

            MouseArea {
              anchors.fill: parent
              cursorShape: Qt.PointingHandCursor
              onClicked: root.showHint()
            }
          }

          Text {
            text: "Moves " + (root.game ? root.game.moves : 0)
              + "   ·   Deals left " + (root.game ? Math.floor(root.game.stock.length / 10) : 5)
              + "   ·   Suits " + (root.game ? root.game.found.length : 0) + " of 8"
            color: root.foreground
            opacity: 0.72
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            anchors.verticalCenter: parent.verticalCenter
          }

          Text {
            visible: root.statusMessage !== ""
            text: root.statusMessage
            color: root.urgent
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            font.bold: true
            anchors.verticalCenter: parent.verticalCenter
          }
        }

        Text {
          id: statusRight
          anchors.right: parent.right
          anchors.verticalCenter: parent.verticalCenter
          text: "F2 new · F3 difficulty · F4 stats · D deal · H hint · Ctrl+Z undo · esc close"
          color: root.foreground
          opacity: 0.42
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
        }
      }

      // ---------------------------------------------------- difficulty bar
      Rectangle {
        id: diffBar
        visible: root.diffOpen
        anchors.top: statusRow.bottom
        anchors.left: header.left
        anchors.right: header.right
        anchors.topMargin: Style.spacing.xs
        height: visible ? (diffRow.implicitHeight + Style.spacing.sm * 2) : 0
        radius: Math.max(2, root.cornerRadius * 0.6)
        color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.06)
        border.width: 1
        border.color: root.border

        Row {
          id: diffRow
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          anchors.leftMargin: Style.spacing.md
          spacing: Style.spacing.sm

          Text {
            text: "Difficulty:"
            color: root.foreground
            font.family: root.fontFamily
            font.pixelSize: Style.font.body
            anchors.verticalCenter: parent.verticalCenter
          }

          Button {
            text: "1 Suit (Beginner)"
            bordered: true
            selected: root.diff === 1
            fontFamily: root.fontFamily
            onClicked: root.chooseDifficulty(1)
          }
          Button {
            text: "2 Suits (Intermediate)"
            bordered: true
            selected: root.diff === 2
            fontFamily: root.fontFamily
            onClicked: root.chooseDifficulty(2)
          }
          Button {
            text: "4 Suits (Advanced)"
            bordered: true
            selected: root.diff === 4
            fontFamily: root.fontFamily
            onClicked: root.chooseDifficulty(4)
          }
          Button {
            text: "Cancel"
            bordered: true
            fontFamily: root.fontFamily
            onClicked: {
              root.diffOpen = false
              root.confirmDiffOpen = false
              keyCatcher.forceActiveFocus()
            }
          }
        }
      }

      // ---------------------------------------------------- select game bar
      Rectangle {
        id: selectBar
        visible: root.selectOpen
        anchors.top: statusRow.bottom
        anchors.left: header.left
        anchors.right: header.right
        anchors.topMargin: Style.spacing.xs
        height: visible ? (selectRow.implicitHeight + Style.spacing.sm * 2) : 0
        radius: Math.max(2, root.cornerRadius * 0.6)
        color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.06)
        border.width: 1
        border.color: root.selectError !== "" ? root.urgent : root.border

        Row {
          id: selectRow
          anchors.left: parent.left
          anchors.verticalCenter: parent.verticalCenter
          anchors.leftMargin: Style.spacing.md
          spacing: Style.spacing.sm

          Text {
            text: "Deal # (1-1,000,000):"
            color: root.foreground
            font.family: root.fontFamily
            font.pixelSize: Style.font.body
            anchors.verticalCenter: parent.verticalCenter
          }

          Rectangle {
            width: Style.space(130)
            height: dealInput.implicitHeight + Style.spacing.xs * 2
            radius: Math.max(2, root.cornerRadius * 0.4)
            color: root.background
            border.width: 1
            border.color: dealInput.activeFocus ? root.accent : root.border
            anchors.verticalCenter: parent.verticalCenter

            TextInput {
              id: dealInput
              anchors.fill: parent
              anchors.leftMargin: Style.spacing.sm
              anchors.rightMargin: Style.spacing.sm
              verticalAlignment: TextInput.AlignVCenter
              color: root.foreground
              font.family: root.fontFamily
              font.pixelSize: Style.font.body
              maximumLength: 7
              onAccepted: root.submitSelectDeal()
              Keys.onEscapePressed: {
                root.selectOpen = false
                root.selectError = ""
                keyCatcher.forceActiveFocus()
              }
            }
          }

          Button {
            text: "Deal"
            bordered: true
            fontFamily: root.fontFamily
            onClicked: root.submitSelectDeal()
          }

          Button {
            text: "Cancel"
            bordered: true
            fontFamily: root.fontFamily
            onClicked: {
              root.selectOpen = false
              root.selectError = ""
              keyCatcher.forceActiveFocus()
            }
          }

          Text {
            visible: root.selectError !== ""
            text: root.selectError
            color: root.urgent
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            anchors.verticalCenter: parent.verticalCenter
          }
        }
      }

      PanelSeparator {
        id: sep
        anchors.top: root.diffOpen ? diffBar.bottom
                   : root.selectOpen ? selectBar.bottom
                   : statusRow.bottom
        anchors.left: header.left
        anchors.right: header.right
        anchors.topMargin: Style.spacing.sm
      }

      // -------------------------------------------------------------- table
      Rectangle {
        id: feltSurface
        anchors.top: sep.bottom
        anchors.left: header.left
        anchors.right: header.right
        anchors.bottom: parent.bottom
        anchors.topMargin: Style.spacing.md
        anchors.bottomMargin: surface.contentBottomInset
        radius: Math.max(2, root.cornerRadius)
        color: root.felt
        clip: true

        Image {
          id: tableTile
          readonly property int tileSize: Math.max(160, Math.round(feltSurface.width * 0.34))

          anchors.fill: parent
          source: root.tableImage
          fillMode: Image.Tile
          sourceSize.width: tableTile.tileSize
          sourceSize.height: tableTile.tileSize
          smooth: true
          cache: true
        }

        Item {
          id: table
          anchors.fill: parent
          anchors.margins: Math.max(Style.spacing.sm, Math.round(feltSurface.width * 0.013))

          // --------------------------------------------- empty column slots
          Repeater {
            model: 10
            delegate: Item {
              readonly property var lay: root.layout
              readonly property bool isHintDst: root.activeHint !== null
                && ((root.activeHint.kind === "move" && root.activeHint.dst === index)
                    || (root.activeHint.kind === "blocked" && root.activeHint.col === index))
              width: root.cardW
              height: root.cardH
              z: 0
              x: lay.colX[index]
              y: lay.tabY

              Rectangle {
                anchors.fill: parent
                radius: Math.max(2, root.cardW * 0.09)
                color: "transparent"
                border.width: isHintDst ? 2 : 1
                border.color: isHintDst
                  ? (root.activeHint.kind === "blocked" ? root.urgent : root.accent)
                  : root.feltLine
                opacity: isHintDst ? 0.95 : 0.45
              }
            }
          }

          // ---------------------------------------------- foundation slots
          Repeater {
            model: 8
            delegate: Item {
              readonly property var lay: root.layout
              readonly property bool completed: root.game && index < root.game.found.length
              width: root.cardW
              height: root.cardH
              z: 10
              x: lay.foundX[index]
              y: lay.bottomY

              Rectangle {
                visible: !completed
                anchors.fill: parent
                radius: Math.max(2, root.cardW * 0.09)
                color: "transparent"
                border.width: 1
                border.color: root.feltLine
                opacity: 0.45
              }

              Image {
                visible: completed
                anchors.fill: parent
                source: completed ? root.cardImage(root.game.found[index], 13) : ""
                fillMode: Image.PreserveAspectFit
                sourceSize.width: Math.max(64, Math.round(root.cardW * 2))
                smooth: true
                mipmap: true
                cache: true
              }
            }
          }

          // ---------------------------------------------------- stock piles
          Item {
            id: stockArea
            readonly property var lay: root.layout
            readonly property int deals: lay.stockDeals
            visible: deals > 0
            x: lay.stockRightX - Math.max(0, deals - 1) * lay.stockStep
            y: lay.bottomY
            width: root.cardW + Math.max(0, deals - 1) * lay.stockStep
            height: root.cardH
            z: 20

            Repeater {
              model: stockArea.deals
              delegate: Item {
                x: index * stockArea.lay.stockStep
                y: 0
                width: root.cardW
                height: root.cardH
                z: index

                Image {
                  anchors.fill: parent
                  source: root.backImage
                  fillMode: Image.PreserveAspectFit
                  sourceSize.width: Math.max(64, Math.round(root.cardW * 2))
                  smooth: true
                  mipmap: true
                  cache: true
                }
              }
            }

            Rectangle {
              visible: root.activeHint !== null && root.activeHint.kind === "deal"
              anchors.fill: parent
              radius: Math.max(2, root.cardW * 0.09)
              color: "transparent"
              border.width: 3
              border.color: root.accent
              z: 50
            }

            MouseArea {
              anchors.fill: parent
              cursorShape: Qt.PointingHandCursor
              onClicked: root.dealFromStock()
            }
          }

          // ---------------------------------------------------------- cards
          Repeater {
            model: 104
            delegate: Item {
              id: cardItem

              readonly property int cardId: index
              readonly property var info: root.layout.cards[cardId]
              readonly property int heldIdx: root.dragIndexOf(root.dragCards, cardId)
              readonly property bool held: heldIdx >= 0
              readonly property real baseX: held && root.dragBase.length > heldIdx
                                              ? root.dragBase[heldIdx].x : 0
              readonly property real baseY: held && root.dragBase.length > heldIdx
                                              ? root.dragBase[heldIdx].y : 0
              readonly property bool hintSrc: root.activeHint !== null
                && root.activeHint.kind === "move"
                && info.visible
                && info.col === root.activeHint.src
                && info.idx >= root.activeHint.idx
              readonly property bool hintDst: root.activeHint !== null
                && root.activeHint.kind === "move"
                && info.visible
                && info.col === root.activeHint.dst
                && root.game
                && info.idx === root.game.cols[info.col].length - 1

              visible: info.visible
              width: root.cardW
              height: root.cardH
              x: held ? baseX + root.dragDX : info.x
              y: held ? baseY + root.dragDY : info.y
              z: held ? 900 + heldIdx : info.z

              Behavior on x {
                enabled: !cardItem.held
                NumberAnimation { duration: 130; easing.type: Easing.OutCubic }
              }
              Behavior on y {
                enabled: !cardItem.held
                NumberAnimation { duration: 130; easing.type: Easing.OutCubic }
              }

              Rectangle {
                id: body
                anchors.fill: parent
                radius: Math.max(2, root.cardW * 0.09)
                color: "transparent"
                scale: cardItem.held ? 1.04 : 1.0
                Behavior on scale { NumberAnimation { duration: 90 } }

                Image {
                  anchors.fill: parent
                  source: cardItem.info.up
                    ? root.cardImage(cardItem.info.suit, cardItem.info.rank)
                    : root.backImage
                  fillMode: Image.PreserveAspectFit
                  sourceSize.width: Math.max(64, Math.round(root.cardW * 2))
                  smooth: true
                  mipmap: true
                  asynchronous: true
                  cache: true
                }

                // Hint outline drawn over the face (a border on body itself sits under the image).
                Rectangle {
                  anchors.fill: parent
                  radius: body.radius
                  color: "transparent"
                  visible: cardItem.hintSrc || cardItem.hintDst
                  border.width: 3
                  border.color: root.accent
                }
              }

              MouseArea {
                id: grab
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton
                enabled: cardItem.info.visible && cardItem.info.up && !root.stuckOpen
                         && !(root.game && root.game.won)
                cursorShape: cardItem.info.movable ? Qt.PointingHandCursor : Qt.ArrowCursor
                property point pressPt: Qt.point(0, 0)
                property bool armed: false

                onPressed: function(mouse) {
                  grab.armed = false
                  if (root.beginDrag(cardItem.cardId)) {
                    grab.armed = true
                    grab.pressPt = grab.mapToItem(table, mouse.x, mouse.y)
                  }
                }

                onPositionChanged: function(mouse) {
                  if (!grab.armed || !root.dragging) return
                  var p = grab.mapToItem(table, mouse.x, mouse.y)
                  root.dragDX = p.x - grab.pressPt.x
                  root.dragDY = p.y - grab.pressPt.y
                  if (!root.dragMoved
                      && Math.abs(root.dragDX) + Math.abs(root.dragDY) > 4)
                    root.dragMoved = true
                }

                onReleased: function(mouse) {
                  if (!grab.armed) return
                  grab.armed = false
                  if (root.dragMoved) root.dropDrag()
                  else { root.cancelDrag(); root.touch() }
                }

                onCanceled: {
                  grab.armed = false
                  root.cancelDrag()
                  root.touch()
                }
              }
            }
          }

          // ------------------------------------------------- win cascade
          Canvas {
            id: cascade
            anchors.fill: parent
            visible: root.game && root.game.won
            z: 800
            renderStrategy: Canvas.Immediate

            property var pending: []

            function clear() {
              if (!cascade.available) return
              var ctx = cascade.getContext("2d")
              ctx.clearRect(0, 0, cascade.width, cascade.height)
              cascade.markDirty(Qt.rect(0, 0, cascade.width, cascade.height))
            }

            function paintCard(url, x, y) {
              if (!cascade.isImageLoaded(url)) {
                if (!cascade.isImageLoading(url)) cascade.loadImage(url)
                return
              }
              cascade.pending = cascade.pending.concat([{ url: url, x: x, y: y }])
              cascade.markDirty(Qt.rect(x - 2, y - 2, root.cardW + 4, root.cardH + 4))
            }

            onPaint: {
              var jobs = cascade.pending
              if (jobs.length === 0) return
              cascade.pending = []
              var ctx = cascade.getContext("2d")
              // forEach, not a for loop: qmllint 6.12 silently drops most of
              // this file from analysis when this handler contains a loop.
              jobs.forEach(function(j) { ctx.drawImage(j.url, j.x, j.y, root.cardW, root.cardH) })
            }
          }

          // ---------------------------------------------------- win banner
          Rectangle {
            visible: root.game && root.game.won
            z: 900
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.topMargin: root.cardH * 0.35
            width: winCol.implicitWidth + Style.spacing.huge * 2
            height: winCol.implicitHeight + Style.spacing.xl * 2
            radius: Math.max(2, root.cornerRadius)
            color: Qt.rgba(root.background.r, root.background.g, root.background.b, 0.92)
            border.width: 1
            border.color: root.accent

            Column {
              id: winCol
              anchors.centerIn: parent
              spacing: Style.spacing.sm

              Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "Congratulations, you win!"
                color: root.accent
                font.family: root.fontFamily
                font.pixelSize: Style.font.heading
                font.bold: true
              }
              Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "Final score: " + (root.game ? SP.score(root.game) : 0)
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.body
              }
              Button {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "New Game"
                bordered: true
                fontFamily: root.fontFamily
                onClicked: root.newGame()
              }
            }
          }

          // ------------------------------------------- no more moves popup
          Rectangle {
            visible: root.stuckOpen
            z: 920
            anchors.centerIn: parent
            width: Math.max(Style.space(300), stuckCol.implicitWidth + Style.spacing.huge * 2)
            height: stuckCol.implicitHeight + Style.spacing.xl * 2
            radius: Math.max(2, root.cornerRadius)
            color: Qt.rgba(root.background.r, root.background.g, root.background.b, 0.95)
            border.width: 1
            border.color: root.urgent

            Column {
              id: stuckCol
              anchors.centerIn: parent
              spacing: Style.spacing.md

              Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "No more legal moves"
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.heading
                font.bold: true
              }

              Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Style.spacing.sm

                Button {
                  text: "End Game"
                  bordered: true
                  fontFamily: root.fontFamily
                  onClicked: root.endGameFromStuck()
                }
                Button {
                  text: "Return"
                  bordered: true
                  fontFamily: root.fontFamily
                  enabled: root.game && root.game.hist && root.game.hist.length > 0
                  opacity: enabled ? 1 : 0.4
                  onClicked: root.undoMove()
                }
              }
            }
          }

          // ------------------------------------ confirm difficulty overlay
          Rectangle {
            visible: root.confirmDiffOpen
            z: 940
            anchors.centerIn: parent
            width: Math.max(Style.space(320), confirmDiffCol.implicitWidth + Style.spacing.huge * 2)
            height: confirmDiffCol.implicitHeight + Style.spacing.xl * 2
            radius: Math.max(2, root.cornerRadius)
            color: Qt.rgba(root.background.r, root.background.g, root.background.b, 0.96)
            border.width: 1
            border.color: root.accent

            Column {
              id: confirmDiffCol
              anchors.centerIn: parent
              spacing: Style.spacing.md

              Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "Start a new " + root.diffLabel(root.pendingDiff) + " game?"
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.heading
                font.bold: true
              }
              Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "The current game will count as a loss."
                color: root.foreground
                opacity: 0.75
                font.family: root.fontFamily
                font.pixelSize: Style.font.body
              }
              Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Style.spacing.sm

                Button {
                  text: "New Game"
                  bordered: true
                  fontFamily: root.fontFamily
                  onClicked: root.confirmDifficultyChange()
                }
                Button {
                  text: "Cancel"
                  bordered: true
                  fontFamily: root.fontFamily
                  onClicked: {
                    root.confirmDiffOpen = false
                    keyCatcher.forceActiveFocus()
                  }
                }
              }
            }
          }

          // ---------------------------------------------- statistics overlay
          Rectangle {
            visible: root.statsOpen
            z: 950
            anchors.centerIn: parent
            width: Math.max(Style.space(340), statsCol.implicitWidth + Style.spacing.huge * 2)
            height: statsCol.implicitHeight + Style.spacing.xl * 2
            radius: Math.max(2, root.cornerRadius)
            color: Qt.rgba(root.background.r, root.background.g, root.background.b, 0.96)
            border.width: 1
            border.color: root.accent

            Column {
              id: statsCol
              anchors.centerIn: parent
              spacing: Style.spacing.md

              Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "Statistics"
                color: root.accent
                font.family: root.fontFamily
                font.pixelSize: Style.font.heading
                font.bold: true
              }

              Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Style.spacing.xs

                Button {
                  text: "1 Suit"
                  bordered: true
                  selected: root.statsDiff === 1
                  fontFamily: root.fontFamily
                  onClicked: { root.statsDiff = 1; root.confirmClear = false }
                }
                Button {
                  text: "2 Suits"
                  bordered: true
                  selected: root.statsDiff === 2
                  fontFamily: root.fontFamily
                  onClicked: { root.statsDiff = 2; root.confirmClear = false }
                }
                Button {
                  text: "4 Suits"
                  bordered: true
                  selected: root.statsDiff === 4
                  fontFamily: root.fontFamily
                  onClicked: { root.statsDiff = 4; root.confirmClear = false }
                }
              }

              Grid {
                readonly property var st: root.currentStats()
                columns: 2
                columnSpacing: Style.spacing.huge
                rowSpacing: Style.spacing.xs
                anchors.horizontalCenter: parent.horizontalCenter

                Text { text: "Games played"; color: root.foreground; opacity: 0.75; font.family: root.fontFamily; font.pixelSize: Style.font.body }
                Text { text: String(SP.played(parent.st)); color: root.foreground; font.family: root.fontFamily; font.pixelSize: Style.font.body; font.bold: true }

                Text { text: "Games won"; color: root.foreground; opacity: 0.75; font.family: root.fontFamily; font.pixelSize: Style.font.body }
                Text { text: String(parent.st.won); color: root.foreground; font.family: root.fontFamily; font.pixelSize: Style.font.body; font.bold: true }

                Text { text: "Games lost"; color: root.foreground; opacity: 0.75; font.family: root.fontFamily; font.pixelSize: Style.font.body }
                Text { text: String(parent.st.lost); color: root.foreground; font.family: root.fontFamily; font.pixelSize: Style.font.body; font.bold: true }

                Text { text: "Win percentage"; color: root.foreground; opacity: 0.75; font.family: root.fontFamily; font.pixelSize: Style.font.body }
                Text { text: SP.winPercent(parent.st) + "%"; color: root.foreground; font.family: root.fontFamily; font.pixelSize: Style.font.body; font.bold: true }

                Text { text: "Current streak"; color: root.foreground; opacity: 0.75; font.family: root.fontFamily; font.pixelSize: Style.font.body }
                Text { text: root.streakText(parent.st); color: root.foreground; font.family: root.fontFamily; font.pixelSize: Style.font.body; font.bold: true }

                Text { text: "Longest winning streak"; color: root.foreground; opacity: 0.75; font.family: root.fontFamily; font.pixelSize: Style.font.body }
                Text { text: String(parent.st.bestWin); color: root.foreground; font.family: root.fontFamily; font.pixelSize: Style.font.body; font.bold: true }

                Text { text: "Longest losing streak"; color: root.foreground; opacity: 0.75; font.family: root.fontFamily; font.pixelSize: Style.font.body }
                Text { text: String(parent.st.bestLoss); color: root.foreground; font.family: root.fontFamily; font.pixelSize: Style.font.body; font.bold: true }

                Text { text: "Highest winning score"; color: root.foreground; opacity: 0.75; font.family: root.fontFamily; font.pixelSize: Style.font.body }
                Text { text: parent.st.won > 0 ? String(parent.st.best) : "—"; color: root.foreground; font.family: root.fontFamily; font.pixelSize: Style.font.body; font.bold: true }
              }

              Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Style.spacing.sm

                Button {
                  visible: !root.confirmClear
                  text: "Clear"
                  bordered: true
                  fontFamily: root.fontFamily
                  onClicked: root.confirmClear = true
                }
                Button {
                  visible: root.confirmClear
                  text: "Confirm Clear"
                  bordered: true
                  fontFamily: root.fontFamily
                  onClicked: {
                    var next = SP.cleanAllStats(root.allStats)
                    next[String(root.statsDiff)] = SP.emptyStats()
                    root.allStats = next
                    root.confirmClear = false
                    root.save()
                  }
                }
                Button {
                  visible: root.confirmClear
                  text: "Cancel"
                  bordered: true
                  fontFamily: root.fontFamily
                  onClicked: root.confirmClear = false
                }
                Button {
                  text: "Close"
                  bordered: true
                  fontFamily: root.fontFamily
                  onClicked: {
                    root.statsOpen = false
                    root.confirmClear = false
                    keyCatcher.forceActiveFocus()
                  }
                }
              }
            }
          }
        }
      }
    }
  }
}
