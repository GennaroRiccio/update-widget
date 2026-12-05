import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Ui

Panel {
  id: root

  moduleName: "gennaro.updater"
  ipcTarget: "gennaro.updater"
  manageIpc: false

  // ------------------------------------------------------------------
  // data
  // ------------------------------------------------------------------
  property string pluginVersion: "1.4.2"  // fallback default

  // Read version from manifest.json at startup (runtime dynamic resolve)
  // The manifest lives alongside this QML in the plugin directory
  function loadPluginVersion() {
    var manifestUrl = Qt.resolvedUrl("manifest.json");
    var manifestPath = manifestUrl.toString().replace("file://", "");
    // Use XMLHttpRequest to read the manifest file
    var req = new XMLHttpRequest()
    req.open("GET", "file://" + manifestPath, false)  // synchronous
    req.send()
    if (req.status >= 200 && req.status < 300) {
      try {
        var m = JSON.parse(req.responseText)
        if (m && m.version) return m.version
      } catch (e) {
        // keep fallback
      }
    }
    return "1.4.2"
  }

  Timer {
    interval: 1  // fire once immediately
    running: true
    repeat: false
    triggeredOnStart: true
    onTriggered: {
      pluginVersion = loadPluginVersion()
      this.stop()
    }
  }
  property var omarchyUpdates: []
  property var repoUpdates: []
  property var aurUpdates: []
  property var allApps: []
  property bool scanning: false
  property string lastScan: ""
  property int repoSizeMB: 0

  // selectives
  property bool updateOmarchy: true
  property bool updateRepo: true
  property bool updateAur: true

  // pagination
  property int pageSize: 15
  property int omarchyPage: 0
  property int repoPage: 0
  property int aurPage: 0
  readonly property int omarchyPages: Math.ceil(omarchyUpdates.length / pageSize)
  readonly property int repoPages: Math.ceil(repoUpdates.length / pageSize)
  readonly property int aurPages: Math.ceil(aurUpdates.length / pageSize)
  readonly property var omarchyPagedUpdates: omarchyUpdates.slice(omarchyPage * pageSize, (omarchyPage + 1) * pageSize)
  readonly property var repoPagedUpdates: repoUpdates.slice(repoPage * pageSize, (repoPage + 1) * pageSize)
  readonly property var aurPagedUpdates: aurUpdates.slice(aurPage * pageSize, (aurPage + 1) * pageSize)

  // search state
  property string searchQuery: ""
  property int resultIndex: 0
  readonly property int searchMaxRows: 50
  readonly property var searchMatches: {
    var q = searchQuery.trim().toLowerCase()
    if (q === "") return []
    return allApps.filter(function(a) { return String(a.name).toLowerCase().indexOf(q) !== -1 })
  }
  readonly property var searchResults: searchMatches.slice(0, searchMaxRows)
  readonly property bool showResults: searchQuery.trim() !== "" && searchResults.length > 0

  readonly property int totalPending: omarchyUpdates.length + repoUpdates.length + aurUpdates.length
  readonly property bool hasUpdates: totalPending > 0
  readonly property bool showOmarchy: omarchyUpdates.length > 0
  readonly property bool showRepo: repoUpdates.length > 0
  readonly property bool showAur: aurUpdates.length > 0

  readonly property string updateCmd: {
    var parts = []
    if (updateOmarchy && showOmarchy) parts.push("omarchy")
    if (updateRepo && showRepo) parts.push("repo")
    if (updateAur && showAur) parts.push("aur")
    return parts.length > 0 ? parts.join("+") : "none"
  }

  readonly property color foreground: bar ? bar.barForeground : Color.foreground
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family
  readonly property color urgent: bar ? bar.urgent : Color.urgent
  readonly property color dim: Qt.darker(foreground, 1.6)
  readonly property color urgentSoft: Util.alpha(urgent, 0.14)

  readonly property string scriptPath: decodeURIComponent(Qt.resolvedUrl("collect-updates.sh").toString().replace("file://", ""))

  // ------------------------------------------------------------------
  // cursor model
  // ------------------------------------------------------------------
  property string focusSection: "header"
  property int headerIndex: 0
  property int omarchyIndex: 0
  property int repoIndex: 0
  property int aurIndex: 0
  property int footerIndex: 0
  property bool cursorActive: false

  readonly property var sectionOrder: ["headerTop", "search", "results", "omarchy", "repo", "aur", "headerBottom"]

  function sectionVisible(section) {
    if (section === "headerTop" || section === "search" || section === "headerBottom") return true
    if (section === "results") return showResults
    if (section === "omarchy") return showOmarchy
    if (section === "repo") return showRepo
    if (section === "aur") return showAur
    return false
  }

  function sectionCount(section) {
    if (section === "headerTop" || section === "search" || section === "headerBottom") return 1
    if (section === "results") return searchResults.length
    if (section === "omarchy") return omarchyPagedUpdates.length
    if (section === "repo") return repoPagedUpdates.length
    if (section === "aur") return aurPagedUpdates.length
    return 0
  }

  function indexFor(section) {
    if (section === "headerTop" || section === "search" || section === "headerBottom") return 0
    if (section === "results") return resultIndex
    if (section === "omarchy") return omarchyIndex
    if (section === "repo") return repoIndex
    if (section === "aur") return aurIndex
    return 0
  }

  function setIndexFor(section, i) {
    if (section === "omarchy") omarchyIndex = i
    else if (section === "repo") repoIndex = i
    else if (section === "aur") aurIndex = i
    else if (section === "results") resultIndex = i
  }

  function nextVisibleSection(from, dir) {
    var i = sectionOrder.indexOf(from)
    for (var step = 1; step <= sectionOrder.length; step++) {
      var j = (i + dir * step + sectionOrder.length) % sectionOrder.length
      if (sectionVisible(sectionOrder[j])) return sectionOrder[j]
    }
    return from
  }

  function ensureCursor() {
    if (sectionOrder.indexOf(focusSection) === -1) focusSection = "headerTop"
    if (!sectionVisible(focusSection)) focusSection = nextVisibleSection(focusSection, 1)
    omarchyIndex = Math.max(0, Math.min(omarchyIndex, Math.max(0, omarchyPagedUpdates.length - 1)))
    repoIndex = Math.max(0, Math.min(repoIndex, Math.max(0, repoPagedUpdates.length - 1)))
    aurIndex = Math.max(0, Math.min(aurIndex, Math.max(0, aurPagedUpdates.length - 1)))
    resultIndex = Math.max(0, Math.min(resultIndex, Math.max(0, searchResults.length - 1)))
  }

  function moveCursor(dx, dy) {
    if (!cursorActive) {
      cursorActive = true
      ensureCursor()
      return
    }
    var count = sectionCount(focusSection)
    var idx = indexFor(focusSection)
    if (dy !== 0) {
      var next = idx + dy
      if (next >= 0 && next < count) {
        setIndexFor(focusSection, next)
      } else if (dy > 0) {
        var s = nextVisibleSection(focusSection, 1)
        if (s !== focusSection) {
          focusSection = s
          setIndexFor(s, 0)
        }
      } else {
        var s2 = nextVisibleSection(focusSection, -1)
        if (s2 !== focusSection) {
          focusSection = s2
          setIndexFor(s2, sectionCount(s2) - 1)
        }
      }
    }
    scrollCursorIntoView()
  }

  function activateCursor() {
    if (focusSection === "search") {
      searchField.forceActiveFocus()
    }
  }

  function scrollItemIntoView(item) {
    if (!item) return
    var top = item.mapToItem(flick.contentItem, 0, 0).y
    var bottom = top + item.height
    var visibleTop = flick.contentY + Style.space(4)
    var visibleBottom = flick.contentY + flick.height - Style.space(4)
    if (top < visibleTop) {
      flick.contentY = Math.max(0, top - Style.space(4))
    } else if (bottom > visibleBottom) {
      flick.contentY = Math.max(0, bottom - flick.height + Style.space(4))
    }
  }

  function rowItemAt(column, idx) {
    var seen = -1
    for (var i = 0; i < column.children.length; i++) {
      var child = column.children[i]
      if (child && child.sectionName !== undefined) {
        seen++
        if (seen === idx) return child
      }
    }
    return null
  }

  function scrollCursorIntoView() {
    var column = null
    var idx = -1
    if (focusSection === "omarchy") {
      column = omarchyRows
      idx = omarchyIndex
    } else if (focusSection === "repo") {
      column = repoRows
      idx = repoIndex
    } else if (focusSection === "aur") {
      column = aurRows
      idx = aurIndex
    } else if (focusSection === "results") {
      column = resultRows
      idx = resultIndex
    }
    if (column && idx >= 0) {
      scrollItemIntoView(rowItemAt(column, idx))
    }
  }

  // ------------------------------------------------------------------
  // actions
  // ------------------------------------------------------------------
  function refresh() {
    if (scanning) return
    scanning = true
    scanProc.running = true
  }

  function applyScan(raw) {
    var data = {}
    try {
      data = JSON.parse(raw || "{}")
    } catch (e) {
      console.warn("updater: invalid scan output:", e)
    }
    omarchyUpdates = data.omarchy || []
    repoUpdates = data.repo || []
    aurUpdates = data.aur || []
    allApps = data.apps || []
    repoSizeMB = data.repoSizeMB || 0
    lastScan = Qt.formatDateTime(new Date(), "HH:mm")
    omarchyPage = 0
    repoPage = 0
    aurPage = 0
    ensureCursor()
    // Show desktop notification
    notifyUpdates()
  }

  function notifyUpdates() {
    if (!hasUpdates) return
    // Use Process to call notify-send with urgency and icon
    var title = "Updates Available"
    var body = totalPending + " update" + (totalPending === 1 ? "" : "s") + " pending"
    if (repoSizeMB > 0) body += " (" + repoSizeMB + " MB)"

    var proc = new Process()
    proc.command = ["notify-send", "-u", "critical", "-i", "system-software-update", title, body]
    proc.running = true
  }

  function runUpdate() {
    if (bar) {
      var parts = []
      if (updateOmarchy && showOmarchy) parts.push("omarchy")
      if (updateRepo && showRepo) parts.push("repo")
      if (updateAur && showAur) parts.push("aur")
      var cmd = "omarchy-launch-floating-terminal-with-presentation omarchy-update"
      if (parts.length > 0 && parts.length < 3) {
        cmd += " --only " + parts.join(",")
      }
      bar.run(cmd)
    }
    close()
  }

  // ------------------------------------------------------------------
  // process
  // ------------------------------------------------------------------
  Process {
    id: scanProc
    command: ["bash", root.scriptPath]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.applyScan(text)
    }
    stderr: StdioCollector {
      waitForEnd: true
    }
    onExited: root.scanning = false
  }

  Timer {
    interval: Math.max(60, root.setting("refreshIntervalSec", 900)) * 1000
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: root.refresh()
  }

  onOpenedChanged: {
    if (opened) {
      cursorActive = false
      focusSection = "headerTop"
      omarchyIndex = 0
      repoIndex = 0
      aurIndex = 0
      resultIndex = 0
      searchQuery = ""
      omarchyPage = 0
      repoPage = 0
      aurPage = 0
      flick.contentY = 0
      refresh()
    }
  }

  // ------------------------------------------------------------------
  // ipc
  // ------------------------------------------------------------------
  IpcHandler {
    id: ipc
    target: "gennaro.updater"

    function open() { root.open() }
    function close() { root.close() }
    function show() { root.open() }
    function hide() { root.close() }
    function toggle() { root.toggle() }
    function refresh() { root.refresh() }
    function update() { root.runUpdate() }
    function query(): string {
      return JSON.stringify({
        pending: root.totalPending,
        scanning: root.scanning,
        omarchy: root.omarchyUpdates,
        repo: root.repoUpdates,
        aur: root.aurUpdates,
        apps: root.allApps.length,
        lastScan: root.lastScan,
        repoSizeMB: root.repoSizeMB,
        updateCmd: root.updateCmd
      })
    }
  }

  // ------------------------------------------------------------------
  // bar button
  // ------------------------------------------------------------------
  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    iconComponent: Component {
      Item {
        readonly property real size: Math.min(width, height)
        Text {
          anchors.centerIn: parent
          text: "\uf021"
          font.family: root.fontFamily
          font.pixelSize: Math.min(Style.font.icon, size * 0.7)
          color: root.hasUpdates ? root.foreground : root.dim
        }
        BorderSurface {
          visible: root.hasUpdates
          width: Math.max(Style.space(10), size * 0.52)
          height: width
          radius: width / 2
          color: root.urgent
          borderSpec: Border.flat(Color.popups.background, 1)
          anchors.right: parent.right
          anchors.bottom: parent.bottom
          Text {
            anchors.centerIn: parent
            text: root.totalPending > 99 ? "99+" : String(root.totalPending)
            color: Color.background
            font.family: root.fontFamily
            font.pixelSize: Math.max(6, parent.height * 0.6)
            font.bold: true
          }
        }
      }
    }
    tooltipText: {
      if (root.scanning) return "Updater v" + root.pluginVersion + " — checking…"
      if (root.hasUpdates) return "🔄 " + root.totalPending + " update" + (root.totalPending === 1 ? "" : "s") + " pending — click 'Update now' · v" + root.pluginVersion
      return "Updater v" + root.pluginVersion + " — up to date"
    }
    onPressed: function(b) {
      if (b === Qt.RightButton || b === Qt.MiddleButton) root.refresh()
      else root.toggle()
    }
  }

  // ------------------------------------------------------------------
  // popup
  // ------------------------------------------------------------------
  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(400))
    contentHeight: panel.fittedContentHeight(column.implicitHeight, Style.space(600))

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      onMoveRequested: function(dx, dy) {
        root.moveCursor(dx, dy)
      }
      onActivateRequested: if (root.cursorActive) root.activateCursor()
      onCloseRequested: root.close()
      onTabRequested: function(direction) {
        root.switchPanel(direction)
      }
      onTextKey: function(t) {
        if (t === "r" || t === "R") root.refresh()
        else if (t === "u" || t === "U") root.runUpdate()
      }

      Flickable {
        id: flick
        anchors.fill: parent
        contentWidth: width
        contentHeight: column.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        interactive: contentHeight > height
        ScrollBar.vertical: ScrollBar {
          policy: ScrollBar.AsNeeded
        }

        Column {
          id: column
          width: flick.width
          spacing: Style.space(12)

          // -------- TOP ACTION BUTTONS --------
          Item {
            id: headerTop
            width: parent.width
            implicitHeight: topFooterRow.implicitHeight
            RowLayout {
              id: topFooterRow
              anchors.left: parent.left
              anchors.right: parent.right
              spacing: Style.space(8)

              Button {
                id: updateButton
                Layout.fillWidth: true
                iconText: "\uf021"
                text: "Update now"
                fontFamily: root.fontFamily
                foreground: root.foreground
                background: root.hasUpdates ? root.urgentSoft : "transparent"
                bordered: true
                hasCursor: root.cursorActive && root.focusSection === "headerTop"
                onHovered: function(on) {
                  if (on) { root.cursorActive = true; root.focusSection = "headerTop" }
                }
                onClicked: root.runUpdate()
              }

              Button {
                id: refreshButton
                Layout.preferredWidth: Style.space(40)
                iconText: "\uf2f1"
                iconSpinning: root.scanning
                fontFamily: root.fontFamily
                foreground: root.foreground
                hasCursor: false
                onClicked: root.refresh()
              }
            }
          }

          PanelSeparator {
            foreground: root.foreground
          }

          // -------- HERO --------
          PanelHero {
            id: hero
            title: "Updates"
            meta: root.scanning ? "Checking…" : (root.hasUpdates ? root.totalPending + " pending" : "Up to date")
            detail: {
              if (root.scanning) return "Scanning for updates…"
              if (!root.hasUpdates) return root.lastScan ? "Last checked " + root.lastScan : "First check on open"
              var parts = []
              if (root.showOmarchy) parts.push(root.omarchyUpdates.length + " omarchy")
              if (root.showRepo) {
                var repoStr = root.repoUpdates.length + " system"
                if (root.repoSizeMB > 0) repoStr += " (" + root.repoSizeMB + " MB)"
                parts.push(repoStr)
              }
              if (root.showAur) parts.push(root.aurUpdates.length + " aur")
              return parts.join(" · ")
            }
            iconComponent: Component {
              Item {
                width: Style.space(48)
                height: Style.space(48)
                BorderSurface {
                  anchors.fill: parent
                  color: root.hasUpdates ? root.urgentSoft : "transparent"
                  borderSpec: Border.flat(root.hasUpdates ? root.urgent : Util.alpha(root.foreground, 0.35), 1)
                  radius: Style.cornerRadius
                  Text {
                    anchors.centerIn: parent
                    text: "\uf021"
                    color: root.hasUpdates ? root.urgent : root.dim
                    font.family: root.fontFamily
                    font.pixelSize: Style.font.display
                  }
                }
              }
            }
            trailingControl: PanelActionButton {
              id: heroRefresh
              iconText: root.scanning ? "\uf110" : "\uf2f1"
              foreground: root.foreground
              hasCursor: false
              onClicked: root.refresh()
            }
          }

          // -------- SELECTIVE CHECKBOXES --------
          Column {
            width: parent.width
            visible: root.hasUpdates && !root.scanning
            spacing: Style.space(4)
            anchors.leftMargin: Style.space(12)
            anchors.rightMargin: Style.space(12)

            Text {
              text: "Select what to update:"
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
            }

            Row {
              spacing: Style.space(12)
              CheckBox {
                id: omarchyCheck
                checked: root.updateOmarchy
                visible: root.showOmarchy
                onToggled: root.updateOmarchy = checked
              }
              Text {
                visible: root.showOmarchy
                text: "Omarchy"
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.body
              }

              CheckBox {
                id: repoCheck
                checked: root.updateRepo
                visible: root.showRepo
                onToggled: root.updateRepo = checked
              }
              Text {
                visible: root.showRepo
                text: "System"
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.body
              }

              CheckBox {
                id: aurCheck
                checked: root.updateAur
                visible: root.showAur
                onToggled: root.updateAur = checked
              }
              Text {
                visible: root.showAur
                text: "AUR"
                color: root.foreground
                font.family: root.fontFamily
                font.pixelSize: Style.font.body
              }
            }
          }

          // -------- SEARCH --------
          Column {
            width: parent.width
            spacing: Style.space(8)

            TextField {
              id: searchField
              width: parent.width
              foreground: root.foreground
              placeholderText: root.allApps.length > 0
                ? "Search " + root.allApps.length + " installed apps…"
                : "Search installed apps…"
              font.family: root.fontFamily
              font.pixelSize: Style.font.body
              text: root.searchQuery
              onTextChanged: {
                root.searchQuery = text
                root.resultIndex = 0
              }
              Keys.onPressed: function(event) {
                if (event.key === Qt.Key_Down) {
                  if (root.showResults) { root.cursorActive = true; root.focusSection = "results"; root.moveCursor(0, 1) }
                  event.accepted = true
                  return
                }
                if (event.key === Qt.Key_Up && root.focusSection === "results") {
                  root.moveCursor(0, -1)
                  event.accepted = true
                  return
                }
                if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                  event.accepted = true
                  return
                }
                if (event.key === Qt.Key_Escape) {
                  keyCatcher.forceActiveFocus()
                  root.cursorActive = false
                  event.accepted = true
                }
              }
            }

            Text {
              visible: root.searchQuery.trim() !== "" && !root.showResults
              width: parent.width
              text: root.scanning ? "Loading app list…" : "No installed package matches."
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.bodySmall
            }

            Column {
              id: resultRows
              width: parent.width
              spacing: Style.space(2)
              visible: root.showResults

              Repeater {
                model: root.searchResults
                delegate: PkgRow {
                  required property var modelData
                  required property int index
                  width: parent.width
                  pkg: ({ name: modelData.name, old: "", new: modelData.version })
                  rowIndex: index
                  sectionName: "results"
                  foreground: root.foreground
                  fontFamily: root.fontFamily
                }
              }
            }

            Text {
              visible: root.searchMatches.length > root.searchResults.length
              width: parent.width
              text: "+" + (root.searchMatches.length - root.searchResults.length) + " more — refine the query"
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
            }
          }

          // -------- OMARCHY --------
          Column {
            width: parent.width
            visible: root.showOmarchy
            PanelSeparator {
              foreground: root.foreground
            }
            Row {
              width: parent.width
              PanelSectionHeader {
                text: "Omarchy"
              }
              Item { width: 1; height: 1 }
              CountPill {
                anchors.verticalCenter: parent.verticalCenter
                count: root.omarchyUpdates.length
                foreground: root.foreground
              }
            }
            Column {
              id: omarchyRows
              width: parent.width
              Repeater {
                model: root.omarchyPagedUpdates
                delegate: PkgRow {
                  required property var modelData
                  required property int index
                  pkg: modelData
                  rowIndex: index
                  sectionName: "omarchy"
                  foreground: root.foreground
                  fontFamily: root.fontFamily
                }
              }
            }
            Row {
              visible: root.omarchyPages > 1
              width: parent.width
              spacing: Style.space(4)
              anchors.leftMargin: Style.space(12)
              anchors.rightMargin: Style.space(12)
              Button {
                text: "< Prev"
                enabled: root.omarchyPage > 0
                onClicked: root.omarchyPage--
                fontFamily: root.fontFamily
              }
              Text {
                text: (root.omarchyPage + 1) + " / " + root.omarchyPages
                color: root.dim
                font.pixelSize: Style.font.caption
                font.family: root.fontFamily
              }
              Button {
                text: "Next >"
                enabled: root.omarchyPage < root.omarchyPages - 1
                onClicked: root.omarchyPage++
                fontFamily: root.fontFamily
              }
            }
          }

          // -------- SYSTEM --------
          Column {
            width: parent.width
            visible: root.showRepo
            PanelSeparator {
              foreground: root.foreground
            }
            Row {
              width: parent.width
              PanelSectionHeader {
                text: "System"
              }
              Item { width: 1; height: 1 }
              CountPill {
                anchors.verticalCenter: parent.verticalCenter
                count: root.repoUpdates.length
                foreground: root.foreground
              }
            }
            Column {
              id: repoRows
              width: parent.width
              Repeater {
                model: root.repoPagedUpdates
                delegate: PkgRow {
                  required property var modelData
                  required property int index
                  pkg: modelData
                  rowIndex: index
                  sectionName: "repo"
                  foreground: root.foreground
                  fontFamily: root.fontFamily
                }
              }
            }
            Row {
              visible: root.repoPages > 1
              width: parent.width
              spacing: Style.space(4)
              anchors.leftMargin: Style.space(12)
              anchors.rightMargin: Style.space(12)
              Button {
                text: "< Prev"
                enabled: root.repoPage > 0
                onClicked: root.repoPage--
                fontFamily: root.fontFamily
              }
              Text {
                text: (root.repoPage + 1) + " / " + root.repoPages
                color: root.dim
                font.pixelSize: Style.font.caption
                font.family: root.fontFamily
              }
              Button {
                text: "Next >"
                enabled: root.repoPage < root.repoPages - 1
                onClicked: root.repoPage++
                fontFamily: root.fontFamily
              }
            }
          }

          // -------- AUR --------
          Column {
            id: aurSection
            width: parent.width
            visible: root.showAur
            PanelSeparator {
              foreground: root.foreground
            }
            Row {
              width: parent.width
              PanelSectionHeader {
                text: "AUR"
              }
              Item { width: 1; height: 1 }
              CountPill {
                anchors.verticalCenter: parent.verticalCenter
                count: root.aurUpdates.length
                foreground: root.foreground
              }
            }
            Column {
              id: aurRows
              width: parent.width
              Repeater {
                model: root.aurPagedUpdates
                delegate: PkgRow {
                  required property var modelData
                  required property int index
                  pkg: modelData
                  rowIndex: index
                  sectionName: "aur"
                  foreground: root.foreground
                  fontFamily: root.fontFamily
                }
              }
            }
            Row {
              visible: root.aurPages > 1
              width: parent.width
              spacing: Style.space(4)
              anchors.leftMargin: Style.space(12)
              anchors.rightMargin: Style.space(12)
              Button {
                text: "< Prev"
                enabled: root.aurPage > 0
                onClicked: root.aurPage--
                fontFamily: root.fontFamily
              }
              Text {
                text: (root.aurPage + 1) + " / " + root.aurPages
                color: root.dim
                font.pixelSize: Style.font.caption
                font.family: root.fontFamily
              }
              Button {
                text: "Next >"
                enabled: root.aurPage < root.aurPages - 1
                onClicked: root.aurPage++
                fontFamily: root.fontFamily
              }
            }
          }

          Item {
            width: 1
            height: Style.space(2)
          }
        }
      }
    }
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  // ------------------------------------------------------------------
  // sub-components
  // ------------------------------------------------------------------
  component PkgRow: CursorSurface {
    id: row
    required property var pkg
    required property int rowIndex
    required property string sectionName
    required property color foreground
    required property string fontFamily
    width: parent.width

    readonly property string pkgName: typeof row.pkg === "string" ? row.pkg : (row.pkg && row.pkg.name ? row.pkg.name : "")
    readonly property string pkgOld: row.pkg && typeof row.pkg === "object" ? String(row.pkg.old || "") : ""
    readonly property string pkgNew: row.pkg && typeof row.pkg === "object" ? String(row.pkg.new || "") : ""
    readonly property bool rowSelected: root.cursorActive && root.focusSection === sectionName && root.indexFor(sectionName) === rowIndex

    hasCursor: rowSelected
    current: false
    foreground: row.foreground

    implicitHeight: content.implicitHeight + Style.spacing.rowPaddingX

    MouseArea {
      id: rowMouse
      anchors.fill: parent
      hoverEnabled: true
      onContainsMouseChanged: if (containsMouse) {
        root.cursorActive = true
        root.focusSection = sectionName
        root.setIndexFor(sectionName, rowIndex)
        root.scrollCursorIntoView()
      }
    }

    Row {
      id: content
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      anchors.leftMargin: Style.space(12)
      anchors.rightMargin: Style.space(12)
      spacing: Style.space(8)

      Text {
        id: nameText
        text: row.pkgName
        color: row.foreground
        font.family: row.fontFamily
        font.pixelSize: Style.font.body
        elide: Text.ElideRight
        width: Math.max(0, parent.width - versions.implicitWidth - parent.spacing)
      }

      Row {
        id: versions
        spacing: Style.space(4)
        Text {
          text: row.pkgOld
          color: root.dim
          font.family: row.fontFamily
          font.pixelSize: Style.font.bodySmall
        }
        Text {
          visible: row.pkgNew !== ""
          text: "\uf061"
          color: root.dim
          font.family: row.fontFamily
          font.pixelSize: Style.font.bodySmall
        }
        Text {
          visible: row.pkgNew !== ""
          text: row.pkgNew
          color: row.foreground
          font.family: row.fontFamily
          font.pixelSize: Style.font.bodySmall
          font.bold: true
        }
      }
    }
  }

  component CountPill: BorderSurface {
    required property int count
    property color foreground: root.foreground
    implicitWidth: text.implicitWidth + Style.space(10)
    implicitHeight: text.implicitHeight + Style.space(3)
    color: "transparent"
    borderSpec: Border.controlSpec("normal", foreground, Color.accent)
    radius: Math.min(Style.cornerRadius, implicitHeight / 2)
    Text {
      id: text
      anchors.centerIn: parent
      text: String(parent.count)
      color: parent.foreground
      font.family: root.fontFamily
      font.pixelSize: Style.font.caption
      font.bold: true
    }
  }
}
