import QtQuick
import QtQuick.Controls
import Quickshell.Hyprland
import "../../common"
import "../../services"

Column {
    id: search
    signal dismissed()
    spacing: 6
    property bool searching: false
    onQueryChanged: results.currentIndex = 0
    readonly property string query: field.text.trim().toLowerCase()
    readonly property var matches: searching ? HyprlandData.windowList.filter(win =>
        win.mapped && win.address && (win.title + " " + win.class).toLowerCase().includes(query)) : []

    function start() {
        searching = true;
        field.forceActiveFocus();
    }

    function reset() {
        searching = false;
        field.clear();
        dismissed();
    }

    function selectWindow(win) {
        if (!win) return;
        GlobalStates.overviewOpen = false;
        Hyprland.dispatch(`hl.dsp.focus({ window = 'address:${win.address}' })`);
    }

    TextField {
        id: field
        width: parent.width
        height: 44
        leftPadding: 18
        rightPadding: 18
        placeholderText: search.searching ? "Название окна или приложения" : "Поиск окон     ·     Ctrl+F    /"
        placeholderTextColor: Appearance.colors.colOnLayer1
        color: Appearance.colors.colOnLayer0
        font.pixelSize: 16
        background: Rectangle {
            radius: 16
            color: Appearance.colors.colLayer0
            border.color: field.activeFocus ? Appearance.colors.colPrimary : Appearance.colors.colLayer0Border
        }
        onActiveFocusChanged: if (activeFocus) search.searching = true
        Keys.priority: Keys.BeforeItem
        Keys.onEscapePressed: search.reset()
        Keys.onDownPressed: results.incrementCurrentIndex()
        Keys.onUpPressed: results.decrementCurrentIndex()
        onAccepted: search.selectWindow(search.matches[results.currentIndex])
    }

    Rectangle {
        visible: search.searching
        width: parent.width
        height: 12 + Math.max(1, Math.min(6, results.count)) * 44
        color: Appearance.colors.colLayer0
        radius: 16
        Text {
            visible: !results.count
            anchors.centerIn: parent
            text: "Окна не найдены"
            color: Appearance.colors.colOnLayer1
        }
        ListView {
            id: results
            anchors.fill: parent
            anchors.margins: 6
            clip: true
            model: search.matches
            keyNavigationWraps: true
            delegate: Rectangle {
                required property var modelData
                id: resultRow
                width: ListView.view.width
                height: 44
                radius: 12
                color: ListView.isCurrentItem ? Appearance.colors.colSecondaryContainer
                    : pointer.containsMouse ? Appearance.colors.colLayer1Hover : "transparent"
                Text {
                    anchors.fill: parent
                    anchors.margins: 12
                    verticalAlignment: Text.AlignVCenter
                    textFormat: Text.PlainText
                    elide: Text.ElideRight
                    font.pixelSize: 15
                    color: resultRow.ListView.isCurrentItem ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer0
                    text: resultRow.modelData.workspace.name + "   ·   " + resultRow.modelData.class + "   —   " + resultRow.modelData.title
                }
                MouseArea {
                    id: pointer
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: search.selectWindow(resultRow.modelData)
                }
            }
        }
    }
}
