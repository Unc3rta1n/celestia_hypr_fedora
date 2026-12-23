pragma ComponentBehavior: Bound

import QtQuick
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Services
import qs.Modules.Plugins

PluginComponent {
    id: root

    // Share one Bluetooth profile across all bars and outputs.
    readonly property string address: BluetoothService.devices?.values.find(device =>
        device.connected && device.name === "CMF Buds Pro 2")?.address ?? ""
    property var levels: ({})

    // systemd owns the directory for the lifetime of the capture unit.
    readonly property bool recorderOpen: {
        for (let i = 0; i < runtimeFolders.count; ++i) {
            if (runtimeFolders.get(i, "fileName") === "niri-capture")
                return true;
        }
        return false;
    }
    FolderListModel {
        id: runtimeFolders
        folder: "file://" + Quickshell.env("XDG_RUNTIME_DIR")
        showFiles: false
        showDirs: true
        nameFilters: ["niri-capture"]
    }

    function telegramMirror(info) {
        return info.appName === "KDE Connect" && info.summary === "Telegram"
            && ToplevelManager.toplevels.values.some(window => window.appId === "org.telegram.desktop");
    }

    Component.onCompleted: {
        if (!NotificationInterceptorService.register(pluginId, "telegramMirror", 0,
                telegramMirror, () => ({ policy: { drop: true } }),
                "Telegram via KDE Connect", "Skip mirrored alerts while Telegram Desktop is open."))
            console.warn("Could not register Telegram notification filter");
    }

    // Replacing the device destroys the old reader before opening a new one.
    Repeater {
        model: root.address ? [root.address] : []
        delegate: Item {
            id: buds
            required property string modelData
            Process {
                id: reader
                command: ["/usr/bin/python3", Quickshell.env("HOME") + "/.config/hypr/scripts/cmf-battery.py",
                          "--watch", buds.modelData]
                running: true
                stdout: SplitParser {
                    onRead: data => {
                        if (buds.modelData !== root.address)
                            return;
                        try {
                            root.levels = JSON.parse(data) ?? {};
                        } catch (error) {
                            root.levels = {};
                            console.warn("Invalid CMF battery data", error);
                        }
                    }
                }
                onExited: (code, status) => {
                    if (buds.modelData === root.address) {
                        root.levels = {};
                        retry.restart();
                    }
                }
            }
            Timer {
                id: retry
                interval: 60000
                onTriggered: reader.running = true
            }
        }
    }
    onAddressChanged: levels = ({})
}
