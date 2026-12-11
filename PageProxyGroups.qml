import QtQuick
import QtQuick.Layouts
import qs.config
import qs.services
import qs.widgets
import "."
import "Fmt.js" as Fmt

Column {
    id: root
    width: parent ? parent.width : Skin.px(540)
    spacing: Skin.spacing

    function memberLabel(name) {
        var delay = Vpn.proxyDelays["proxy:" + name];
        if (delay === undefined)
            return name;
        return name + " · " + (delay < 0 ? I18n.t("нет ответа", "no response") : Fmt.ping(delay));
    }

    PxText {
        width: parent.width
        wrapMode: Text.Wrap
        visible: Vpn.proxyGroups.length === 0
        text: !Vpn.mihomoPath
            ? I18n.t("Для групп прокси установи Mihomo или Koala Clash.", "Install Mihomo or Koala Clash to use proxy groups.")
            : Vpn.mihomoSession && Vpn.status === "on"
                ? I18n.t("Загружаю группы из Mihomo…", "Loading groups from Mihomo…")
                : I18n.t("Подключи профиль Clash, чтобы выбрать маршрут для каждой группы.", "Connect the Clash profile to choose a route for each group.")
    }

    PxText {
        width: parent.width
        wrapMode: Text.Wrap
        visible: Vpn.groupError !== ""
        color: Skin.danger
        text: Vpn.groupError
    }

    Repeater {
        model: Vpn.proxyGroups
        delegate: SkinCard {
            id: card
            required property var modelData
            width: root.width
            readonly property bool selectable: ["Selector", "URLTest", "Fallback"].includes(modelData.type)

            Column {
                width: parent.width
                spacing: Skin.px(8)

                RowLayout {
                    width: parent.width
                    PxText {
                        Layout.fillWidth: true
                        text: card.modelData.name
                        elide: Text.ElideRight
                        kind: "title"
                    }
                    PxText {
                        dim: true
                        text: card.modelData.type
                    }
                }

                PxCombo {
                    width: parent.width
                    visible: card.selectable
                    enabled: Vpn.status === "on" && !Vpn.changingGroup
                    model: card.modelData.all.map(name => ({ label: root.memberLabel(name), value: name }))
                    currentValue: card.modelData.now
                    placeholder: I18n.t("Выбрать маршрут", "Choose route")
                    onActivated: value => Vpn.selectGroupMember(card.modelData.name, value)
                }

                PxText {
                    width: parent.width
                    wrapMode: Text.Wrap
                    visible: !card.selectable
                    text: root.memberLabel(card.modelData.now || card.modelData.name)
                }

                PxCombo {
                    width: parent.width
                    enabled: Vpn.status === "on" && !Vpn.pingingProxy
                    model: (card.modelData.all.length ? card.modelData.all : [card.modelData.name])
                        .map(name => ({ label: root.memberLabel(name), value: name }))
                    placeholder: Vpn.pingingProxy
                        ? I18n.t("Измеряю задержку…", "Measuring latency…")
                        : I18n.t("Проверить задержку сервера…", "Check server latency…")
                    onActivated: value => Vpn.pingProxy(value)
                }
            }
        }
    }
}
