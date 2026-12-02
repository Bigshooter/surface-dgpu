import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Ui

// Surface Book 1 discrete GPU (GeForce 940M in the keyboard base) on/off.
// The firmware leaves the dGPU powered down, so bin/surface-dgpu flips it via
// the ACPI method on \_SB.PCI0.RP05 and rescans the PCI bus.
BarWidget {
  id: root
  moduleName: "local.surface-dgpu"

  // on | off | detached | unknown
  property string state: "unknown"
  property bool busy: false
  property string lastError: ""

  readonly property bool powered: state === "on"
  readonly property bool available: state !== "detached"
  // Nerd Font: nf-fa-microchip.
  readonly property string glyph: "\uf2db"

  function refresh() {
    if (!stateProc.running) stateProc.running = true
  }

  function toggle() {
    if (busy || !available) return
    busy = true
    lastError = ""
    if (!toggleProc.running) toggleProc.running = true
  }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  Process {
    id: stateProc
    command: ["/usr/local/bin/surface-dgpu", "status"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var s = String(text || "").trim()
        root.state = (s === "on" || s === "off" || s === "detached") ? s : "unknown"
      }
    }
  }

  Process {
    id: toggleProc
    command: ["/usr/bin/sudo", "-n", "/usr/local/bin/surface-dgpu", "toggle"]
    stdout: StdioCollector { id: out; waitForEnd: true }
    stderr: StdioCollector { id: err; waitForEnd: true }
    onExited: function(code) {
      root.busy = false
      if (code !== 0) {
        var msg = String(err.text || out.text || ("exit " + code)).trim()
        root.lastError = msg
        console.warn("surface-dgpu: toggle failed:", msg)
      }
      root.refresh()
    }
  }

  Timer {
    interval: 3000
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: root.refresh()
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.glyph
    active: root.powered
    useActiveColor: false
    dimmed: !root.powered
    interactive: root.available && !root.busy
    tooltipText: {
      if (root.state === "detached") return "Discrete GPU unavailable (base detached)"
      if (root.state === "unknown") return "Discrete GPU state unknown"
      if (root.busy) return root.powered ? "Powering GPU off..." : "Powering GPU on..."
      if (root.lastError !== "") return "GPU " + root.state + " - last error: " + root.lastError
      return root.powered ? "GPU on - click to power off" : "GPU off - click to power on"
    }
    onPressed: function(b) {
      if (b === Qt.LeftButton) root.toggle()
      else root.refresh()
    }
  }
}
