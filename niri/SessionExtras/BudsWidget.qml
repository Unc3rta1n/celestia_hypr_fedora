pragma ComponentBehavior: Bound

import QtQuick
import qs.Modules.Plugins
import qs.Services

PluginComponent {
    id: root
    readonly property var daemon: PluginService.pluginDaemonInstances.sessionExtras
    readonly property bool showStatus: !!daemon?.address || !!daemon?.recorderOpen

    function level(key) {
        const value = daemon?.levels?.[key];
        return Number.isInteger(value) && value >= 0 && value <= 100 ? value + "%" : "—";
    }

    pillIcon: daemon?.recorderOpen ? "videocam" : "earbuds"
    pillActive: !!daemon?.recorderOpen
    pillText: daemon?.address ? "L " + level("left") + "  R " + level("right") + "  C " + level("case") : ""
    onShowStatusChanged: setVisibilityOverride(showStatus)
    Component.onCompleted: setVisibilityOverride(showStatus)
}
