pragma ComponentBehavior: Bound
import QtQuick
import Grassfield.Ui

// Privacy & Security > Agents (ADR-0094 D-4, docs/specs/act.md): one switch, off by default, for the agent the person runs, what it
// can read, and the line that connects each agent. Grassfield writes nothing in an agent's own settings: the person pastes the line.
SettingsPage {
    id: root

    required property var store

    // The agents whose command was checked, with what each one takes (docs/specs/act.md).
    readonly property var agents: [{name: "Claude Code", line: "claude mcp add --scope user grassfield -- grassfield-mcp"},
        {name: "Codex", line: "codex mcp add grassfield -- grassfield-mcp"}]
    // The line copied last on this page.
    property string copied: ""

    title: qsTr("Agents")
    headingDetail: qsTr("An agent is a program you run, such as Claude Code or Codex, that uses a model to work for you.")

    function copy(line: string): void {
        carrier.text = line;
        carrier.selectAll();
        carrier.copy();
        carrier.text = "";
        root.copied = line;
    }

    // Never shown: a line goes to the clipboard through it.
    TextEdit {
        id: carrier
        visible: false
        textFormat: TextEdit.PlainText
        Accessible.ignored: true
    }

    SettingsGroup {
        footnote: qsTr("What an agent reads goes to whoever runs its model, most often a company. It is never told a network’s name, a window’s title, a file or what is on the screen.")

        SettingsRow {
            title: qsTr("Let Agents Use This Desktop")
            subtitle: qsTr("They read the appearance, the volume, Calm, Night Light, and whether Wi-Fi is on. This desktop asks you before one lists your windows or changes anything.")

            Toggle {
                accessibleName: qsTr("Let Agents Use This Desktop")
                checked: root.store.value("agents.enabled") === true
                onToggled: c => root.store.set("agents.enabled", c)
            }
        }
    }

    SettingsGroup {
        caption: qsTr("Connect an Agent")
        captionDetail: qsTr("Paste the agent’s line in a terminal, once.")
        footnote: qsTr("Another agent can connect too: add the command grassfield-mcp to its MCP servers.")

        Repeater {
            model: root.agents

            SettingsRow {
                id: agent
                required property var modelData
                title: agent.modelData.name
                subtitle: agent.modelData.line

                Button {
                    push: true
                    text: root.copied === agent.modelData.line ? qsTr("Copied") : qsTr("Copy")
                    Accessible.name: root.copied === agent.modelData.line ? qsTr("Copied the line for %1").arg(agent.modelData.name) : qsTr("Copy the line for %1").arg(agent.modelData.name)
                    onClicked: root.copy(agent.modelData.line)
                }
            }
        }
    }
}
